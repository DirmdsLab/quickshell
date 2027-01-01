pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import "../module"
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
        requestDir = ""
        result = ""
        owner = null
        settings = ({})
        optionsFile.path = ""
        if (window)
            window.closeMenu("dmenu")
    }

    function finish(reply) {
        if (requestDir && !result)
            result = reply
    }

    function cancel() {
        if (!requestDir || result)
            return

        finish("cancel")
        if (owner)
            owner.closeMenu("dmenu")
    }

    onOwnerChanged: if (requestDir && !owner) finish("cancel")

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
            root.finish(accepted ? "ok:" + value : "cancel")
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
            if (!root.owner || !root.owner.openDmenu({
                prompt: root.prompt,
                options: options,
                allowCustom: root.allowCustom,
                settings: root.settings
            })) {
                root.finish("error:The prompt is unavailable on this monitor.")
            }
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
