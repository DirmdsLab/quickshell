pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import "../core"

Image {
    id: root

    required property string glyph
    property color tint: Theme.surfaceVariantText
    property int size: 20

    width: size
    height: size
    source: Qt.resolvedUrl("../Icon/material/" + glyph + ".svg")
    sourceSize: Qt.size(size * 2, size * 2)
    fillMode: Image.PreserveAspectFit
    layer.enabled: true
    layer.effect: MultiEffect {
        colorization: 1
        colorizationColor: root.tint
    }
}
