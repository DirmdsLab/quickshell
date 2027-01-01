import QtQuick
import QtQuick.Effects
import "../core"

Image {
    id: root

    property url artwork
    readonly property string shellIcons: Qt.resolvedUrl("../Icon/").toString()

    readonly property bool shellArtwork: {
        const url = artwork.toString()
        return url.startsWith(shellIcons) && !url.slice(shellIcons.length).includes("/")
    }

    // The paired SVGs have identical geometry and differ only in tint.
    // Keep the original Image API and leave external app artwork unmodified.
    source: shellArtwork ? shellIcons + "light/" + artwork.toString().slice(shellIcons.length) : artwork
    layer.enabled: shellArtwork
    layer.effect: MultiEffect {
        colorization: 1
        colorizationColor: Theme.modeColor("#181C20", "#E0E3EB")
    }
}
