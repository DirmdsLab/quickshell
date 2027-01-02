pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "../module"
import "../module/dmenu"
import "../core"

Item {
    id: root

    required property DesktopOverlay overlay
    required property var monitorOverlays
    property DesktopOverlay owner: null
    property string requestDir: ""
    property string prompt: ""
    property bool allowCustom: true
    property var settings: ({})
    property string result: ""
    readonly property bool modalRequested: !!requestDir && settings.exclusiveInput === true
    property bool modalShown: false
    property string modalReply: ""

    function settleModal() {
        if (!modalShown || modalMenu.open || modalMenu.transitionProgress > 0 || !modalReply)
            return
        const replyValue = modalReply
        modalReply = ""
        // Keep the exclusive surface mapped until the close animation is done.
        // The normal 100ms reply timer then lets the caller open the next prompt.
        modalShown = false
        finish(replyValue)
    }

    function abortModal() {
        modalShown = false
        modalReply = ""
        if (modalMenu.open)
            modalMenu.hide()
    }

    function openModal(request) {
        if (!owner || Preferences.overlaysPaused || owner.interactionPaused)
            return false
        // Other panels must not compete for the seat's keyboard focus.
        owner.activated("dmenu")
        owner.dismissPanels()
        modalReply = ""
        modalMenu.prepare(request)
        modalShown = true
        modalMenu.show()
        modalMenu.focusPanel()
        Qt.callLater(() => {
            if (root.modalShown && modalMenu.open)
                modalMenu.focusPanel()
        })
        return true
    }


    function openRequest(path, label, custom, settings) {
        if (Preferences.overlaysPaused)
            return "cancel"
        if (requestDir)
            return "A prompt is already active."
        if (!path.startsWith("/") || !/\/uwu-dmenu-[a-zA-Z0-9]+$/.test(path))
            return "Invalid prompt request directory."

        const window = settings.monitor
            ? monitorOverlays.find(overlay => overlay.screen?.name === settings.monitor)
            : overlay
        if (!window)
            return settings.monitor ? "Unknown monitor: " + settings.monitor : "No monitor is available."

        owner = window
        prompt = label
        allowCustom = custom
        root.settings = settings
        requestDir = path
        optionsFile.path = path + "/options"
        return "ok"
    }

    function release() {
        const window = owner
        const wasModal = modalRequested
        abortModal()
        requestDir = ""
        result = ""
        owner = null
        settings = ({})
        optionsFile.path = ""
        if (window && !wasModal)
            window.closeMenu("dmenu")
    }

    function finish(reply) {
        if (requestDir && !result)
            result = reply
    }

    function cancel() {
        if (!requestDir || result)
            return

        if (modalRequested)
            abortModal()
        finish("cancel")
        if (owner && !modalRequested)
            owner.closeMenu("dmenu")
    }

    onOwnerChanged: if (requestDir && !owner) cancel()

    Connections {
        target: Preferences
        function onOverlaysPausedChanged() {
            if (Preferences.overlaysPaused)
                root.cancel()
        }
    }

    Connections {
        target: root.owner
        function onDmenuFinished(accepted, value) {
            if (!root.modalRequested)
                root.finish(accepted ? "ok:" + value : "cancel")
        }
    }

    // Opt-in only. Map a new layer with Exclusive set from the start rather
    // than toggling keyboard interactivity on the persistent overlay surface.
    // A transparent input shield prevents clicks/refocus through the gaps.
    PanelWindow {
        id: modalWindow
        screen: root.owner?.screen || null
        anchors { top: true; right: true; bottom: true; left: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "uwu-opacity-menu"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        color: "transparent"
        visible: root.modalShown

        readonly property bool keyboardOpen: root.owner?.virtualKeyboardOpen === true
        readonly property rect keyboardRect: root.owner?.virtualKeyboardRect || Qt.rect(0, 0, 0, 0)
        property bool grabReady: false
        onVisibleChanged: grabReady = false
        onKeyboardOpenChanged: grabReady = false

        // The full surface owns pointer input; preserve the existing virtual
        // keyboard's input hole when it is visible on this output.
        mask: Region {
            width: modalWindow.width
            height: modalWindow.height
            Region {
                intersection: Intersection.Subtract
                x: Math.round(modalWindow.keyboardRect.x)
                y: Math.round(modalWindow.keyboardRect.y)
                width: modalWindow.keyboardOpen ? Math.round(modalWindow.keyboardRect.width) : 0
                height: modalWindow.keyboardOpen ? Math.round(modalWindow.keyboardRect.height) : 0
            }
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onClicked: if (modalMenu.open) modalMenu.hide()
            onWheel: wheel => { wheel.accepted = true }
        }

        Dmenu {
            id: modalMenu
            focus: true
            onFinished: (accepted, value) => {
                if (!root.modalShown || !root.modalRequested)
                    return
                root.modalReply = accepted ? "ok:" + value : "cancel"
                root.settleModal()
            }
            onTransitionProgressChanged: root.settleModal()
        }

        Timer {
            // Exclusive keyboard focus already applies on map; this short
            // delay lets Wayland commit the full input region before the grab.
            interval: 40
            running: modalWindow.visible && !modalWindow.keyboardOpen && !modalWindow.grabReady
            onTriggered: modalWindow.grabReady = true
        }

        HyprlandFocusGrab {
            windows: [modalWindow]
            active: !!Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") && modalWindow.visible
                && !modalWindow.keyboardOpen && modalWindow.grabReady
            onActiveChanged: {
                if (active && modalMenu.open)
                    modalMenu.focusPanel()
            }
            onCleared: {
                if (modalWindow.visible && !modalWindow.keyboardOpen && modalMenu.open)
                    modalMenu.hide()
            }
        }
    }

    FileView {
        id: optionsFile
        printErrors: false

        onLoaded: {
            if (!root.requestDir || root.result)
                return

            const data = text().replace(/\r\n/g, "\n")
            const options = data ? data.replace(/\n$/, "").split("\n") : []
            const request = {
                prompt: root.prompt,
                options: options,
                allowCustom: root.allowCustom,
                settings: root.settings
            }
            const opened = root.modalRequested ? root.openModal(request)
                : root.owner && root.owner.openDmenu(request)
            if (!opened)
                root.finish("error:The prompt is unavailable on this monitor.")
        }

        onLoadFailed: if (root.requestDir) root.finish("error:Could not read the prompt options.")
    }

    // Repeat the result until acknowledged in case the prompt closes before
    // the calling script has subscribed to the signal.
    Timer {
        running: !!root.result
        interval: 100
        repeat: true
        onTriggered: reply.done(root.result)
    }

    Timer {
        running: !!root.result
        interval: 10000
        onTriggered: root.release()
    }

    IpcHandler {
        target: "dmenu"

        function open(path: string, prompt: string, allowCustom: bool): string {
            return root.openRequest(path, prompt, allowCustom, {})
        }

        function openConfigured(path: string, prompt: string, allowCustom: bool, options: string): string {
            let settings
            try {
                settings = JSON.parse(options)
            } catch (error) {
                return "Invalid menu settings."
            }
            if (!settings || typeof settings !== "object" || Array.isArray(settings))
                return "Invalid menu settings."
            return root.openRequest(path, prompt, allowCustom, settings)
        }

        function close(path: string): void {
            if (path === root.requestDir)
                root.release()
        }
    }

    IpcHandler {
        id: reply
        enabled: !!root.requestDir
        target: root.requestDir.slice(root.requestDir.lastIndexOf("/") + 1)
        signal done(value: string)
    }
}
