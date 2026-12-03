import QtQuick
import "../core"

Image {
    id: root

    property url artwork
    readonly property string shellIcons: Qt.resolvedUrl("../Icon/").toString()

    source: {
        const url = artwork.toString()
        if (!url.startsWith(shellIcons) || url.slice(shellIcons.length).includes("/"))
            return artwork
        return shellIcons + (Theme.dark ? "dark/" : "light/") + url.slice(shellIcons.length)
    }
}
