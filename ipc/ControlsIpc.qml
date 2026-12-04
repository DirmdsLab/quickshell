pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

Item {
    id: root

    required property var notificationCenter
    required property var notificationIsland
    signal settingsRequested(string page)

    IpcHandler {
        target: "appearance"

        function setTheme(mode: string): void {
            if (mode === "light" || mode === "dark")
                Preferences.apply("mode", mode)
        }

        function toggleTheme(): void {
            setTheme(Theme.dark ? "light" : "dark")
        }

        function toggleEdgeHover(): void {
            Preferences.apply("edgeHover", !Preferences.edgeHover)
        }

        function disableEdgeHover(): void {
            Preferences.apply("edgeHover", false)
        }

        function enableEdgeHover(): void {
            Preferences.apply("edgeHover", true)
        }

        function toggleOverlays(): void { Preferences.overlaysPaused = !Preferences.overlaysPaused }
        function disableOverlays(): void { Preferences.overlaysPaused = true }
        function enableOverlays(): void { Preferences.overlaysPaused = false }

        function toggleCompiz(): void {
            Preferences.apply("compizEnabled", !Preferences.compizEnabled)
        }

        function setCompizElasticity(percent: int): void {
            Preferences.setCompizElasticity(percent)
        }

        function setWorkspaceOpacity(percent: int): void {
            Preferences.setWorkspaceOpacity(percent)
        }

        function stepWorkspaceOpacity(delta: int): void {
            Preferences.setWorkspaceOpacity(Preferences.workspaceOpacity + delta)
        }

        function setWorkspaceBlur(percent: int): void {
            Preferences.setWorkspaceBlur(percent)
        }

        function stepWorkspaceBlur(delta: int): void {
            Preferences.setWorkspaceBlur(Preferences.workspaceBlur + delta)
        }

        function setWorkspaceBlue(shade: string): void {
            Preferences.setWorkspaceBlue(shade)
        }

        function setScreenTimeout(seconds: int): void {
            if (Preferences.timeoutOptions.includes(seconds))
                Preferences.apply("screenTimeout", seconds)
        }
    }

    IpcHandler {
        target: "controls"

        function toggleInternet(): void { SystemState.toggleInternet() }
        function toggleWifi(): void { SystemState.setWifi(!SystemState.wifiEnabled) }
        function toggleBluetooth(): void { SystemState.setBluetooth(!SystemState.bluetoothEnabled) }
        function toggleHotspot(): void { SystemState.toggleHotspot() }
        function toggleAirplane(): void { SystemState.toggleAirplane() }

        function setBrightness(percent: int): void { SystemState.setBrightness(percent) }
        function stepBrightness(delta: int): void { SystemState.setBrightness(SystemState.brightness + delta) }
        function setVolume(percent: int): void { SystemState.setLevel(SystemState.sink, percent) }
        function stepVolume(delta: int): void { SystemState.setLevel(SystemState.sink, SystemState.volume + delta) }
        function toggleMute(): void { SystemState.toggleMute(SystemState.sink) }

        function setMicrophone(percent: int): void { SystemState.setLevel(SystemState.source, percent) }
        function stepMicrophone(delta: int): void {
            SystemState.setLevel(SystemState.source, SystemState.microphoneVolume + delta)
        }
        function toggleMicrophoneMute(): void { SystemState.toggleMute(SystemState.source) }

        function nextAudioOutput(): void {
            const outputs = SystemState.outputDevices
            if (outputs.length > 0)
                SystemState.selectOutput(outputs[(outputs.indexOf(SystemState.sink) + 1) % outputs.length])
        }

        function toggleBatterySaver(): void {
            if (SystemState.status.profile) {
                const profile = SystemState.status.profile === "power-saver" ? "balanced" : "power-saver"
                SystemState.control("Battery saver", ["profile", profile])
            }
        }

        function lock(): void {
            if (SystemState.status.lock === "yes")
                SystemState.lock()
        }

        function openHome(): void { SystemState.openHome() }
        function openCache(): void { SystemState.openCache() }
        function openUpdates(): void { SystemState.openUpdates() }

        function openConnections(): void {
            if (SystemState.status.networkEditor === "yes")
                Quickshell.execDetached(["nm-connection-editor"])
        }

        function openBluetoothManager(): void {
            if (SystemState.status.bluetoothManager === "yes")
                Quickshell.execDetached(["blueman-manager"])
        }

        function openFlatpakPermissions(): void {
            if (SystemState.status.permissions === "yes")
                Quickshell.execDetached(["flatseal"])
        }
    }

    IpcHandler {
        target: "notifications"

        function openHistory(): void { root.settingsRequested("notifications") }
        function toggleDnd(): void { Preferences.apply("doNotDisturb", !Preferences.doNotDisturb) }
        function toggleHistory(): void { Preferences.apply("keepHistory", !Preferences.keepHistory) }
        function toggleSound(): void {
            if (SystemState.status.sound === "yes" || Preferences.notificationSound)
                Preferences.apply("notificationSound", !Preferences.notificationSound)
        }
        function toggleApp(app: string): void {
            if (app.trim())
                Preferences.toggleApp(app)
        }
        function clearHistory(): void { root.notificationCenter.clearHistory() }
        function dismissLatest(): void {
            if (root.notificationIsland.current)
                root.notificationIsland.current.dismiss()
        }
        function toggleStack(): void {
            if (root.notificationIsland.count > 1)
                root.notificationIsland.expanded = !root.notificationIsland.expanded
        }
    }
}
