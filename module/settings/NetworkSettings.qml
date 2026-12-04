pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Networking
import Quickshell.Io
import "../../core"
import "../../ui"

ColumnLayout {
    id: root

    property var scanDevice: null
    property var pendingNetwork: null
    property string feedback: ""
    property string hotspotPassword: ""
    readonly property var wifiDevice: SystemState.wifiDevice

    spacing: 8

    SettingRow {
        Layout.fillWidth: true
        label: "Navbar speed unit"
        detail: "Applies to upload and download."

        ActionButton {
            text: "Mbps"
            selected: Preferences.networkSpeedUnit === "Mbps"
            onClicked: Preferences.apply("networkSpeedUnit", "Mbps")
        }

        ActionButton {
            text: "MB/s"
            selected: Preferences.networkSpeedUnit === "MB/s"
            onClicked: Preferences.apply("networkSpeedUnit", "MB/s")
        }
    }

    function stopScan() {
        if (scanDevice)
            scanDevice.scannerEnabled = false
        scanDevice = null
    }

    function scan() {
        if (scanDevice) {
            stopScan()
            return
        }
        if (wifiDevice) {
            scanDevice = wifiDevice
            wifiDevice.scannerEnabled = true
        }
    }

    function connectTo(network) {
        feedback = ""
        pendingNetwork = network
        password.clear()
        if (network.connected)
            network.disconnect()
        else
            network.connect()
    }

    onWifiDeviceChanged: stopScan()
    Component.onDestruction: stopScan()

    Connections {
        target: SystemState
        function onActiveHotspotChanged() { root.hotspotPassword = "" }
    }

    Process {
        id: hotspotCredentials
        stdout: StdioCollector { id: hotspotResult }
        onExited: (code, status) => {
            if (SystemState.hotspotEnabled)
                root.hotspotPassword = code === 0 && status === 0 && hotspotResult.text.trim()
                    ? "Password: " + hotspotResult.text.trim() : "Hotspot password unavailable."
        }
    }

    Connections {
        target: root.pendingNetwork
        function onConnectedChanged() {
            if (root.pendingNetwork.connected) {
                password.clear()
                root.feedback = ""
            }
        }
        function onConnectionFailed(reason) {
            const network = root.pendingNetwork
            if (!network)
                return
            const supportsPsk = [WifiSecurityType.WpaPsk, WifiSecurityType.Wpa2Psk, WifiSecurityType.Sae]
                .includes(network.security)
            if (reason === ConnectionFailReason.NoSecrets && supportsPsk) {
                root.feedback = "Enter the Wi-Fi password for " + network.name + "."
                password.forceActiveFocus()
            } else {
                root.feedback = "Connection failed: " + ConnectionFailReason.toString(reason)
                    + ". Use Connection profiles for advanced authentication."
            }
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Internet"
        detail: "Enable or disable connections managed by NetworkManager."

        ActionButton {
            text: SystemState.internetEnabled ? "On" : "Off"
            selected: SystemState.internetEnabled
            enabled: SystemState.internetAvailable && !SystemState.networkingBusy
            onClicked: SystemState.toggleInternet()
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Wi-Fi"
        detail: !SystemState.networkAvailable ? "NetworkManager unavailable"
            : !root.wifiDevice ? "No managed Wi-Fi adapter" : root.wifiDevice.name

        ActionButton {
            text: SystemState.wifiEnabled ? "On" : "Off"
            selected: SystemState.wifiEnabled
            enabled: !!root.wifiDevice && !SystemState.airplaneEnabled && !SystemState.networkingBusy
            onClicked: SystemState.setWifi(!SystemState.wifiEnabled)
        }

        ActionButton {
            text: root.scanDevice ? "Stop scanning" : "Scan"
            enabled: SystemState.wifiEnabled && !!root.wifiDevice && !SystemState.hotspotEnabled
            onClicked: root.scan()
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Hotspot"
        detail: root.hotspotPassword || "Share a connection using the UwU Hotspot profile."

        ActionButton {
            text: SystemState.hotspotEnabled ? "Stop" : "Start"
            selected: SystemState.hotspotEnabled
            enabled: !!SystemState.hotspotDevice && !SystemState.networkingBusy && !SystemState.airplaneEnabled
            onClicked: SystemState.toggleHotspot()
        }

        ActionButton {
            text: root.hotspotPassword ? "Hide password" : "Show password"
            visible: SystemState.hotspotEnabled
            enabled: !hotspotCredentials.running
            onClicked: {
                if (root.hotspotPassword)
                    root.hotspotPassword = ""
                else if (SystemState.activeHotspot)
                    hotspotCredentials.exec([SystemState.helper, "hotspot-password", SystemState.activeHotspot.name])
            }
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Airplane mode"
        detail: "Block Wi-Fi, Bluetooth and mobile broadband radios."

        ActionButton {
            text: SystemState.airplaneEnabled ? "On" : "Off"
            selected: SystemState.airplaneEnabled
            enabled: SystemState.airplaneAvailable && !SystemState.networkingBusy
            onClicked: SystemState.toggleAirplane()
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Connection profiles"
        detail: SystemState.status.networkEditor === "yes" ? "Configure Ethernet, Wi-Fi profiles and VPN."
            : "Install nm-connection-editor to manage profiles and VPN."

        ActionButton {
            text: "Open editor"
            enabled: SystemState.status.networkEditor === "yes"
            onClicked: Quickshell.execDetached(["nm-connection-editor"])
        }
    }

    PanelLabel {
        Layout.fillWidth: true
        visible: root.feedback.length > 0
        text: root.feedback
        color: Theme.surfaceVariantText
        wrapMode: Text.Wrap
    }

    RowLayout {
        visible: !!root.pendingNetwork && !root.pendingNetwork.connected
            && root.feedback.startsWith("Enter the Wi-Fi password")
        Layout.fillWidth: true

        EntryField {
            id: password
            Layout.fillWidth: true
            placeholderText: "Wi-Fi password"
            echoMode: TextInput.Password
            onAccepted: connectButton.clicked()
        }

        ActionButton {
            id: connectButton
            text: "Connect"
            enabled: password.text.length > 0 && !!root.pendingNetwork
            onClicked: {
                if (!enabled)
                    return
                root.pendingNetwork.connectWithPsk(password.text)
                password.clear()
            }
        }
    }

    Repeater {
        model: SystemState.wifiEnabled && root.wifiDevice && !SystemState.hotspotEnabled
            ? root.wifiDevice.networks.values : []

        delegate: SettingRow {
            id: networkRow
            required property var modelData
            Layout.fillWidth: true
            label: modelData.name || "Unnamed network"
            detail: (modelData.connected ? "Connected · " : "") + Math.round(modelData.signalStrength * 100) + "% signal"

            ActionButton {
                text: networkRow.modelData.connected ? "Disconnect"
                    : networkRow.modelData.stateChanging ? "Connecting…" : "Connect"
                selected: networkRow.modelData.connected
                enabled: !networkRow.modelData.stateChanging
                onClicked: root.connectTo(networkRow.modelData)
            }
        }
    }
}
