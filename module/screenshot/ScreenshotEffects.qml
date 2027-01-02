pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Window
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../../core"

Scope {
    id: root

    property string token: ""
    property string phase: "idle"
    property string reply: ""
    property string pendingReply: ""
    property bool selectionVisible: false
    property bool glassMode: false
    // One reversible timeline for the frozen frame and the selection chrome.
    // Smoothstep gives both curves a zero-velocity start/end; do not also
    // ease the clock itself, which would unnecessarily delay the response.
    property real regionProgress: 0
    readonly property real warmOpacity: phase === "mapping" ? 0.008 : 0
    readonly property real snapshotOpacity: Math.max(warmOpacity, smoothRamp(regionProgress, 0, 0.72))
    readonly property real selectionOpacity: Math.max(warmOpacity, smoothRamp(regionProgress, 0.08, 1))
    onRegionProgressChanged: {
        // The frozen image must cover the live scene before dismissing its
        // panels. Both changes reach the scene graph in the same frame.
        if (phase === "selecting" && !sessionActive && regionProgress >= 0.72)
            sessionActive = true
    }

    function smoothRamp(value, start, end) {
        const t = Math.max(0, Math.min(1, (value - start) / (end - start)))
        return t * t * (3 - 2 * t)
    }
    property bool dragging: false
    property bool awaitingAction: false
    property string actionScreen: ""
    property bool pointerKnown: false
    property point pointerPoint: Qt.point(0, 0)
    property point startPoint: Qt.point(0, 0)
    property point endPoint: Qt.point(0, 0)
    property rect desktopBounds: Qt.rect(0, 0, 0, 0)
    readonly property rect selection: Qt.rect(
        Math.min(startPoint.x, endPoint.x), Math.min(startPoint.y, endPoint.y),
        Math.abs(endPoint.x - startPoint.x), Math.abs(endPoint.y - startPoint.y))
    readonly property bool hasArea: (dragging || awaitingAction) && selection.width > 0 && selection.height > 0

    property string snapshotSource: ""
    property string blurredSource: ""
    // Preparing/decoding a frozen image must not close live panels. Suspend
    // interactive overlays only when the snapshot is ready to be presented.
    property bool sessionActive: false
    property bool edgeVisible: false
    property real edgeProgress: 0

    function edgeSweep() {
        if (token || Quickshell.screens.length === 0)
            return false
        edgeMapDelay.stop()
        edgeMotion.stop()
        edgeProgress = 0
        edgeVisible = true
        edgeMapDelay.restart()
        return true
    }

    Timer {
        id: edgeMapDelay
        interval: 25
        onTriggered: edgeMotion.start()
    }
    NumberAnimation {
        id: edgeMotion
        target: root
        property: "edgeProgress"
        from: 0
        // Ease into motion and out of it. The extra 22% is the length of
        // the glow trail, so even its last pixel leaves the perimeter.
        to: 1.22
        duration: 540
        easing.type: Easing.InOutSine
        onFinished: root.edgeVisible = false
    }

    function prepare(requestToken) {
        if (!/^uwu-ss-[a-zA-Z0-9-]+$/.test(requestToken) || Quickshell.screens.length === 0)
            return "unavailable"
        if (token)
            return "busy"

        const screens = Quickshell.screens
        const left = Math.min(...screens.map(screen => screen.x))
        const top = Math.min(...screens.map(screen => screen.y))
        const right = Math.max(...screens.map(screen => screen.x + screen.width))
        const bottom = Math.max(...screens.map(screen => screen.y + screen.height))
        if (right <= left || bottom <= top)
            return "unavailable"
        desktopBounds = Qt.rect(left, top, right - left, bottom - top)
        glassMode = Theme.glass
        token = requestToken
        reply = ""
        pendingReply = ""
        dragging = false
        awaitingAction = false
        actionScreen = ""
        pointerKnown = false
        regionProgress = 0
        phase = "preparing"
        prepareTimeout.restart()
        return "ok:" + left + "," + top + " " + (right - left) + "x" + (bottom - top)
            + "|" + (glassMode ? "glass" : "solid")
    }

    function beginFrozen(requestToken, snapshotPath, blurPath) {
        if (blurPath === "-")
            blurPath = ""
        if (token !== requestToken || phase !== "preparing" || !snapshotPath.startsWith("/")
                || (blurPath && !blurPath.startsWith("/")))
            return "unavailable"
        prepareTimeout.stop()
        snapshotSource = "file://" + snapshotPath
        blurredSource = blurPath ? "file://" + blurPath : ""
        phase = "loading"
        // Create the surfaces but do not show them until all snapshots decode.
        selectionVisible = true
        loadTimeout.restart()
        return "ok"
    }

    function mapSelection() {
        if (phase !== "loading")
            return
        loadTimeout.stop()
        // Map a nearly transparent surface without stealing focus. A real
        // rendered frame warms the snapshot texture before the fade begins.
        phase = "mapping"
        mapTimeout.restart()
    }

    function checkPresentedFrames() {
        const windows = selectionWindows.instances
        if (!windows.length || windows.length !== Quickshell.screens.length)
            return
        if (phase === "mapping" && windows.every(window => window.entryFramePresented))
            startSelection()
        else if (phase === "draining" && windows.every(window => window.exitFramePresented))
            hideSelection()
    }

    function startSelection() {
        if (phase !== "mapping")
            return
        mapTimeout.stop()
        // No fixed delay from requesting a Wayland map to starting the
        // animation. Begin only after the snapshot is ready to render.
        phase = "selecting"
        if (!cursorProbe.running) {
            cursorProbe.requestToken = token
            cursorProbe.running = true
        }
        fadeIn.start()
        watchdog.restart()
    }

    function checkSnapshots() {
        if (phase !== "loading")
            return
        const windows = selectionWindows.instances
        if (windows.some(window => window.snapshotFailed)) {
            failSnapshot()
        } else if (windows.length > 0 && windows.length === Quickshell.screens.length
                && windows.every(window => window.snapshotReady)) {
            mapSelection()
        }
    }

    function failSnapshot() {
        if (phase !== "loading" && phase !== "mapping")
            return
        loadTimeout.stop()
        mapTimeout.stop()
        selectionVisible = false
        phase = "done"
        reply = "unavailable"
    }

    function clampPoint(x, y) {
        return Qt.point(Math.round(Math.max(desktopBounds.x, Math.min(desktopBounds.x + desktopBounds.width, x))),
            Math.round(Math.max(desktopBounds.y, Math.min(desktopBounds.y + desktopBounds.height, y))))
    }

    function updatePointer(x, y) {
        if (phase !== "selecting" || !Number.isFinite(x) || !Number.isFinite(y))
            return
        pointerPoint = Qt.point(x, y)
        pointerKnown = true
    }

    function seedPointer(requestToken, output) {
        if (phase !== "selecting" || token !== requestToken || pointerKnown)
            return
        try {
            const point = JSON.parse(output)
            if (Number.isFinite(point.x) && Number.isFinite(point.y))
                updatePointer(point.x, point.y)
        } catch (error) {
            // MouseArea hover is the fallback when hyprctl is unavailable.
        }
    }

    function press(x, y) {
        if (phase !== "selecting" || dragging || awaitingAction)
            return
        updatePointer(x, y)
        startPoint = clampPoint(x, y)
        endPoint = startPoint
        dragging = true
    }

    function move(x, y) {
        if (phase !== "selecting" || !Number.isFinite(x) || !Number.isFinite(y))
            return
        updatePointer(x, y)
        if (dragging)
            endPoint = clampPoint(x, y)
    }

    function release(x, y, screenName) {
        if (phase !== "selecting" || !dragging)
            return
        move(x, y)
        const rect = selection
        if (rect.width < 2 || rect.height < 2) {
            dragging = false
            return
        }
        // Keep the frozen crop and rope endpoints in place while the user
        // chooses what to do. Place the menu on the screen of the release.
        const target = Quickshell.screens.find(screen => x >= screen.x && x < screen.x + screen.width
            && y >= screen.y && y < screen.y + screen.height)
        actionScreen = target ? target.name : screenName
        awaitingAction = true
        dragging = false
    }

    function chooseAction(action) {
        if (phase !== "selecting" || !awaitingAction || !hasArea)
            return
        if (action !== "save" && action !== "copy")
            return
        const rect = selection
        // Keep the original save reply compatible with existing callers.
        finish((action === "copy" ? "copy:" : "ok:") + rect.x + "," + rect.y
            + " " + rect.width + "x" + rect.height)
    }

    function recrop(x, y) {
        if (phase !== "selecting" || !awaitingAction)
            return
        if (Number.isFinite(x) && Number.isFinite(y))
            updatePointer(x, y)
        awaitingAction = false
        // Keep the original snapshot, session lock and fade timeline.
        // All four ropes return to the live pointer for another selection.
    }

    function finish(result) {
        if (phase !== "selecting")
            return
        pendingReply = result
        phase = "fading"
        watchdog.stop()
        fadeIn.stop()
        // Reverse exactly where the entry animation stopped, even for an
        // immediate Escape or a very fast selection. No opacity resets.
        fadeOut.from = regionProgress
        fadeOut.duration = Math.max(100, Math.round(300 * regionProgress))
        fadeOut.start()
    }

    function finishFade() {
        if (phase !== "fading")
            return
        regionProgress = 0
        // Keep the surface mapped through its final transparent frame.
        // Otherwise the compositor can discard the last part of the fade.
        phase = "draining"
        drainTimeout.restart()
    }

    function hideSelection() {
        if (phase !== "draining")
            return
        drainTimeout.stop()
        selectionVisible = false
        dragging = false
        awaitingAction = false
        actionScreen = ""
        pointerKnown = false
        phase = "settling"
        settleDelay.restart()
    }

    function abort(requestToken) {
        if (!token || token !== requestToken)
            return
        phase = "idle"
        prepareTimeout.stop()
        loadTimeout.stop()
        mapTimeout.stop()
        drainTimeout.stop()
        watchdog.stop()
        settleDelay.stop()
        fadeIn.stop()
        fadeOut.stop()
        selectionVisible = false
        dragging = false
        awaitingAction = false
        actionScreen = ""
        pointerKnown = false
        regionProgress = 0
        reply = ""
        pendingReply = ""
        snapshotSource = ""
        blurredSource = ""
        sessionActive = false
        token = ""
    }

    Timer {
        id: prepareTimeout
        interval: 20000
        onTriggered: if (root.phase === "preparing") root.abort(root.token)
    }
    Timer {
        id: loadTimeout
        interval: 10000
        onTriggered: root.failSnapshot()
    }
    Timer {
        running: root.phase === "loading"
        interval: 25
        repeat: true
        onTriggered: root.checkSnapshots()
    }

    Process {
        id: cursorProbe
        property string requestToken: ""
        command: ["hyprctl", "-j", "cursorpos"]
        stdout: StdioCollector { id: cursorOutput }
        onExited: (code, status) => {
            if (code === 0 && status === 0)
                root.seedPointer(requestToken, cursorOutput.text)
        }
    }

    Timer {
        id: mapTimeout
        interval: 700
        onTriggered: {
            if (root.phase !== "mapping")
                return
            // Some render loops do not emit a usable frameSwapped signal.
            // Accept an already mapped, decoded surface; otherwise fall back.
            const windows = selectionWindows.instances
            if (windows.length > 0 && windows.length === Quickshell.screens.length
                    && windows.every(window => window.backingWindowVisible && window.snapshotReady))
                root.startSelection()
            else
                root.failSnapshot()
        }
    }
    NumberAnimation {
        id: fadeIn
        target: root
        property: "regionProgress"
        from: 0
        to: 1
        duration: 280
        easing.type: Easing.Linear
    }
    NumberAnimation {
        id: fadeOut
        target: root
        property: "regionProgress"
        to: 0
        duration: 300
        easing.type: Easing.Linear
        onFinished: root.finishFade()
    }
    Timer {
        id: drainTimeout
        interval: 100
        onTriggered: root.hideSelection()
    }
    Timer {
        id: settleDelay
        interval: 160
        onTriggered: {
            if (root.phase === "settling") {
                root.phase = "done"
                root.reply = root.pendingReply
            }
        }
    }
    Timer {
        id: watchdog
        interval: 120000
        onTriggered: root.finish("cancel")
    }
    // As with the existing dmenu IPC, repeat the reply until acknowledged.
    Timer {
        running: !!root.reply
        interval: 100
        repeat: true
        onTriggered: selectionReply.done(root.reply)
    }
    Timer {
        running: !!root.reply
        interval: 10000
        onTriggered: root.abort(root.token)
    }
    IpcHandler {
        id: selectionReply
        enabled: !!root.token
        target: root.token
        signal done(value: string)
    }

    // All screen coordinates here are logical Wayland coordinates, as required
    // by grim -g, including negative monitor positions and mixed scaling.
    Variants {
        id: selectionWindows
        model: root.selectionVisible ? Quickshell.screens : []

        PanelWindow {
            id: panel
            required property ShellScreen modelData
            screen: modelData
            visible: root.phase !== "loading"
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            // Glass uses the pre-blurred frozen PNG outside the crop. Do
            // not enable compositor blur on this surface: it would reveal a
            // blurred live desktop during the final snapshot crossfade.
            WlrLayershell.namespace: "uwu-screenshot-selection"
            // Do not make a transparent, not-yet-rendered surface steal
            // pointer or keyboard focus from a live dropdown/desktop panel.
            mask: Region {
                width: root.phase === "mapping" ? 0 : Math.round(panel.width)
                height: root.phase === "mapping" ? 0 : Math.round(panel.height)
            }
            WlrLayershell.keyboardFocus: (root.phase === "selecting" || root.phase === "fading"
                || root.phase === "draining") ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            property bool entryFramePresented: false
            property bool exitFramePresented: false
            Connections {
                target: frozenImage.Window.window
                enabled: root.phase === "mapping" || root.phase === "draining"
                function onFrameSwapped() {
                    if (root.phase === "mapping" && panel.backingWindowVisible
                            && panel.snapshotReady && !panel.entryFramePresented) {
                        panel.entryFramePresented = true
                        Qt.callLater(root.checkPresentedFrames)
                    } else if (root.phase === "draining" && !panel.exitFramePresented) {
                        panel.exitFramePresented = true
                        Qt.callLater(root.checkPresentedFrames)
                    }
                }
            }

            readonly property rect cut: Qt.rect(root.selection.x - modelData.x, root.selection.y - modelData.y,
                root.selection.width, root.selection.height)
            readonly property real l: Math.max(0, Math.min(width, cut.x))
            readonly property real r: Math.max(0, Math.min(width, cut.x + cut.width))
            readonly property real t: Math.max(0, Math.min(height, cut.y))
            readonly property real b: Math.max(0, Math.min(height, cut.y + cut.height))
            readonly property bool cutout: root.hasArea && r > l && b > t
            readonly property point localPointer: Qt.point(root.pointerPoint.x - modelData.x,
                root.pointerPoint.y - modelData.y)
            readonly property bool pointerOnScreen: root.pointerKnown
                && localPointer.x >= 0 && localPointer.x < width
                && localPointer.y >= 0 && localPointer.y < height
            readonly property color tint: Theme.mixColor(Theme.opaqueSurface, Theme.accent, root.glassMode ? 0.26 : 0.12)
            readonly property color shade: Qt.rgba(tint.r, tint.g, tint.b, root.glassMode ? 0.35 : (Theme.dark ? 0.56 : 0.40))
            readonly property color cord: Theme.primary

            function cropCorner(index) {
                return Qt.point(index % 2 === 0 ? cut.x : cut.x + cut.width,
                    index < 2 ? cut.y : cut.y + cut.height)
            }
            function cordEnd(index) {
                return root.hasArea ? cropCorner(index) : localPointer
            }
            function showCord(index) {
                return root.hasArea ? containsCorner(cropCorner(index)) : pointerOnScreen
            }
            function screenCorner(index) {
                return Qt.point(index % 2 === 0 ? 0 : width, index < 2 ? 0 : height)
            }
            function containsCorner(point) {
                return point.x >= 0 && point.x <= width && point.y >= 0 && point.y <= height
            }

            readonly property bool snapshotReady: frozenImage.status === Image.Ready
                && (!root.blurredSource || blurredProbe.status === Image.Ready || blurredProbe.status === Image.Error)
            readonly property bool snapshotFailed: frozenImage.status === Image.Error

            // The full desktop capture has one uniform pixel scale. Position
            // it in logical desktop coordinates and clip at each monitor edge.
            Item {
                anchors.fill: parent
                clip: true
                Image {
                    id: frozenImage
                    x: root.desktopBounds.x - panel.modelData.x
                    y: root.desktopBounds.y - panel.modelData.y
                    width: root.desktopBounds.width
                    height: root.desktopBounds.height
                    source: root.snapshotSource
                    opacity: root.snapshotOpacity
                    asynchronous: true
                    fillMode: Image.Stretch
                    smooth: true
                }
                Image {
                    id: blurredProbe
                    visible: false
                    source: root.blurredSource
                    asynchronous: true
                }
            }

            Item {
                id: visuals
                anchors.fill: parent
                clip: true
                opacity: root.selectionOpacity

                // Tint (and optional pre-blurred frozen image) only outside
                // the selection. The sharp snapshot is untouched inside it.
                Repeater {
                    model: 4
                    Item {
                        id: shadePiece
                        required property int index
                        readonly property rect area: !panel.cutout
                            ? (index === 0 ? Qt.rect(0, 0, panel.width, panel.height) : Qt.rect(0, 0, 0, 0))
                            : index === 0 ? Qt.rect(0, 0, panel.width, panel.t)
                            : index === 1 ? Qt.rect(0, panel.b, panel.width, Math.max(0, panel.height - panel.b))
                            : index === 2 ? Qt.rect(0, panel.t, panel.l, Math.max(0, panel.b - panel.t))
                            : Qt.rect(panel.r, panel.t, Math.max(0, panel.width - panel.r), Math.max(0, panel.b - panel.t))
                        x: area.x
                        y: area.y
                        width: area.width
                        height: area.height
                        visible: width > 0 && height > 0
                        clip: true
                        Image {
                            x: root.desktopBounds.x - panel.modelData.x - shadePiece.x
                            y: root.desktopBounds.y - panel.modelData.y - shadePiece.y
                            width: root.desktopBounds.width
                            height: root.desktopBounds.height
                            source: root.blurredSource
                            asynchronous: true
                            fillMode: Image.Stretch
                            smooth: true
                            visible: root.glassMode && status === Image.Ready
                        }
                        Rectangle { anchors.fill: parent; color: panel.shade }
                    }
                }

                Repeater {
                    model: 4
                    // Four cubic spans, driven by three independent damped rope nodes.
                    // Keep the exact endpoints outside the physics simulation: cursor and
                    // crop geometry must never lag behind the mouse.
                    Shape {
                        id: rope
                        required property int index
                        anchors.fill: parent
                        readonly property point anchorPoint: panel.screenCorner(index)
                        readonly property point cornerPoint: panel.cordEnd(index)
                        readonly property color cordColor: panel.cord
                        readonly property real span: Math.hypot(cornerPoint.x - anchorPoint.x,
                            cornerPoint.y - anchorPoint.y)
                        visible: panel.showCord(index) && span > 1
                        readonly property bool animate: visible
                            && (root.phase === "selecting" || root.phase === "fading")
                        readonly property bool cropActive: root.hasArea
                        property bool ready: false
                        property bool moving: false
                        // Node = [x, y, velocityX, velocityY]. The nodes persist across
                        // pointer events; a new event does not restart an animation.
                        property var nodes: []
                        readonly property var curves: buildCurves()

                        preferredRendererType: Shape.CurveRenderer
                        antialiasing: true

                        function limit(v, lo, hi) {
                            return Math.max(lo, Math.min(hi, v))
                        }

                        function restNodes() {
                            const dx = cornerPoint.x - anchorPoint.x
                            const dy = cornerPoint.y - anchorPoint.y
                            const length = Math.max(1, Math.hypot(dx, dy))
                            const horizontal = Math.abs(dx) / length
                            // Gravity acts downwards. Long, nearly horizontal ropes have
                            // more slack; near-vertical ropes remain under more tension.
                            const sag = Math.min(310, length * 0.29 * Math.pow(horizontal, 1.35))
                            const points = []
                            for (let i = 1; i <= 3; ++i) {
                                const t = i / 4
                                const x = anchorPoint.x + dx * t
                                const baseY = anchorPoint.y + dy * t
                                const drop = 4 * t * (1 - t) * sag
                                // Smoothly reduce the downward slack near the bottom edge
                                // instead of flattening the curve with a hard Y clamp.
                                const room = Math.max(0, height - baseY)
                                const y = baseY + (room > 0.001 ? room * (1 - Math.exp(-drop / room)) : 0)
                                points.push([x, y, 0, 0])
                            }
                            return points
                        }

                        function snapToRest() {
                            nodes = restNodes()
                            moving = false
                        }

                        function wake() {
                            if (!ready || !animate)
                                return
                            if (nodes.length !== 3)
                                snapToRest()
                            moving = true
                        }

                        // For an active crop, keep the whole cord on its own side of
                        // the selection. In hover mode it can sway freely across the
                        // chord. There is no animated or rounded crop coordinate.
                        function minX() {
                            return cropActive && index % 2 === 1 ? limit(cornerPoint.x, 0, width) : 0
                        }
                        function maxX() {
                            return cropActive && index % 2 === 0 ? limit(cornerPoint.x, 0, width) : width
                        }

                        function advance(dt) {
                            if (!animate || !ready) {
                                moving = false
                                return
                            }
                            const rest = restNodes()
                            if (nodes.length !== 3) {
                                nodes = rest
                                moving = false
                                return
                            }
                            // Integrate in small fixed-size substeps. This avoids a stiff
                            // or unstable spring at low FPS without per-event Behaviors.
                            const elapsed = Number.isFinite(dt) ? limit(dt, 0.001, 0.05) : 1 / 60
                            const steps = Math.max(1, Math.ceil(elapsed * 144))
                            const h = elapsed / steps
                            const lo = minX()
                            const hi = maxX()
                            const maxLag = Math.max(22, Math.min(260, span * 0.27))
                            let state = nodes.map(n => n.slice())
                            for (let step = 0; step < steps; ++step) {
                                const previous = state
                                state = previous.map((node, i) => {
                                    // Slightly different natural frequencies propagate a
                                    // soft wave from the moving end toward the screen edge.
                                    const omega = [10.5, 12.5, 15.0][i]
                                    const damping = 2 * omega * 0.53
                                    const coupling = 32
                                    const target = rest[i]
                                    const ex = node[0] - target[0]
                                    const ey = node[1] - target[1]
                                    const leftX = i > 0 ? previous[i - 1][0] - rest[i - 1][0] : 0
                                    const leftY = i > 0 ? previous[i - 1][1] - rest[i - 1][1] : 0
                                    const rightX = i < 2 ? previous[i + 1][0] - rest[i + 1][0] : 0
                                    const rightY = i < 2 ? previous[i + 1][1] - rest[i + 1][1] : 0
                                    let vx = node[2] + (-omega * omega * ex - damping * node[2]
                                        + coupling * (leftX + rightX - 2 * ex)) * h
                                    let vy = node[3] + (-omega * omega * ey - damping * node[3]
                                        + coupling * (leftY + rightY - 2 * ey)) * h
                                    let x = node[0] + vx * h
                                    let y = node[1] + vy * h
                                    // A teleport or very fast drag may stretch the rope,
                                    // but should never leave a loop far behind the cursor.
                                    const distance = Math.hypot(x - target[0], y - target[1])
                                    if (distance > maxLag) {
                                        x = target[0] + (x - target[0]) * maxLag / distance
                                        y = target[1] + (y - target[1]) * maxLag / distance
                                    }
                                    if (x < lo || x > hi) {
                                        x = limit(x, lo, hi)
                                        vx = 0
                                    }
                                    // Allow a little elastic overshoot beyond the screen;
                                    // the existing visuals.clip removes it at the edge.
                                    if (y < -24 || y > height + 24) {
                                        y = limit(y, -24, height + 24)
                                        vy = 0
                                    }
                                    return [x, y, vx, vy]
                                })
                            }
                            const settled = state.every((n, i) =>
                                Math.hypot(n[0] - rest[i][0], n[1] - rest[i][1]) < 0.16
                                && Math.hypot(n[2], n[3]) < 2)
                            nodes = settled ? rest : state
                            moving = !settled
                        }

                        function buildCurves() {
                            const inner = nodes.length === 3 ? nodes : restNodes()
                            const lo = minX()
                            const hi = maxX()
                            const points = [[anchorPoint.x, anchorPoint.y]]
                            for (let i = 0; i < 3; ++i) {
                                // The crop can change before the next animation frame.
                                // Apply the side constraint to drawing as well as physics.
                                points.push([limit(inner[i][0], lo, hi), inner[i][1]])
                            }
                            points.push([cornerPoint.x, cornerPoint.y])
                            const result = []
                            for (let i = 0; i < 4; ++i) {
                                const a = points[i]
                                const b = points[i + 1]
                                const before = points[Math.max(0, i - 1)]
                                const after = points[Math.min(4, i + 2)]
                                // Catmull-Rom to cubic Bezier: the interior joins share
                                // tangents, so the rope bends instead of forming elbows.
                                result.push([
                                    limit(a[0] + (b[0] - before[0]) / 6, lo, hi),
                                    a[1] + (b[1] - before[1]) / 6,
                                    limit(b[0] - (after[0] - a[0]) / 6, lo, hi),
                                    b[1] - (after[1] - a[1]) / 6,
                                    b[0], b[1]
                                ])
                            }
                            return result
                        }

                        Component.onCompleted: {
                            ready = true
                            snapToRest()
                        }
                        onAnimateChanged: {
                            if (ready) {
                                if (animate)
                                    snapToRest()
                                else
                                    moving = false
                            }
                        }
                        onCornerPointChanged: wake()
                        onCropActiveChanged: wake()
                        onAnchorPointChanged: {
                            if (ready && animate)
                                snapToRest()
                        }

                        FrameAnimation {
                            running: rope.animate && rope.moving
                            onTriggered: rope.advance(frameTime)
                        }

                        ShapePath {
                            fillColor: "transparent"
                            strokeColor: Qt.rgba(rope.cordColor.r, rope.cordColor.g, rope.cordColor.b, 0.22)
                            strokeWidth: 5
                            capStyle: ShapePath.RoundCap
                            startX: rope.anchorPoint.x
                            startY: rope.anchorPoint.y
                            PathCubic {
                                control1X: rope.curves[0][0]
                                control1Y: rope.curves[0][1]
                                control2X: rope.curves[0][2]
                                control2Y: rope.curves[0][3]
                                x: rope.curves[0][4]
                                y: rope.curves[0][5]
                            }
                            PathCubic {
                                control1X: rope.curves[1][0]
                                control1Y: rope.curves[1][1]
                                control2X: rope.curves[1][2]
                                control2Y: rope.curves[1][3]
                                x: rope.curves[1][4]
                                y: rope.curves[1][5]
                            }
                            PathCubic {
                                control1X: rope.curves[2][0]
                                control1Y: rope.curves[2][1]
                                control2X: rope.curves[2][2]
                                control2Y: rope.curves[2][3]
                                x: rope.curves[2][4]
                                y: rope.curves[2][5]
                            }
                            PathCubic {
                                control1X: rope.curves[3][0]
                                control1Y: rope.curves[3][1]
                                control2X: rope.curves[3][2]
                                control2Y: rope.curves[3][3]
                                x: rope.curves[3][4]
                                y: rope.curves[3][5]
                            }
                        }

                        ShapePath {
                            fillColor: "transparent"
                            strokeColor: rope.cordColor
                            strokeWidth: 2.0
                            capStyle: ShapePath.RoundCap
                            startX: rope.anchorPoint.x
                            startY: rope.anchorPoint.y
                            PathCubic {
                                control1X: rope.curves[0][0]
                                control1Y: rope.curves[0][1]
                                control2X: rope.curves[0][2]
                                control2Y: rope.curves[0][3]
                                x: rope.curves[0][4]
                                y: rope.curves[0][5]
                            }
                            PathCubic {
                                control1X: rope.curves[1][0]
                                control1Y: rope.curves[1][1]
                                control2X: rope.curves[1][2]
                                control2Y: rope.curves[1][3]
                                x: rope.curves[1][4]
                                y: rope.curves[1][5]
                            }
                            PathCubic {
                                control1X: rope.curves[2][0]
                                control1Y: rope.curves[2][1]
                                control2X: rope.curves[2][2]
                                control2Y: rope.curves[2][3]
                                x: rope.curves[2][4]
                                y: rope.curves[2][5]
                            }
                            PathCubic {
                                control1X: rope.curves[3][0]
                                control1Y: rope.curves[3][1]
                                control2X: rope.curves[3][2]
                                control2Y: rope.curves[3][3]
                                x: rope.curves[3][4]
                                y: rope.curves[3][5]
                            }
                        }
                    }
                }

                Rectangle {
                    x: panel.cut.x
                    y: panel.cut.y
                    width: panel.cut.width
                    height: panel.cut.height
                    visible: panel.cutout
                    color: "transparent"
                    border.color: panel.cord
                    border.width: 1.5
                    antialiasing: true
                }

                // Before a drag, all four elastic cords share this one node.
                // Keep its position unanimated; it is the actual crop cursor.
                Rectangle {
                    x: panel.localPointer.x - width / 2
                    y: panel.localPointer.y - height / 2
                    width: 18
                    height: width
                    radius: width / 2
                    color: panel.cord
                    antialiasing: true
                    visible: !root.hasArea && panel.pointerOnScreen
                }

                Repeater {
                    model: 4
                    Rectangle {
                        required property int index
                        readonly property point point: panel.cropCorner(index)
                        x: point.x - width / 2
                        y: point.y - height / 2
                        width: 18
                        height: width
                        radius: width / 2
                        color: panel.cord
                        antialiasing: true
                        visible: panel.cutout && panel.containsCorner(point)
                    }
                }

                Rectangle {
                    id: instructions
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 26
                    width: hintText.implicitWidth + 28
                    height: 34
                    radius: 17
                    color: Theme.opaqueSurface
                    border.color: Theme.outlineVariant
                    border.width: 1
                    visible: !root.dragging && !root.awaitingAction
                    Text {
                        id: hintText
                        anchors.centerIn: parent
                        text: "Drag to capture  ·  Esc to cancel"
                        color: Theme.surfaceText
                        font.pixelSize: 12
                    }
                }

                Rectangle {
                    id: dimensions
                    readonly property bool above: panel.cut.y >= height + 10
                    readonly property bool below: panel.cut.y + panel.cut.height + height + 10 <= panel.height
                    width: sizeText.implicitWidth + 22
                    height: 28
                    radius: 14
                    x: Math.max(5, Math.min(panel.width - width - 5, panel.cut.x + (panel.cut.width - width) / 2))
                    y: above ? panel.cut.y - height - 7 : panel.cut.y + panel.cut.height + 7
                    visible: root.dragging && panel.cutout && (above || below) && panel.containsCorner(panel.cropCorner(0))
                    color: Theme.opaqueSurface
                    border.color: panel.cord
                    border.width: 1
                    Text {
                        id: sizeText
                        anchors.centerIn: parent
                        text: root.selection.width + " × " + root.selection.height
                        color: Theme.surfaceText
                        font.pixelSize: 12
                    }
                }
            }

            Shortcut {
                sequence: "Escape"
                context: Qt.WindowShortcut
                enabled: root.phase === "selecting"
                autoRepeat: false
                onActivated: root.finish("cancel")
            }
            Shortcut {
                sequences: ["Return", "Enter", "S"]
                context: Qt.WindowShortcut
                enabled: root.phase === "selecting" && root.awaitingAction
                autoRepeat: false
                onActivated: root.chooseAction("save")
            }
            Shortcut {
                sequence: "C"
                context: Qt.WindowShortcut
                enabled: root.phase === "selecting" && root.awaitingAction
                autoRepeat: false
                onActivated: root.chooseAction("copy")
            }
            Shortcut {
                sequence: "R"
                context: Qt.WindowShortcut
                enabled: root.phase === "selecting" && root.awaitingAction
                autoRepeat: false
                onActivated: root.recrop()
            }
            MouseArea {
                anchors.fill: parent
                enabled: root.phase === "selecting"
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                preventStealing: true
                hoverEnabled: true
                cursorShape: root.awaitingAction ? Qt.ArrowCursor : Qt.CrossCursor
                onEntered: {
                    if (!root.dragging && containsMouse)
                        root.move(panel.modelData.x + mouseX, panel.modelData.y + mouseY)
                }
                onPressed: mouse => {
                    if (mouse.button === Qt.RightButton)
                        root.finish("cancel")
                    else
                        root.press(panel.modelData.x + mouse.x, panel.modelData.y + mouse.y)
                }
                onPositionChanged: mouse => {
                    root.move(panel.modelData.x + mouse.x, panel.modelData.y + mouse.y)
                }
                onReleased: mouse => {
                    if (mouse.button === Qt.LeftButton)
                        root.release(panel.modelData.x + mouse.x, panel.modelData.y + mouse.y, panel.modelData.name)
                }
                onCanceled: if (root.phase === "selecting" && root.dragging) root.finish("cancel")
            }

            Rectangle {
                id: actionMenu
                z: 10
                readonly property real margin: 8
                readonly property real gap: 12
                readonly property real cropCenterX: (panel.l + panel.r) / 2
                readonly property real cropCenterY: (panel.t + panel.b) / 2
                readonly property bool fitsBelow: panel.b + gap + height <= panel.height - margin
                readonly property bool fitsAbove: panel.t - gap - height >= margin
                readonly property bool fitsRight: panel.r + gap + width <= panel.width - margin
                readonly property bool fitsLeft: panel.l - gap - width >= margin
                property real menuProgress: root.awaitingAction ? 1 : 0
                Behavior on menuProgress {
                    NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                }
                width: Math.min(216, Math.max(1, panel.width - 2 * margin))
                height: actionsColumn.implicitHeight + 16
                x: Math.max(margin, Math.min(panel.width - width - margin,
                    fitsBelow || fitsAbove ? cropCenterX - width / 2
                    : fitsRight ? panel.r + gap : fitsLeft ? panel.l - gap - width
                    : cropCenterX - width / 2))
                y: Math.max(margin, Math.min(panel.height - height - margin,
                    fitsBelow ? panel.b + gap : fitsAbove ? panel.t - gap - height
                    : cropCenterY - height / 2))
                visible: root.actionScreen === panel.modelData.name && menuProgress > 0
                enabled: root.phase === "selecting" && root.awaitingAction
                opacity: root.selectionOpacity * menuProgress
                radius: 16
                antialiasing: true
                color: Theme.opaqueSurface
                border.color: Theme.outlineVariant
                border.width: 1

                // Absorb clicks in the menu's padding without starting another crop.
                MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

                Column {
                    id: actionsColumn
                    x: 8
                    y: 8
                    width: Math.max(0, actionMenu.width - 16)
                    spacing: 4
                    Text {
                        width: parent.width
                        height: 24
                        verticalAlignment: Text.AlignVCenter
                        horizontalAlignment: Text.AlignHCenter
                        text: root.selection.width + " \u00d7 " + root.selection.height
                        color: Theme.surfaceVariantText
                        font.pixelSize: 12
                        elide: Text.ElideRight
                    }
                    Repeater {
                        model: [
                            { label: "Save & Copy", key: "Enter / S", action: "save" },
                            { label: "Copy Only", key: "C", action: "copy" },
                            { label: "Recrop", key: "R", action: "recrop" }
                        ]
                        Rectangle {
                            id: actionButton
                            required property var modelData
                            width: actionsColumn.width
                            height: 35
                            radius: 9
                            color: actionHit.pressed ? Theme.surfaceHighest
                                : actionHit.containsMouse ? Theme.surfaceHigh : Theme.surfaceContainer
                            Behavior on color { ColorAnimation { duration: 120 } }
                            Text {
                                anchors.left: parent.left
                                anchors.leftMargin: 10
                                anchors.right: actionKey.left
                                anchors.rightMargin: 4
                                anchors.verticalCenter: parent.verticalCenter
                                text: actionButton.modelData.label
                                color: Theme.surfaceText
                                font.pixelSize: 13
                                elide: Text.ElideRight
                            }
                            Text {
                                id: actionKey
                                anchors.right: parent.right
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                text: actionButton.modelData.key
                                color: Theme.surfaceVariantText
                                font.pixelSize: 11
                            }
                            MouseArea {
                                id: actionHit
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: mouse => {
                                    if (actionButton.modelData.action === "recrop") {
                                        const point = actionHit.mapToItem(visuals, mouse.x, mouse.y)
                                        root.recrop(panel.modelData.x + point.x, panel.modelData.y + point.y)
                                    } else {
                                        root.chooseAction(actionButton.modelData.action)
                                    }
                                }
                            }
                        }
                    }
                    Text {
                        width: parent.width
                        height: 20
                        verticalAlignment: Text.AlignVCenter
                        horizontalAlignment: Text.AlignHCenter
                        text: "Esc to cancel"
                        color: Theme.surfaceVariantText
                        font.pixelSize: 11
                    }
                }
            }
        }
    }

    Variants {
        model: root.edgeVisible ? Quickshell.screens : []

        PanelWindow {
            id: edgePanel
            required property ShellScreen modelData
            screen: modelData
            visible: true
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            mask: Region {}
            WlrLayershell.layer: WlrLayer.Overlay
            // Reuse the no_anim/order rule from the old full screenshot effect.
            WlrLayershell.namespace: "uwu-screenshot-flash"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            readonly property real inset: 4
            readonly property real spanX: Math.max(1, width - 2 * inset)
            readonly property real spanY: Math.max(1, height - 2 * inset)
            readonly property real perimeter: 2 * (spanX + spanY)
            readonly property color accent: Theme.primary

            // Unwrap the perimeter into five fixed, straight tracks,
            // starting at the top center. Each track is a small clipped
            // rectangle; we slide two gradient strips along the same path.
            // Unlike changing ShapePath points each frame, this uses native
            // Qt Quick rectangle geometry with a fixed gradient and clip.
            function edgeSegment(index) {
                const w = spanX
                const h = spanY
                const i = inset
                switch (index) {
                case 0: return {x: i + w / 2, y: i, length: w / 2, start: 0, angle: 0}
                case 1: return {x: i + w, y: i, length: h, start: w / 2, angle: 90}
                case 2: return {x: i + w, y: i + h, length: w, start: w / 2 + h, angle: 180}
                case 3: return {x: i, y: i + h, length: h, start: 1.5 * w + h, angle: 270}
                default: return {x: i, y: i, length: w / 2, start: 1.5 * w + 2 * h, angle: 0}
                }
            }

            Repeater {
                model: 2
                Item {
                    id: sweep
                    required property int index
                    anchors.fill: parent
                    // The second sweep is a mirror of the first. Both
                    // start at the same point and cross without stopping.
                    transform: Scale {
                        origin.x: sweep.width / 2
                        xScale: sweep.index === 0 ? 1 : -1
                    }

                    Repeater {
                        model: 5
                        Item {
                            id: segment
                            required property int index
                            readonly property var track: edgePanel.edgeSegment(index)
                            readonly property real head: root.edgeProgress * edgePanel.perimeter
                            readonly property real glowLength: edgePanel.perimeter * 0.22
                            readonly property real coreLength: edgePanel.perimeter * 0.14
                            // Extend only at internal corners to keep the
                            // strips joined while turning. The two ends at
                            // the top center must not extend past the lap.
                            readonly property real before: index === 0 ? 0 : Math.min(3, track.length / 2)
                            readonly property real after: index === 4 ? 0 : Math.min(3, track.length / 2)
                            x: track.x
                            y: track.y
                            width: track.length
                            height: 8
                            transform: Rotation { origin.x: 0; origin.y: 0; angle: segment.track.angle }

                            Item {
                                id: edgeClip
                                x: -segment.before
                                y: -4
                                width: segment.track.length + segment.before + segment.after
                                height: 8
                                clip: true
                                visible: segment.head > segment.track.start - segment.before
                                    && segment.head - segment.glowLength < segment.track.start + segment.track.length + segment.after

                                Rectangle {
                                    x: segment.head - segment.glowLength - segment.track.start - edgeClip.x
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: segment.glowLength
                                    height: 5.5
                                    radius: height / 2
                                    antialiasing: true
                                    gradient: Gradient {
                                        orientation: Gradient.Horizontal
                                        GradientStop { position: 0; color: Qt.rgba(edgePanel.accent.r, edgePanel.accent.g, edgePanel.accent.b, 0) }
                                        GradientStop { position: 0.35; color: Qt.rgba(edgePanel.accent.r, edgePanel.accent.g, edgePanel.accent.b, 0.08) }
                                        GradientStop { position: 0.80; color: Qt.rgba(edgePanel.accent.r, edgePanel.accent.g, edgePanel.accent.b, 0.30) }
                                        GradientStop { position: 1; color: Qt.rgba(edgePanel.accent.r, edgePanel.accent.g, edgePanel.accent.b, 0) }
                                    }
                                }
                                Rectangle {
                                    x: segment.head - segment.coreLength - segment.track.start - edgeClip.x
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: segment.coreLength
                                    height: 2.5
                                    radius: height / 2
                                    antialiasing: true
                                    gradient: Gradient {
                                        orientation: Gradient.Horizontal
                                        GradientStop { position: 0; color: Qt.rgba(edgePanel.accent.r, edgePanel.accent.g, edgePanel.accent.b, 0) }
                                        GradientStop { position: 0.30; color: Qt.rgba(edgePanel.accent.r, edgePanel.accent.g, edgePanel.accent.b, 0.35) }
                                        GradientStop { position: 0.86; color: edgePanel.accent }
                                        GradientStop { position: 1; color: Qt.rgba(edgePanel.accent.r, edgePanel.accent.g, edgePanel.accent.b, 0) }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
