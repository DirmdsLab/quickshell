import QtQuick
import QtQuick.Controls.Basic
import "../core"

Button {
    id: root

    required property string glyph
    required property string label
    property bool selected: false
    property bool tonal: false

    Accessible.name: label
    implicitWidth: 40
    implicitHeight: 40
    padding: 0
    hoverEnabled: true

    contentItem: Item {
        MaterialIcon {
            anchors.centerIn: parent
            glyph: root.glyph
            tint: root.selected ? Theme.secondaryContainerText : Theme.surfaceText
            opacity: root.enabled ? 1 : 0.38
        }
    }

    background: Rectangle {
        radius: root.selected ? 15 : height / 2
        color: root.selected ? Theme.secondaryContainer : root.tonal ? Theme.surfaceHigh : "transparent"
        border.width: root.visualFocus ? 2 : 0
        border.color: Theme.primary

        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: Theme.surfaceText
            opacity: !root.enabled ? 0 : root.down ? 0.14 : root.hovered ? 0.08 : 0
        }
    }
}
