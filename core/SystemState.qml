pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower

Item {
    id: root
    visible: false

    readonly property string helper: Quickshell.shellPath("scripts/system-controls")
    property var status: ({})
    property string error: ""
    property string message: ""
    property bool live: false
    property string action: ""
    property bool pollAgain: false
    property real pendingBrightness: -1
    property real requestedBrightness: -1

    readonly property bool networkAvailable: Networking.backend === NetworkBackendType.NetworkManager
    readonly property var wifiDevices: Networking.devices.values.filter(device =>
        device.type === DeviceType.Wifi && device.nmManaged)
    readonly property var wifiDevice: activeHotspot || wifiDevices.find(device => device.connected) || wifiDevices[0] || null
    readonly property bool internetAvailable: networkAvailable
        && (status.internet === "enabled" || status.internet === "disabled")
    readonly property bool internetEnabled: status.internet === "enabled"
    readonly property bool networkingBusy: ["Internet", "Hotspot", "Airplane mode"].includes(action)
    readonly property bool wifiEnabled: networkAvailable && Networking.wifiEnabled
    readonly property var activeHotspot: wifiDevices.find(device => device.mode === WifiDeviceMode.AccessPoint) || null
    readonly property bool hotspotEnabled: activeHotspot !== null
    readonly property var hotspotDevice: activeHotspot || wifiDevices.find(device =>
        (status.hotspot || "").split(",").includes(device.name)) || null
    readonly property bool airplaneAvailable: status.airplane === "on" || status.airplane === "off"
    readonly property bool airplaneEnabled: status.airplane === "on"
    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool bluetoothEnabled: !!adapter && adapter.enabled
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    readonly property var outputDevices: Pipewire.nodes.values.filter(node => node.isSink && !node.isStream)
    readonly property real volume: sink && sink.audio ? sink.audio.volume * 100 : 0
    readonly property real microphoneVolume: source && source.audio ? source.audio.volume * 100 : 0
    readonly property bool muted: !!sink && !!sink.audio && sink.audio.muted
    readonly property bool microphoneMuted: !!source && !!source.audio && source.audio.muted
    readonly property bool brightnessAvailable: typeof status.brightness === "string" && /^\d+$/.test(status.brightness)
    readonly property real brightness: requestedBrightness >= 0 ? requestedBrightness
        : brightnessAvailable ? Number(status.brightness) : 0
    readonly property var battery: UPower.devices.values.find(device => device.isLaptopBattery && device.isPresent) || null

    function refresh() {
        if (probe.running) {
            pollAgain = true
            return
        }
        probe.running = true
    }

    function run(label, command) {
        if (operation.running)
            return
        error = ""
        message = ""
        action = label
        operation.command = [helper, "run"].concat(command)
        operation.running = true
    }

    function control(label, args) {
        run(label, [helper].concat(args))
    }

    function toggleInternet() {
        if (internetAvailable)
            control("Internet", ["networking", internetEnabled ? "off" : "on"])
    }

    function setWifi(enabled) {
        if (networkAvailable && wifiDevice && !airplaneEnabled)
            Networking.wifiEnabled = enabled
    }

    function setBluetooth(enabled) {
        if (adapter && !airplaneEnabled)
            adapter.enabled = enabled
    }

    function toggleHotspot() {
        if (hotspotDevice && !airplaneEnabled)
            control("Hotspot", [hotspotEnabled ? "hotspot-off" : "hotspot-on", hotspotDevice.name])
    }

    function toggleAirplane() {
        if (airplaneAvailable)
            control("Airplane mode", ["airplane", airplaneEnabled ? "off" : "on"])
    }

    function setBrightness(value) {
        if (!brightnessAvailable)
            return
        requestedBrightness = Math.max(1, Math.min(100, Math.round(value)))
        pendingBrightness = requestedBrightness
        brightnessDelay.restart()
    }

    function writeBrightness() {
        if (brightnessWrite.running || pendingBrightness < 0)
            return
        brightnessWrite.command = [helper, "brightness", String(pendingBrightness)]
        pendingBrightness = -1
        brightnessWrite.running = true
    }

    function setLevel(node, level) {
        if (node && node.audio)
            node.audio.volume = Math.max(0, Math.min(1, level / 100))
    }

    function toggleMute(node) {
        if (node && node.audio)
            node.audio.muted = !node.audio.muted
    }

    function selectOutput(node) {
        if (node)
            Pipewire.preferredDefaultAudioSink = node
    }

    function outputName(node) {
        return node ? node.description || node.nickname || node.name : "No audio device"
    }

    function openHome() {
        run("Open Home", ["xdg-open", Quickshell.env("HOME")])
    }

    function openCache() {
        run("Open Cache", ["xdg-open", Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache"])
    }

    function openUpdates() {
        const manager = status.updates
        if (!manager)
            return
        const args = manager === "discover" ? ["--mode", "update"]
            : manager === "gnome-software" ? ["--mode=updates"] : ["--updates"]
        Quickshell.execDetached([manager].concat(args))
    }

    function lock() {
        Quickshell.execDetached([helper, "lock"])
    }

    PwObjectTracker {
        objects: [root.sink, root.source].filter(node => node !== null && node !== undefined)
    }

    Process {
        id: operation
        stdout: StdioCollector {}
        stderr: StdioCollector { id: operationError }

        onExited: (code, status) => {
            root.error = code === 0 && status === 0 ? ""
                : root.action + ": " + (operationError.text.trim().split("\n")[0] || "The command failed.")
            if (!root.error && ["Wallpaper", "Default app"].includes(root.action))
                root.message = root.action + " updated."
            root.action = ""
            root.refresh()
        }
    }

    Timer {
        id: brightnessDelay
        interval: 90
        onTriggered: root.writeBrightness()
    }

    Process {
        id: brightnessWrite
        stdout: StdioCollector {}
        stderr: StdioCollector { id: brightnessError }

        onExited: (code, status) => {
            if (code !== 0 || status !== 0)
                root.error = "Brightness: " + (brightnessError.text.trim().split("\n")[0] || "Access is unavailable.")
            if (root.pendingBrightness >= 0 && !brightnessDelay.running)
                root.writeBrightness()
            root.refresh()
        }
    }

    Process {
        id: probe
        command: [root.helper, "status"]
        stdout: StdioCollector { id: snapshot }

        onExited: (code, status) => {
            if (code === 0 && status === 0) {
                const next = {}
                for (const line of snapshot.text.split("\n")) {
                    const delimiter = line.indexOf("=")
                    if (delimiter > 0)
                        next[line.slice(0, delimiter)] = line.slice(delimiter + 1)
                }
                root.status = next
            }
            if (root.pollAgain) {
                root.pollAgain = false
                Qt.callLater(root.refresh)
            } else if (!brightnessWrite.running && root.pendingBrightness < 0 && !brightnessDelay.running) {
                root.requestedBrightness = -1
            }
        }
    }

    Timer {
        interval: 2400
        repeat: true
        running: root.live
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    Component.onCompleted: refresh()
}
