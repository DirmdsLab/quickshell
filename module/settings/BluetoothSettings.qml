pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../core"
import "../../ui"

ColumnLayout {
    id: root

    property var scanningAdapter: null
    readonly property var adapter: SystemState.adapter

    spacing: 8

    function stopScan() {
        if (scanningAdapter)
            scanningAdapter.discovering = false
        scanningAdapter = null
    }

    Component.onDestruction: stopScan()
    onAdapterChanged: stopScan()

    SettingRow {
        Layout.fillWidth: true
        label: "Bluetooth"
        detail: root.adapter ? root.adapter.name : "No BlueZ adapter detected"

        ActionButton {
            text: SystemState.bluetoothEnabled ? "On" : "Off"
            selected: SystemState.bluetoothEnabled
            enabled: !!root.adapter && !SystemState.airplaneEnabled
            onClicked: SystemState.setBluetooth(!SystemState.bluetoothEnabled)
        }

        ActionButton {
            text: root.scanningAdapter ? "Stop scanning" : "Scan"
            enabled: SystemState.bluetoothEnabled
            onClicked: {
                if (root.scanningAdapter) {
                    root.stopScan()
                } else {
                    root.scanningAdapter = root.adapter
                    root.adapter.discovering = true
                }
            }
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Pairing manager"
        detail: SystemState.status.bluetoothManager === "yes" ? "Manage PIN prompts and adapter settings."
            : "Blueman can handle pairing that requires an interactive PIN."

        ActionButton {
            text: "Open Blueman"
            enabled: SystemState.status.bluetoothManager === "yes"
            onClicked: Quickshell.execDetached(["blueman-manager"])
        }
    }

    Repeater {
        model: SystemState.bluetoothEnabled && root.adapter ? root.adapter.devices.values : []

        delegate: SettingRow {
            id: deviceRow
            required property var modelData
            Layout.fillWidth: true
            label: modelData.name || modelData.address
            detail: modelData.connected ? "Connected" : modelData.pairing ? "Pairing…"
                : modelData.paired ? "Paired" : modelData.address

            ActionButton {
                text: deviceRow.modelData.connected ? "Disconnect"
                    : deviceRow.modelData.pairing ? "Cancel"
                    : deviceRow.modelData.paired ? "Connect" : "Pair"
                selected: deviceRow.modelData.connected
                onClicked: {
                    const device = deviceRow.modelData
                    if (device.connected)
                        device.disconnect()
                    else if (device.pairing)
                        device.cancelPair()
                    else if (device.paired)
                        device.connect()
                    else
                        device.pair()
                }
            }
        }
    }
}
