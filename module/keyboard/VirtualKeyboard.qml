pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../../core"
import "../../ui"

// On-demand, non-focusable layer. Key events go to the current client, not
// to this panel. Keep mouse input confined to the draggable keyboard card.
Scope {
    id: root

    property bool opened: false
    property bool suspended: false
    property var targetScreen: null
    property int page: 0
    property var allKeyCodes: []
    property int codePage: 0
    readonly property int codePageCount: Math.max(1, Math.ceil(allKeyCodes.length / 48))
    onPageChanged: {
        stopRepeat()
        if (page === 2 && !allKeyCodes.length && !codeReader.running)
            codeReader.running = true
    }
    property var modifiers: []
    property var pending: []
    property bool dispatching: false
    property bool workerReady: false
    property bool workerUnavailable: false
    property bool workerStopping: false
    property bool workerInFlight: false
    property string workerError: ""
    property string backendError: ""
    property var repeatEvents: []
    property int repeatKey: -1
    property bool minimized: false
    readonly property bool docked: Preferences.virtualKeyboardLayout === "docked"
    readonly property bool acceptingKeys: opened && !suspended && !minimized
    // Share the exact keyboard/bubble mask with DesktopOverlay, so neither
    // surface needs a compositor focus grab to permit keyboard clicks.
    readonly property rect inputRect: acceptingKeys
        ? Qt.rect(Math.round(card.x), Math.round(card.y), Math.round(card.width), Math.round(card.height))
        : opened && !suspended && minimized
            ? Qt.rect(Math.round(bubble.x), Math.round(bubble.y), Math.round(bubble.width), Math.round(bubble.height))
            : Qt.rect(0, 0, 0, 0)
    readonly property bool pointerInteracting: panel.visible && (
        (acceptingKeys && (cardHover.hovered || titleDrag.pressed || repeatKey >= 0))
        || (opened && !suspended && minimized && (bubbleMouse.containsMouse || bubbleMouse.pressed)))
    // Independent normalized positions keep docking and minimizing from
    // overwriting the user's floating keyboard location.
    property point floatingPosition: Qt.point(0.5, 1)
    property point bubblePosition: Qt.point(1, 1)
    readonly property real screenWidth: Math.max(1, panel.width || targetScreen?.width || 1)
    readonly property real screenHeight: Math.max(1, panel.height || targetScreen?.height || 1)
    readonly property real floatingWidth: Math.max(1, Math.min(1180, screenWidth - 24))
    property real layoutProgress: docked ? 1 : 0
    Behavior on layoutProgress {
        enabled: root.opened && !root.minimized && !root.suspended
        NumberAnimation { duration: 230; easing.type: Easing.InOutCubic }
    }
    property real minimizeProgress: minimized ? 1 : 0
    Behavior on minimizeProgress {
        enabled: root.opened && !root.suspended
        NumberAnimation { duration: 220; easing.type: Easing.InOutCubic }
    }
    readonly property string backendPath: Quickshell.env("UWU_KEYBOARD_BACKEND")
        || (Quickshell.env("HOME") + "/File/Script/ydotool/key.sh")
    readonly property var modifierCodes: [29, 42, 54, 56, 97, 100, 125, 126]
    property real opening: opened && !suspended ? 1 : 0
    Behavior on opening {
        enabled: !root.suspended
        NumberAnimation { duration: 210; easing.type: Easing.OutCubic }
    }

    function openOn(screen) {
        if (suspended || !screen)
            return
        targetScreen = screen
        backendError = ""
        workerUnavailable = false
        modifiers = []
        const saved = Preferences.virtualKeyboardPosition
        const savedBubble = Preferences.virtualKeyboardBubblePosition
        floatingPosition = Qt.point(clamp(Number(saved.x), 0, 1), clamp(Number(saved.y), 0, 1))
        bubblePosition = Qt.point(clamp(Number(savedBubble.x), 0, 1), clamp(Number(savedBubble.y), 0, 1))
        minimized = false
        opened = true
    }

    function close() {
        opened = false
        stopRepeat()
        modifiers = []
        pending = []
    }

    onSuspendedChanged: {
        if (suspended) {
            stopRepeat()
            modifiers = []
            pending = []
        }
    }

    Connections {
        target: Quickshell
        function onScreensChanged() {
            if (root.targetScreen && !Quickshell.screens.includes(root.targetScreen))
                root.close()
        }
    }

    function clamp(value, minimum, maximum) {
        return Math.max(minimum, Math.min(maximum, value))
    }

    function normalizedPosition(x, y, itemWidth, itemHeight, previous) {
        const availableX = Math.max(0, screenWidth - itemWidth - 24)
        const availableY = Math.max(0, screenHeight - itemHeight - 24)
        // Retain the saved fraction on an axis with no room to move.
        return Qt.point(availableX > 0 ? clamp((x - 12) / availableX, 0, 1) : previous.x,
            availableY > 0 ? clamp((y - 12) / availableY, 0, 1) : previous.y)
    }

    function savePosition() {
        Preferences.apply("virtualKeyboardPosition", { x: floatingPosition.x, y: floatingPosition.y })
    }

    function saveBubblePosition() {
        Preferences.apply("virtualKeyboardBubblePosition", { x: bubblePosition.x, y: bubblePosition.y })
    }

    function toggleLayout() {
        if (!acceptingKeys)
            return
        stopRepeat()
        Preferences.apply("virtualKeyboardLayout", docked ? "floating" : "docked")
    }

    function minimize() {
        if (!acceptingKeys)
            return
        stopRepeat()
        modifiers = []
        pending = []
        minimized = true
    }

    function restore() {
        if (opened && !suspended)
            minimized = false
    }

    function isModifier(code) { return modifierCodes.includes(code) }
    function isLatched(code) { return modifiers.includes(code) }
    function toggleModifier(code) {
        if (!acceptingKeys)
            return
        modifiers = isLatched(code) ? modifiers.filter(value => value !== code) : [...modifiers, code]
    }

    function eventsFor(code, held) {
        const events = held.map(value => value + ":1")
        if (code > 0) events.push(code + ":1", code + ":0")
        for (let index = held.length - 1; index >= 0; --index)
            events.push(held[index] + ":0")
        return events
    }

    function enqueue(events, repeating) {
        if (!acceptingKeys || !events.length)
            return
        // Backpressure on auto-repeat; ordinary taps keep their ordering.
        if (repeating && (dispatching || pending.length))
            return
        if (pending.length >= 64) {
            backendError = "Keyboard input is busy. Try again."
            return
        }
        pending = [...pending, events]
        pump()
    }

    function startWorker() {
        if (!acceptingKeys || workerUnavailable || worker.running || workerStopping)
            return
        workerReady = false
        workerError = ""
        worker.running = true
        workerStartTimeout.restart()
    }

    function stopWorker() {
        // Finish the complete modifier chord before closing the worker.
        if (worker.running && workerReady && !workerInFlight && !workerStopping) {
            workerStopping = true
            worker.write("quit\n")
            workerStartTimeout.stop()
        }
    }

    onAcceptingKeysChanged: {
        if (acceptingKeys)
            startWorker()
        else
            stopWorker()
    }

    function pump() {
        if (dispatching || !acceptingKeys || !pending.length || (workerStopping && worker.running))
            return
        if (!workerUnavailable) {
            if (!worker.running)
                startWorker()
            if (!workerReady || workerStopping)
                return
            const next = pending[0]
            pending = pending.slice(1)
            dispatching = true
            workerInFlight = true
            worker.write(next.join(" ") + "\n")
            workerAckTimeout.restart()
            return
        }
        // Keep support for the legacy or externally supplied key.sh backend.
        const next = pending[0]
        pending = pending.slice(1)
        dispatching = true
        sender.command = ["bash", backendPath, "--quiet", "--key-delay", "2", "--events", ...next]
        sender.running = true
    }

    function workerReply(line) {
        const reply = line.trim()
        if (reply === "ready") {
            workerStartTimeout.stop()
            workerReady = true
            if (!acceptingKeys)
                stopWorker()
            else
                Qt.callLater(root.pump)
            return
        }
        if (!workerInFlight || (reply !== "ok" && !reply.startsWith("error ")))
            return
        workerAckTimeout.stop()
        workerInFlight = false
        dispatching = false
        if (reply === "ok") {
            backendError = ""
        } else {
            pending = []
            stopRepeat()
            backendError = workerError || "ydotool input failed. Check ydotoold and its socket."
        }
        workerError = ""
        if (!acceptingKeys)
            stopWorker()
        else
            Qt.callLater(root.pump)
    }

    Timer {
        id: workerStartTimeout
        interval: 1500
        onTriggered: {
            if (!root.workerReady) {
                root.workerUnavailable = true
                worker.running = false
                Qt.callLater(root.pump)
            }
        }
    }

    Timer {
        id: workerAckTimeout
        interval: 4000
        onTriggered: {
            // Never replay a batch with an unknown result: it might already
            // have reached the input device.
            root.workerUnavailable = true
            root.workerInFlight = false
            root.dispatching = false
            root.pending = []
            root.stopRepeat()
            root.backendError = "Keyboard backend did not acknowledge input."
            root.stopWorker()
            workerShutdownTimeout.restart()
        }
    }

    Timer {
        id: workerShutdownTimeout
        interval: 2000
        onTriggered: if (worker.running && root.workerUnavailable) worker.running = false
    }

    Process {
        id: worker
        command: ["bash", root.backendPath, "--quiet", "--key-delay", "2", "--serve"]
        stdinEnabled: true
        stdout: SplitParser { onRead: line => root.workerReply(line) }
        stderr: SplitParser { onRead: line => { if (line.trim()) root.workerError = line.trim() } }
        onExited: (code, status) => {
            const expected = root.workerStopping
            const sent = root.workerInFlight
            workerStartTimeout.stop()
            workerAckTimeout.stop()
            workerShutdownTimeout.stop()
            root.workerReady = false
            root.workerStopping = false
            root.workerInFlight = false
            if (sent) {
                root.dispatching = false
                root.pending = []
                root.stopRepeat()
                root.backendError = root.workerError || "Keyboard backend disconnected."
            }
            if (!expected)
                root.workerUnavailable = true
            if (root.acceptingKeys)
                Qt.callLater(root.pump)
        }
    }

    function sendModifiers() {
        if (modifiers.length) {
            enqueue(eventsFor(-1, modifiers), false)
            modifiers = []
        }
    }

    function pressKey(key) {
        if (!acceptingKeys)
            return
        if (isModifier(key.code)) {
            toggleModifier(key.code)
            return
        }
        const held = modifiers.slice()
        const events = eventsFor(key.code, held)
        modifiers = []
        enqueue(events, false)
        if (key.repeatable) {
            repeatKey = key.code
            repeatEvents = events
            repeatDelay.restart()
        }
    }

    function releaseKey(code) {
        if (repeatKey === code)
            stopRepeat()
    }

    function stopRepeat() {
        repeatDelay.stop()
        repeating.stop()
        repeatKey = -1
        repeatEvents = []
    }

    Timer {
        id: repeatDelay
        interval: 420
        onTriggered: {
            if (root.repeatKey < 0 || !root.acceptingKeys)
                return
            root.enqueue(root.repeatEvents, true)
            repeating.start()
        }
    }

    Timer {
        id: repeating
        interval: 65
        repeat: true
        onTriggered: root.enqueue(root.repeatEvents, true)
    }

    Process {
        id: sender
        stderr: StdioCollector { id: inputError }
        onExited: (code, status) => {
            root.dispatching = false
            if (code !== 0 || status !== 0) {
                root.pending = []
                root.stopRepeat()
                root.backendError = inputError.text.trim().split("\n").pop()
                    || "ydotool input failed. Check ydotoold and its socket."
            } else {
                root.backendError = ""
                Qt.callLater(root.pump)
            }
        }
    }

    // Geometry in standard keyboard units. The full view has 104 ANSI keys;
    // Extra includes the ISO, F13-F24, multimedia and international keys.
    function k(code, label, width, shifted, repeatable, height) {
        return {code: code, label: label, w: width || 1, h: height || 1,
            shifted: shifted || "", repeatable: repeatable === true}
    }
    function row(keys, x, y) {
        const placed = []
        for (const key of keys) {
            if (typeof key === "number") { x += key; continue }
            placed.push(Object.assign({}, key, {x: x, y: y}))
            x += key.w
        }
        return placed
    }
    function letters(text, codes) {
        return text.split("").map((label, i) => k(codes[i], label, 1, "", true))
    }
    function fullLayout() {
        const f = []
        for (let i = 1; i <= 12; ++i)
            f.push(k(i <= 10 ? 58 + i : 76 + i, "F" + i))
        const digits = "1234567890".split("").map((label, i) =>
            k(i + 2, label, 1, "!@#$%^&*()"[i], true))
        return [
            ...row([k(1,"Esc"),.65,...f.slice(0,4),.65,...f.slice(4,8),.65,...f.slice(8)],0,0),
            ...row([k(41,"`",1,"~",true),...digits,k(12,"-",1,"_",true),k(13,"=",1,"+",true),k(14,"Backspace",2,"",true)],0,1),
            ...row([k(15,"Tab",1.5,"",true),...letters("QWERTYUIOP",[16,17,18,19,20,21,22,23,24,25]),k(26,"[",1,"{",true),k(27,"]",1,"}",true),k(43,"\\",1.5,"|",true)],0,2),
            ...row([k(58,"Caps Lock",1.75),...letters("ASDFGHJKL",[30,31,32,33,34,35,36,37,38]),k(39,";",1,":",true),k(40,"'",1,'"',true),k(28,"Enter",2.25,"",true)],0,3),
            ...row([k(42,"Shift",2.25),...letters("ZXCVBNM",[44,45,46,47,48,49,50]),k(51,",",1,"<",true),k(52,".",1,">",true),k(53,"/",1,"?",true),k(54,"Shift",2.75)],0,4),
            ...row([k(29,"Ctrl",1.25),k(125,"Super",1.25),k(56,"Alt",1.25),k(57,"Space",6.25,"",true),k(100,"AltGr",1.25),k(126,"Super",1.25),k(127,"Menu",1.25),k(97,"Ctrl",1.25)],0,5),
            ...row([k(99,"PrtSc"),k(70,"ScrLk"),k(119,"Pause")],15.5,0),
            ...row([k(110,"Ins"),k(102,"Home",1,"",true),k(104,"PgUp",1,"",true)],15.5,1),
            ...row([k(111,"Del",1,"",true),k(107,"End",1,"",true),k(109,"PgDn",1,"",true)],15.5,2),
            ...row([1,k(103,"↑",1,"",true)],15.5,4),
            ...row([k(105,"←",1,"",true),k(108,"↓",1,"",true),k(106,"→",1,"",true)],15.5,5),
            ...row([k(69,"Num"),k(98,"/",1,"",true),k(55,"*",1,"",true),k(74,"-",1,"",true)],19,1),
            ...row([k(71,"7",1,"Home",true),k(72,"8",1,"↑",true),k(73,"9",1,"PgUp",true),k(78,"+",1,"",true,2)],19,2),
            ...row([k(75,"4",1,"←",true),k(76,"5",1,"",true),k(77,"6",1,"→",true)],19,3),
            ...row([k(79,"1",1,"End",true),k(80,"2",1,"↓",true),k(81,"3",1,"PgDn",true),k(96,"Enter",1,"",true,2)],19,4),
            ...row([k(82,"0",2,"Ins",true),k(83,".",1,"Del",true)],19,5)
        ]
    }
    function extraLayout() {
        const f = []
        for (let i = 13; i <= 24; ++i) f.push(k(i + 170, "F" + i, 23/12))
        return [
            ...row(f,0,0),
            ...row([k(113,"Mute",2.875),k(114,"Volume -",2.875,"",true),k(115,"Volume +",2.875,"",true),k(165,"Previous",2.875),k(164,"Play/Pause",2.875),k(163,"Next",2.875),k(166,"Stop",2.875),k(248,"Mic mute",2.875)],0,1),
            ...row([k(224,"Brightness -",2.875,"",true),k(225,"Brightness +",2.875,"",true),k(228,"Keyboard light",2.875),k(229,"Key light -",2.875,"",true),k(230,"Key light +",2.875,"",true),k(140,"Calculator",2.875),k(155,"Mail",2.875),k(217,"Search",2.875)],0,2),
            ...row([k(158,"Browser back",2.875),k(159,"Browser next",2.875),k(173,"Refresh",2.875),k(172,"Browser home",2.875),k(156,"Bookmarks",2.875),k(139,"Menu",2.875),k(138,"Help",2.875),k(210,"Print",2.875)],0,3),
            ...row([k(86,"ISO < >",2.875,"|",true),k(124,"Yen",2.875,"",true),k(89,"Ro",2.875,"",true),k(92,"Henkan",2.875),k(94,"Muhenkan",2.875),k(93,"Kana",2.875),k(122,"Hangul",2.875),k(123,"Hanja",2.875)],0,4),
            ...row([k(464,"Fn",2.875),k(85,"Zenkaku",2.875),k(117,"KP =",2.875,"",true),k(121,"KP ,",2.875,"",true),k(179,"KP (",2.875,"",true),k(180,"KP )",2.875,"",true),k(142,"Sleep",2.875),k(143,"Wake",2.875)],0,5)
        ]
    }
    readonly property var standardKeys: fullLayout()
    readonly property var extendedKeys: extraLayout()

    // Every named evdev key (including non-standard/media keys) is also
    // reachable in the All page. Query the same backend lazily to avoid
    // maintaining a second keycode database in the UI.
    Process {
        id: codeReader
        command: ["bash", root.backendPath, "--codes"]
        stdout: StdioCollector { id: codeOutput }
        onExited: (code, status) => {
            if (code !== 0 || status !== 0) {
                root.backendError = "Unable to load the evdev key list. Check key.sh."
                return
            }
            const result = []
            const seen = Object.create(null)
            for (const line of codeOutput.text.split("\n")) {
                const fields = line.trim().split(/\s+/)
                const value = Number(fields[1])
                if (fields.length !== 2 || !Number.isInteger(value) || value < 1 || value > 767 || seen[value])
                    continue
                seen[value] = true
                result.push({code: value, label: fields[0].replace(/_/g, " ").toUpperCase()})
            }
            root.allKeyCodes = result.sort((a, b) => a.code - b.code)
            root.codePage = 0
            root.backendError = ""
        }
    }

    function changeCodePage(delta) {
        stopRepeat()
        codePage = clamp(codePage + delta, 0, codePageCount - 1)
    }

    readonly property var codeLayout: {
        const result = []
        const keys = allKeyCodes.slice(codePage * 48, (codePage + 1) * 48)
        for (let i = 0; i < keys.length; ++i) {
            const key = keys[i]
            result.push(Object.assign(k(key.code, key.label, 23/8, "#" + key.code, false),
                {x: (i % 8) * 23/8, y: Math.floor(i / 8)}))
        }
        return result
    }

    PanelWindow {
        id: panel
        screen: root.targetScreen
        anchors { top: true; left: true; right: true; bottom: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "uwu-virtual-keyboard"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        color: "transparent"
        visible: !!root.targetScreen && !root.suspended && (root.opened || root.opening > 0)

        mask: Region {
            x: -1; y: -1; width: 1; height: 1
            Region {
                x: root.inputRect.x
                y: root.inputRect.y
                width: root.inputRect.width
                height: root.inputRect.height
            }
        }

        Rectangle {
            id: card
            // Interpolate geometry without writing animated values to config.
            // Both endpoints are contained in the current screen.
            width: Math.round(root.floatingWidth + (root.screenWidth - root.floatingWidth) * root.layoutProgress)
            readonly property real floatX: 12 + root.floatingPosition.x * Math.max(0, root.screenWidth - root.floatingWidth - 24)
            readonly property real floatY: 12 + root.floatingPosition.y * Math.max(0, root.screenHeight - height - 24)
            x: Math.round(floatX * (1 - root.layoutProgress))
            y: Math.round(floatY * (1 - root.layoutProgress) + Math.max(0, root.screenHeight - height) * root.layoutProgress)
            readonly property real unit: Math.max(1, (width - 24) / 23)
            readonly property real rowHeight: Math.max(1, Math.min(48 + 16 * root.layoutProgress,
                unit * 1.02, (root.screenHeight - 122) / 6))
            height: 24 + titleBar.height + 8 + board.height + 6 + statusLine.height
            radius: 20 - 8 * root.layoutProgress
            opacity: root.opening * (1 - root.minimizeProgress)
            visible: opacity > 0
            enabled: root.acceptingKeys
            scale: (0.985 + 0.015 * root.opening) * (1 - 0.025 * root.minimizeProgress)
            transformOrigin: Item.Center
            border.width: 1
            border.color: Theme.outlineVariant
            gradient: Gradient {
                GradientStop { position: 0; color: Theme.mixColor(Theme.surfaceContainer, Qt.rgba(1,1,1,Theme.surfaceContainer.a), .12 * Theme.glassProgress) }
                GradientStop { position: 1; color: Theme.mixColor(Theme.surfaceContainer, Qt.rgba(0,0,0,Theme.surfaceContainer.a), .12 * Theme.glassProgress) }
            }
            antialiasing: true

            HoverHandler {
                id: cardHover
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                blocking: false
                enabled: root.acceptingKeys
            }

            RowLayout {
                id: titleBar
                x: 12; y: 12
                width: card.width - 24
                height: 34
                spacing: 5

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Row {
                        width: parent.width
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8
                        MaterialIcon { glyph: "keyboard"; size: 20; tint: Theme.surfaceText }
                        Text {
                            text: "Virtual keyboard"
                            width: Math.max(0, parent.width - 28)
                            elide: Text.ElideRight
                            color: Theme.surfaceText
                            font.pixelSize: 15
                            font.weight: Font.DemiBold
                        }
                    }
                    MouseArea {
                        id: titleDrag
                        anchors.fill: parent
                        enabled: root.acceptingKeys && !root.docked && root.layoutProgress === 0
                        acceptedButtons: Qt.LeftButton
                        preventStealing: true
                        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                        property point pressScene: Qt.point(0, 0)
                        property point pressCard: Qt.point(0, 0)
                        property bool moved: false
                        onPressed: mouse => {
                            pressScene = mapToItem(null, mouse.x, mouse.y)
                            pressCard = Qt.point(card.x, card.y)
                            moved = false
                        }
                        onPositionChanged: mouse => {
                            if (!pressed) return
                            const pos = mapToItem(null, mouse.x, mouse.y)
                            const dx = pos.x - pressScene.x
                            const dy = pos.y - pressScene.y
                            if (!moved && dx * dx + dy * dy < 25) return
                            moved = true
                            root.floatingPosition = root.normalizedPosition(pressCard.x + dx,
                                pressCard.y + dy, card.width, card.height, root.floatingPosition)
                        }
                        onReleased: {
                            if (moved) root.savePosition()
                            moved = false
                        }
                        onCanceled: {
                            if (moved) root.savePosition()
                            moved = false
                        }
                    }
                }

                HeaderButton { text: "Full"; selected: root.page === 0; onClicked: root.page = 0 }
                HeaderButton { text: "Extra"; selected: root.page === 1; onClicked: root.page = 1 }
                HeaderButton { text: "All"; selected: root.page === 2; onClicked: root.page = 2 }
                HeaderButton { text: "‹"; visible: root.page === 2; available: root.codePage > 0; onClicked: root.changeCodePage(-1) }
                Text {
                    visible: root.page === 2
                    text: (root.codePage + 1) + "/" + root.codePageCount
                    color: Theme.surfaceVariantText
                    font.pixelSize: 11
                }
                HeaderButton { text: "›"; visible: root.page === 2; available: root.codePage + 1 < root.codePageCount; onClicked: root.changeCodePage(1) }
                HeaderButton { text: "Send mods"; available: root.modifiers.length > 0; onClicked: root.sendModifiers() }
                HeaderButton { text: "Clear"; available: root.modifiers.length > 0; onClicked: root.modifiers = [] }
                HeaderButton { text: root.docked ? "Float" : "Wide"; onClicked: root.toggleLayout() }
                HeaderButton { text: "−"; Layout.preferredWidth: 32; onClicked: root.minimize() }
                HeaderButton { text: "×"; Layout.preferredWidth: 34; onClicked: root.close() }
            }

            Item {
                id: board
                x: 12; y: titleBar.y + titleBar.height + 8
                width: card.width - 24
                height: card.rowHeight * 6
                readonly property real gap: Math.min(5, card.unit * .12)

                WheelHandler {
                    target: null
                    enabled: root.page === 2
                    orientation: Qt.Vertical
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    onWheel: event => {
                        const delta = event.angleDelta.y || event.pixelDelta.y
                        if (delta !== 0)
                            root.changeCodePage(delta < 0 ? 1 : -1)
                        event.accepted = true
                    }
                }

                Repeater {
                    model: root.page === 0 ? root.standardKeys : root.page === 1 ? root.extendedKeys : root.codeLayout
                    delegate: Rectangle {
                        id: keyFace
                        required property var modelData
                        readonly property bool latched: root.isLatched(modelData.code)
                        x: modelData.x * card.unit + board.gap / 2
                        y: modelData.y * card.rowHeight + board.gap / 2
                        width: Math.max(1, modelData.w * card.unit - board.gap)
                        height: Math.max(1, modelData.h * card.rowHeight - board.gap)
                        radius: Math.min(9, height / 4)
                        antialiasing: true
                        color: keyFace.latched || keyMouse.pressed ? Theme.primary
                            : keyMouse.containsMouse ? Theme.surfaceHighest : Theme.surfaceHigh
                        border.width: 1
                        border.color: keyFace.latched ? Theme.primary : Theme.outlineVariant
                        Behavior on color { ColorAnimation { duration: 105; easing.type: Easing.OutCubic } }
                        scale: keyMouse.pressed ? .96 : 1
                        Behavior on scale { NumberAnimation { duration: 95; easing.type: Easing.OutCubic } }

                        Column {
                            anchors.centerIn: parent
                            width: parent.width - 5
                            spacing: 0
                            Text {
                                width: parent.width
                                visible: !!keyFace.modelData.shifted
                                text: keyFace.modelData.shifted
                                color: keyFace.latched || keyMouse.pressed ? Theme.primaryText : Theme.surfaceVariantText
                                font.pixelSize: Math.max(8, Math.min(11, card.unit * .26))
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                            }
                            Text {
                                width: parent.width
                                text: keyFace.modelData.label
                                color: keyFace.latched || keyMouse.pressed ? Theme.primaryText : Theme.surfaceText
                                font.pixelSize: Math.max(8, Math.min(text.length > 3 ? 12 : 17, card.unit * (text.length > 3 ? .30 : .39)))
                                font.weight: Font.Medium
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                            }
                        }
                        MouseArea {
                            id: keyMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton
                            cursorShape: Qt.PointingHandCursor
                            enabled: root.acceptingKeys
                            onPressed: root.pressKey(keyFace.modelData)
                            onReleased: root.releaseKey(keyFace.modelData.code)
                            onCanceled: root.releaseKey(keyFace.modelData.code)
                        }
                    }
                }
            }

            Text {
                id: statusLine
                x: 14; y: board.y + board.height + 6
                width: card.width - 28
                height: 18
                text: root.backendError || (root.modifiers.length
                    ? "Modifiers armed — choose a key, Send mods, or Clear"
                    : root.page === 2 ? (codeReader.running ? "Loading Linux keycodes…" : "All evdev keys · Scroll or use ‹ / › to change pages")
                    : (root.docked ? "Float to undock" : "Drag the title to move") + " · Ctrl / Alt / Shift are one-shot")
                color: root.backendError ? Theme.error : Theme.surfaceVariantText
                font.pixelSize: 11
                elide: Text.ElideRight
            }
        }
        // The small translucent restore handle is an independent input region.
        // Clicking restores; dragging never restores or sends a key event.
        Rectangle {
            id: bubble
            width: 52; height: 52
            x: Math.round(12 + root.bubblePosition.x * Math.max(0, root.screenWidth - width - 24))
            y: Math.round(12 + root.bubblePosition.y * Math.max(0, root.screenHeight - height - 24))
            radius: width / 2
            opacity: root.opening * root.minimizeProgress
            visible: opacity > 0
            enabled: root.opened && !root.suspended && root.minimized
            scale: 0.9 + 0.1 * root.minimizeProgress
            antialiasing: true
            color: Qt.rgba(Theme.surfaceContainer.r, Theme.surfaceContainer.g, Theme.surfaceContainer.b,
                bubbleMouse.containsMouse || bubbleMouse.pressed ? 0.66 : 0.24)
            border.width: 1
            border.color: Qt.rgba(Theme.outline.r, Theme.outline.g, Theme.outline.b,
                bubbleMouse.containsMouse || bubbleMouse.pressed ? 0.6 : 0.22)
            Behavior on color { ColorAnimation { duration: 140; easing.type: Easing.OutCubic } }
            MaterialIcon {
                anchors.centerIn: parent
                glyph: "keyboard"
                size: 25
                tint: Theme.surfaceText
                opacity: bubbleMouse.containsMouse || bubbleMouse.pressed ? 1 : 0.68
                Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
            }
            MouseArea {
                id: bubbleMouse
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton
                hoverEnabled: true
                preventStealing: true
                cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                property point pressScene: Qt.point(0, 0)
                property point pressBubble: Qt.point(0, 0)
                property bool moved: false
                onPressed: mouse => {
                    pressScene = mapToItem(null, mouse.x, mouse.y)
                    pressBubble = Qt.point(bubble.x, bubble.y)
                    moved = false
                }
                onPositionChanged: mouse => {
                    if (!pressed) return
                    const pos = mapToItem(null, mouse.x, mouse.y)
                    const dx = pos.x - pressScene.x
                    const dy = pos.y - pressScene.y
                    if (!moved && dx * dx + dy * dy < 36) return
                    moved = true
                    root.bubblePosition = root.normalizedPosition(pressBubble.x + dx,
                        pressBubble.y + dy, bubble.width, bubble.height, root.bubblePosition)
                }
                onReleased: {
                    if (moved) root.saveBubblePosition()
                    else if (containsMouse) root.restore()
                    moved = false
                }
                onCanceled: {
                    if (moved) root.saveBubblePosition()
                    moved = false
                }
            }
        }
    }

    component HeaderButton: Rectangle {
        id: button
        required property string text
        property bool selected: false
        property bool available: true
        signal clicked()
        Layout.preferredWidth: Math.max(36, headerLabel.implicitWidth + 16)
        Layout.preferredHeight: 32
        radius: 10
        color: selected ? Theme.primaryContainer : buttonMouse.containsMouse ? Theme.surfaceHighest : Theme.surfaceHigh
        opacity: available ? 1 : .43
        Behavior on color { ColorAnimation { duration: 130 } }
        Text {
            id: headerLabel
            anchors.centerIn: parent
            text: button.text
            color: button.selected ? Theme.primaryContainerText : Theme.surfaceText
            font.pixelSize: ["×", "−"].includes(button.text) ? 22 : 12
            font.weight: Font.Medium
        }
        MouseArea {
            id: buttonMouse
            anchors.fill: parent
            enabled: button.available
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: button.clicked()
        }
    }
}
