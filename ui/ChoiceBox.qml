import QtQuick
import QtQuick.Controls.Basic
import "../core"

ComboBox {
    id: root

    implicitHeight: 40
    font.pixelSize: 13
    palette.window: Theme.surfaceContainer
    palette.base: Theme.surfaceContainer
    palette.button: Theme.surfaceHigh
    palette.buttonText: Theme.surfaceText
    palette.text: Theme.surfaceText
    palette.windowText: Theme.surfaceText
    palette.highlight: Theme.primaryContainer
    palette.highlightedText: Theme.primaryContainerText

    background: Rectangle {
        radius: 18
        color: Theme.surfaceHigh
        border.width: root.visualFocus ? 2 : 0
        border.color: Theme.primary
    }
}
