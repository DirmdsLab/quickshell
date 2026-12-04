import QtQuick
import QtQuick.Controls.Basic
import "../core"

Button {
    id: root

    property bool selected: false
    property bool primaryAction: false
    property bool destructive: false
    property bool flat: false

    font.pixelSize: 13
    font.weight: Font.DemiBold
    hoverEnabled: true
    leftPadding: 15
    rightPadding: 15
    topPadding: 7
    bottomPadding: 7
    implicitHeight: 40

    contentItem: Text {
        text: root.text
        textFormat: Text.PlainText
        font: root.font
        elide: Text.ElideRight
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        opacity: root.enabled ? 1 : 0.55
        color: root.destructive ? Theme.errorContainerText
            : root.primaryAction ? Theme.primaryText
            : root.selected ? Theme.primaryContainerText : Theme.surfaceText
    }

    background: Rectangle {
        radius: 20
        color: root.destructive ? Theme.errorContainer
            : root.primaryAction ? Theme.primary : root.selected ? Theme.primaryContainer
            : root.flat ? "transparent" : Theme.surfaceHigh
        border.width: root.visualFocus ? 2 : 0
        border.color: Theme.primary
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: root.primaryAction ? Theme.primaryText : Theme.surfaceText
            opacity: !root.enabled ? 0 : root.down ? 0.16 : root.hovered ? 0.08 : 0
        }
    }
}
