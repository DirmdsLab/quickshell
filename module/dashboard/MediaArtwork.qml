pragma ComponentBehavior: Bound

import QtQuick

Item {
    id: root

    required property url source
    readonly property size decodeSize: Qt.size(280, 280)
    readonly property bool gif: source.toString().split(/[?#]/)[0].toLowerCase().endsWith(".gif")
    readonly property int status: gif ? animation.status : still.status

    Image {
        id: still
        anchors.fill: parent
        source: root.gif ? "" : root.source
        fillMode: Image.PreserveAspectCrop
        sourceSize: root.decodeSize
    }

    AnimatedImage {
        id: animation
        anchors.fill: parent
        source: root.gif ? root.source : ""
        fillMode: Image.PreserveAspectCrop
        sourceSize: root.decodeSize
        cache: true

        Component.onCompleted: {
            if (typeof animation.loops === "number")
                animation.loops = AnimatedImage.Infinite
        }

        onStatusChanged: if (status === Image.Ready) playing = true

        // Older Qt versions honor the loop count embedded in the file.
        onPlayingChanged: {
            if (!playing && status === Image.Ready && frameCount > 1)
                Qt.callLater(animation.restart)
        }

        function restart() {
            if (!playing && status === Image.Ready && frameCount > 1)
                playing = true
        }
    }
}
