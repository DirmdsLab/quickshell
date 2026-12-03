pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "../../core"
import "../../ui"

PanelCard {
    id: root

    signal settingsRequested()
    property bool showOutputs: false

    width: parent ? Math.min(474, parent.width - 16) : 474
    height: Math.min(parent ? parent.height - 12 : 520, 520, 40 + header.implicitHeight + controls.implicitHeight)
    attachToBottom: true
    anchors.bottom: parent.bottom
    anchors.right: parent.right
    anchors.bottomMargin: -(height + edgeCurve) * (1 - progress)

    onOpenChanged: {
        if (open)
            SystemState.refresh()
        else
            showOutputs = false
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 8

        RowLayout {
            id: header
            spacing: 8
            Layout.fillWidth: true

            PanelLabel {
                Layout.fillWidth: true
                text: "Quick settings"
                font.pixelSize: 24
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            ActionButton {
                text: "Settings"
                onClicked: root.settingsRequested()
            }

            ActionButton {
                text: "×"
                Accessible.name: "Close quick settings"
                onClicked: root.hide()
            }
        }

        ScrollView {
            id: scroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentWidth: availableWidth
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

            ColumnLayout {
                id: controls
                width: scroll.availableWidth
                spacing: 7

                GridLayout {
                    Layout.fillWidth: true
                    columns: 2
                    columnSpacing: 7
                    rowSpacing: 7

                    QuickTile {
                        text: "Internet"
                        symbol: "◉"
                        selected: SystemState.internetEnabled
                        enabled: SystemState.internetAvailable && !SystemState.networkingBusy
                        onClicked: SystemState.toggleInternet()
                    }
                    QuickTile {
                        text: "Bluetooth"
                        symbol: "ᛒ"
                        selected: SystemState.bluetoothEnabled
                        enabled: !!SystemState.adapter && !SystemState.airplaneEnabled && !SystemState.networkingBusy
                        onClicked: SystemState.setBluetooth(!SystemState.bluetoothEnabled)
                    }
                    QuickTile {
                        text: "Hotspot"
                        symbol: "⌁"
                        selected: SystemState.hotspotEnabled
                        enabled: !SystemState.networkingBusy && !!SystemState.hotspotDevice && !SystemState.airplaneEnabled
                        onClicked: SystemState.toggleHotspot()
                    }
                    QuickTile {
                        text: "Airplane mode"
                        symbol: "✈︎"
                        selected: SystemState.airplaneEnabled
                        enabled: SystemState.airplaneAvailable && !SystemState.networkingBusy
                        onClicked: SystemState.toggleAirplane()
                    }
                }

                LevelSlider {
                    Layout.fillWidth: true
                    label: "Brightness"
                    available: SystemState.brightnessAvailable
                    level: SystemState.brightness
                    onAdjusted: value => SystemState.setBrightness(value)
                }

                LevelSlider {
                    Layout.fillWidth: true
                    label: "Volume"
                    available: !!SystemState.sink && !!SystemState.sink.audio
                    level: SystemState.volume
                    onAdjusted: value => SystemState.setLevel(SystemState.sink, value)
                }

                SettingRow {
                    Layout.fillWidth: true
                    label: "Audio output"
                    detail: SystemState.outputName(SystemState.sink)

                    ActionButton {
                        text: SystemState.muted ? "Unmute" : "Mute"
                        enabled: !!SystemState.sink && !!SystemState.sink.audio
                        onClicked: SystemState.toggleMute(SystemState.sink)
                    }

                    ActionButton {
                        text: root.showOutputs ? "Done" : "Change"
                        enabled: SystemState.outputDevices.length > 0
                        onClicked: root.showOutputs = !root.showOutputs
                    }
                }

                Repeater {
                    model: root.showOutputs ? SystemState.outputDevices : []
                    delegate: ActionButton {
                        required property var modelData
                        Layout.fillWidth: true
                        text: SystemState.outputName(modelData)
                        selected: modelData === SystemState.sink
                        onClicked: {
                            SystemState.selectOutput(modelData)
                            root.showOutputs = false
                        }
                    }
                }

                PanelLabel {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: SystemState.networkingBusy ? SystemState.action + "…" : SystemState.error
                    color: SystemState.networkingBusy ? Theme.surfaceVariantText : Theme.error
                    wrapMode: Text.Wrap
                    font.pixelSize: 12
                }
            }
        }
    }

    component QuickTile: ActionButton {
        id: tile
        required property string symbol

        Layout.fillWidth: true
        Layout.preferredWidth: 1
        implicitHeight: 58

        contentItem: RowLayout {
            spacing: 8

            Rectangle {
                Layout.preferredWidth: 29
                Layout.preferredHeight: 29
                radius: 15
                color: tile.selected ? Theme.primary : Theme.surfaceHighest

                PanelLabel {
                    anchors.centerIn: parent
                    text: tile.symbol
                    color: tile.selected ? Theme.primaryText : Theme.surfaceVariantText
                    font.pixelSize: 15
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                opacity: tile.enabled ? 1 : 0.58
                spacing: 2

                PanelLabel {
                    Layout.fillWidth: true
                    text: tile.text
                    color: tile.selected ? Theme.primaryContainerText : Theme.surfaceText
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                PanelLabel {
                    text: SystemState.action === tile.text ? "Working…"
                        : !tile.enabled && !SystemState.networkingBusy && !tile.selected ? "Unavailable"
                        : tile.selected ? "On" : "Off"
                    color: tile.selected ? Theme.primaryContainerText : Theme.surfaceVariantText
                    font.pixelSize: 11
                }
            }
        }
    }
}
