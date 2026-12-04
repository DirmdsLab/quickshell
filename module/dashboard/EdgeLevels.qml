pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "../../core"
import "../../ui"

FocusScope {
    id: root

    property bool open: false
    readonly property bool hovered: pointer.hovered
    readonly property bool adjusting: volume.pressed || brightness.pressed

    width: 70
    height: parent ? Math.min(300, Math.max(100, parent.height - 72)) : 300
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    visible: open || transition.progress > 0

    function show() { open = true }
    function hide() { open = false }
    function focusPanel() { if (open) forceActiveFocus() }

    HoverHandler { id: pointer }

    Shortcut {
        sequence: "Escape"
        context: Qt.WindowShortcut
        enabled: root.open
        onActivated: root.hide()
    }

    // Rotate the shared top-edge transition so its opening sits on the right edge.
    Item {
        anchors.centerIn: parent
        width: root.height
        height: root.width
        rotation: 90

        EdgePanelTransition {
            id: transition
            open: root.open

            Item {
                anchors.centerIn: parent
                width: root.width
                height: root.height
                rotation: -90

                Rectangle {
                    anchors.fill: parent
                    radius: 24
                    topRightRadius: 0
                    bottomRightRadius: 0
                    color: Theme.surfaceContainer
                    border.width: 1
                    border.color: Theme.outlineVariant
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 9
                    spacing: 7

                    VerticalLevel {
                        id: volume
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        label: "Volume"
                        glyph: SystemState.muted ? "∅" : "♫"
                        level: SystemState.volume
                        available: !!SystemState.sink && !!SystemState.sink.audio
                        onAdjusted: value => SystemState.setLevel(SystemState.sink, value)
                    }

                    VerticalLevel {
                        id: brightness
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        label: "Brightness"
                        glyph: "☀"
                        level: SystemState.brightness
                        available: SystemState.brightnessAvailable
                        onAdjusted: value => SystemState.setBrightness(value)
                    }
                }
            }
        }
    }
}
