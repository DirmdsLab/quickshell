import QtQuick
import QtQuick.Controls.Basic
import "../core"

TextField {
    id: root

    implicitHeight: 48
    leftPadding: 46
    rightPadding: 14
    font.pixelSize: 14
    color: Theme.surfaceText
    placeholderTextColor: Theme.surfaceVariantText
    selectionColor: Theme.primaryContainer
    selectedTextColor: Theme.primaryContainerText
    selectByMouse: true

    background: Rectangle {
        radius: height / 2
        color: Theme.surfaceHigh

        MaterialIcon {
            x: 15
            anchors.verticalCenter: parent.verticalCenter
            glyph: "search"
            tint: root.activeFocus ? Theme.primary : Theme.surfaceVariantText
        }
    }
}
