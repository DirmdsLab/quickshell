pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "../../core"

ColumnLayout {
    id: root

    required property string label
    required property string glyph
    required property real level
    required property bool available
    property bool wheelEnabled: false
    readonly property bool pressed: slider.pressed
    signal adjusted(real level)

    spacing: 1

    Slider {
        id: slider
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumHeight: 24
        orientation: Qt.Vertical
        from: 0
        to: 100
        stepSize: 1
        padding: 2
        enabled: root.available
        wheelEnabled: root.wheelEnabled
        Accessible.name: root.label
        onMoved: root.adjusted(value)

        Binding {
            target: slider
            property: "value"
            value: Math.max(0, Math.min(100, root.level))
            when: !slider.pressed
        }

        background: Rectangle {
            x: slider.leftPadding + (slider.availableWidth - width) / 2
            y: slider.topPadding
            width: 28
            height: slider.availableHeight
            radius: width / 2
            color: Theme.surfaceHighest
            clip: true

            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: parent.height * slider.position
                radius: width / 2
                color: Theme.primaryContainer
                visible: slider.enabled
            }
        }

        handle: Rectangle {
            x: slider.leftPadding + (slider.availableWidth - width) / 2
            y: slider.topPadding + slider.visualPosition * (slider.availableHeight - height)
            implicitWidth: 28
            implicitHeight: 28
            radius: width / 2
            color: slider.enabled ? Theme.primary : Theme.surfaceHigh
            border.width: slider.visualFocus ? 2 : 0
            border.color: Theme.primaryText

            Text {
                anchors.centerIn: parent
                text: root.glyph
                color: slider.enabled ? Theme.primaryText : Theme.outline
                font.pixelSize: 15
            }
        }
    }

    Text {
        Layout.fillWidth: true
        text: root.available ? Math.round(slider.value) + "%" : "—"
        horizontalAlignment: Text.AlignHCenter
        color: Theme.surfaceVariantText
        font.pixelSize: 11
    }
}
