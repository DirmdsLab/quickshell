import QtQuick
import "../core"

Text {
    property bool muted: false

    textFormat: Text.PlainText
    color: muted ? Theme.surfaceVariantText : Theme.surfaceText
    font.pixelSize: muted ? 12 : 14
}
