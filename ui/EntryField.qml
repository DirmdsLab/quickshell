import QtQuick
import QtQuick.Controls.Basic
import "../core"

TextField {
    id: root

    implicitHeight: 40
    padding: 12
    color: Theme.surfaceText
    placeholderTextColor: Theme.surfaceVariantText
    selectionColor: Theme.primary
    selectedTextColor: Theme.primaryText
    font.pixelSize: 13

    background: Rectangle {
        radius: 18
        color: Theme.surfaceContainer
        border.width: root.activeFocus ? 2 : 1
        border.color: root.activeFocus ? Theme.primary : Theme.outlineVariant
    }
}
