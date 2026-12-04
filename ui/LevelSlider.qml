import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "../core"

RowLayout {
    id: root
    required property string label
    property bool showLabel: true
    property real level: 0
    property bool available: true
    signal adjusted(real level)

    spacing: 12

    Text {
        visible: root.showLabel
        Layout.preferredWidth: 84
        text: root.label
        color: Theme.surfaceText
        font.pixelSize: 13
        font.weight: Font.Medium
    }

    Slider {
        id: slider
        Layout.fillWidth: true
        enabled: root.available
        Accessible.name: root.label
        from: 0
        to: 100
        stepSize: 1
        live: true
        onMoved: root.adjusted(value)

        Binding {
            target: slider
            property: "value"
            value: Math.max(0, Math.min(100, root.level))
            when: !slider.pressed
            restoreMode: Binding.RestoreNone
        }

        background: Rectangle {
            x: slider.leftPadding
            y: slider.topPadding + (slider.availableHeight - height) / 2
            width: slider.availableWidth
            height: 10
            radius: height / 2
            color: Theme.surfaceHighest

            Rectangle {
                width: slider.visualPosition * parent.width
                height: parent.height
                radius: parent.radius
                color: Theme.primary
                visible: slider.enabled
            }
        }

        handle: Rectangle {
            x: slider.leftPadding + slider.visualPosition * (slider.availableWidth - width)
            y: slider.topPadding + (slider.availableHeight - height) / 2
            implicitWidth: 16
            implicitHeight: 24
            radius: width / 2
            color: slider.enabled ? Theme.primary : Theme.outline
            border.width: slider.visualFocus ? 2 : 0
            border.color: Theme.primaryText
        }
    }

    Text {
        Layout.preferredWidth: 50
        horizontalAlignment: Text.AlignRight
        text: root.available ? Math.round(slider.pressed ? slider.value : root.level) + "%" : "—"
        color: Theme.surfaceVariantText
        font.pixelSize: 13
    }
}
