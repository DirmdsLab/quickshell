pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "../../core"
import "../../ui"

PanelCard {
    id: root

    signal settingsRequested()
    signal keyboardRequested()
    property bool keyboardOpen: false
    property int tilePage: 0
    signal themeRequested(point origin)
    property real outputExpansion: showOutputs ? 1 : 0
    Behavior on outputExpansion {
        NumberAnimation { duration: 250; easing.type: Easing.InOutCubic }
    }
    property bool showOutputs: false
    readonly property bool hasOutput: !!SystemState.sink?.audio

    outlineFrame: false
    width: parent ? Math.max(1, Math.min(436, parent.width - 16)) : 436
    implicitHeight: Math.max(1, Math.min(parent ? parent.height - 12 : 540, 540,
        44 + header.implicitHeight + controls.implicitHeight))
    height: implicitHeight
    attachToBottom: true
    anchors.bottom: parent.bottom
    anchors.right: parent.right

    onOpenChanged: if (open) SystemState.refresh()
    onVisibleChanged: if (!visible) {
        showOutputs = false
        tilePage = 0
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 12

        RowLayout {
            id: header
            Layout.fillWidth: true
            spacing: 4

            PanelLabel {
                Layout.fillWidth: true
                text: "Quick settings"
                font.pixelSize: 25
                font.weight: Font.Medium
                elide: Text.ElideRight
            }

            MaterialIconButton {
                id: themeButton
                glyph: "sun"
                alternateGlyph: "moon"
                alternateProgress: Theme.darkProgress
                thirdGlyph: "glass"
                thirdProgress: Theme.glassProgress
                label: Theme.modeLabel(Theme.mode) + " theme - Switch to " + Theme.modeLabel(Theme.nextMode)
                tonal: true
                onClicked: root.themeRequested(themeButton.mapToItem(null, themeButton.width / 2, themeButton.height / 2))
            }

            MaterialIconButton {
                glyph: "settings"
                label: "Open Settings"
                tonal: true
                onClicked: root.settingsRequested()
            }

            MaterialIconButton {
                glyph: "close"
                label: "Close Quick Settings"
                onClicked: root.hide()
            }
        }

        ScrollView {
            id: scroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentWidth: availableWidth
            contentHeight: controls.implicitHeight
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

            ColumnLayout {
                id: controls
                width: scroll.availableWidth
                spacing: 12

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    // Five quick actions on two vertically paginated pages.
                    // The tile area consumes wheel events; volume/output scrolling
                    // outside this area continues to use the original ScrollView.
                    Item {
                        id: tileViewport
                        Layout.fillWidth: true
                        Layout.preferredHeight: 146
                        clip: true

                        Column {
                            id: tilePages
                            width: tileViewport.width
                            y: -root.tilePage * (tileViewport.height + 8)
                            spacing: 8
                            Behavior on y { NumberAnimation { duration: 240; easing.type: Easing.InOutCubic } }

                            GridLayout {
                                width: tileViewport.width
                                height: tileViewport.height
                                columns: 2
                                columnSpacing: 8
                                rowSpacing: 8
                                enabled: root.tilePage === 0

                                QuickTile {
                                    text: "Internet"
                                    glyph: "wifi"
                                    selected: SystemState.internetEnabled
                                    enabled: SystemState.internetAvailable && !SystemState.networkingBusy
                                    onClicked: SystemState.toggleInternet()
                                }
                                QuickTile {
                                    text: "Virtual keyboard"
                                    glyph: "keyboard"
                                    selected: root.keyboardOpen
                                    onClicked: root.keyboardRequested()
                                }
                                QuickTile {
                                    text: "Bluetooth"
                                    glyph: "bluetooth"
                                    selected: SystemState.bluetoothEnabled
                                    enabled: !!SystemState.adapter && !SystemState.airplaneEnabled && !SystemState.networkingBusy
                                    onClicked: SystemState.setBluetooth(!SystemState.bluetoothEnabled)
                                }
                                QuickTile {
                                    text: "Hotspot"
                                    glyph: "hotspot"
                                    selected: SystemState.hotspotEnabled
                                    enabled: !SystemState.networkingBusy && !!SystemState.hotspotDevice && !SystemState.airplaneEnabled
                                    onClicked: SystemState.toggleHotspot()
                                }
                            }

                            GridLayout {
                                width: tileViewport.width
                                height: tileViewport.height
                                columns: 2
                                columnSpacing: 8
                                rowSpacing: 8
                                enabled: root.tilePage === 1

                                QuickTile {
                                    text: "Airplane mode"
                                    glyph: "plane"
                                    selected: SystemState.airplaneEnabled
                                    enabled: SystemState.airplaneAvailable && !SystemState.networkingBusy
                                    onClicked: SystemState.toggleAirplane()
                                }
                                Item { Layout.fillWidth: true; Layout.preferredWidth: 1; Layout.preferredHeight: 69 }
                                Item { Layout.columnSpan: 2; Layout.fillWidth: true; Layout.preferredHeight: 69 }
                            }
                        }

                        WheelHandler {
                            target: null
                            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                            orientation: Qt.Vertical
                            onWheel: event => {
                                const delta = event.angleDelta.y || event.pixelDelta.y
                                if (delta !== 0)
                                    root.tilePage = delta < 0 ? 1 : 0
                                event.accepted = true
                            }
                        }
                    }

                    RowLayout {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredHeight: 18
                        spacing: 5
                        Repeater {
                            model: 2
                            delegate: Item {
                                id: pageDot
                                required property int index
                                Layout.preferredWidth: 28
                                Layout.preferredHeight: 18
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: root.tilePage === pageDot.index ? 18 : 7
                                    height: 7
                                    radius: 4
                                    color: root.tilePage === pageDot.index ? Theme.primary : Theme.outline
                                    Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                                    Behavior on color { ColorAnimation { duration: 160 } }
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.tilePage = pageDot.index
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: levels.implicitHeight + 16
                    radius: 24
                    color: Theme.surfaceLow

                    ColumnLayout {
                        id: levels
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 8
                        spacing: 2

                        RowLayout {
                            Layout.fillWidth: true

                            Item {
                                Layout.preferredWidth: 40
                                Layout.preferredHeight: 40

                                MaterialIcon { anchors.centerIn: parent; glyph: "sun" }
                            }

                            LevelSlider {
                                Layout.fillWidth: true
                                label: "Brightness"
                                showLabel: false
                                available: SystemState.brightnessAvailable
                                level: SystemState.brightness
                                onAdjusted: value => SystemState.setBrightness(value)
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true

                            MaterialIconButton {
                                glyph: SystemState.muted ? "muted" : "volume"
                                label: SystemState.muted ? "Unmute output" : "Mute output"
                                enabled: root.hasOutput
                                onClicked: SystemState.toggleMute(SystemState.sink)
                            }

                            LevelSlider {
                                Layout.fillWidth: true
                                label: "Volume"
                                showLabel: false
                                available: root.hasOutput
                                level: SystemState.volume
                                onAdjusted: value => SystemState.setLevel(SystemState.sink, value)
                            }
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    SettingRow {
                        Layout.fillWidth: true
                        label: "Audio output"
                        detail: SystemState.outputName(SystemState.sink)

                        MaterialIconButton {
                            glyph: "chevron"
                            label: root.showOutputs ? "Hide audio outputs" : "Choose audio output"
                            selected: root.showOutputs
                            enabled: SystemState.outputDevices.length > 0
                            rotation: 180 * root.outputExpansion
                            onClicked: root.showOutputs = !root.showOutputs
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.minimumHeight: 0
                        Layout.preferredHeight: (outputRows.implicitHeight + 8) * root.outputExpansion
                        Layout.maximumHeight: Layout.preferredHeight
                        visible: root.showOutputs || root.outputExpansion > 0
                        enabled: root.showOutputs
                        clip: true

                        ColumnLayout {
                            id: outputRows
                            width: parent.width
                            y: 8 - 8 * (1 - root.outputExpansion)
                            opacity: root.outputExpansion
                            spacing: 6

                            Repeater {
                                model: root.showOutputs || root.outputExpansion > 0 ? SystemState.outputDevices : []
                                delegate: ActionButton {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    flat: true
                                    text: SystemState.outputName(modelData)
                                    selected: modelData === SystemState.sink
                                    onClicked: {
                                        SystemState.selectOutput(modelData)
                                        root.showOutputs = false
                                    }
                                }
                            }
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

    component QuickTile: Button {
        id: tile

        required property string glyph
        property bool selected: false
        readonly property color foreground: selected ? Theme.primaryText : Theme.surfaceText

        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredWidth: 1
        implicitHeight: 69
        padding: 12
        hoverEnabled: true

        contentItem: RowLayout {
            spacing: 10
            opacity: tile.enabled ? 1 : 0.45

            MaterialIcon {
                glyph: tile.glyph
                tint: tile.foreground
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 2

                PanelLabel {
                    Layout.fillWidth: true
                    text: tile.text
                    color: tile.foreground
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                PanelLabel {
                    Layout.fillWidth: true
                    text: SystemState.action === tile.text ? "Working…" : tile.selected ? "On"
                        : tile.enabled ? "Off" : "Unavailable"
                    color: tile.selected ? Theme.primaryText : Theme.surfaceVariantText
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }
            }
        }

        background: Rectangle {
            radius: tile.selected ? 28 : 20
            color: tile.selected ? Theme.primary : Theme.surfaceHigh
            Behavior on radius { NumberAnimation { duration: 210; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
            border.color: tile.selected ? Theme.primaryText : Theme.primary
            border.width: tile.visualFocus ? 2 : 0

            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: tile.foreground
                opacity: !tile.enabled ? 0 : tile.down ? 0.16 : tile.hovered ? 0.09 : 0
                Behavior on opacity { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
            }
        }
    }
}
