pragma ComponentBehavior: Bound

import QtQuick

Item {
    id: root

    required property url source
    required property bool playbackRequested
    property bool fitInside: false
    readonly property size decodeSize: Qt.size(280, 280)
    readonly property bool gif: source.toString().split(/[?#]/)[0].toLowerCase().endsWith(".gif")
    readonly property int status: gif ? animation.status : still.status
    readonly property bool fillsCanvas: status === Image.Ready && width > 0 && height > 0
        && (gif ? animation.paintedWidth : still.paintedWidth) >= width - 0.5
        && (gif ? animation.paintedHeight : still.paintedHeight) >= height - 0.5

    clip: true

    Image {
        id: still
        anchors.fill: parent
        source: root.gif ? "" : root.source
        fillMode: root.fitInside ? Image.PreserveAspectFit : Image.PreserveAspectCrop
        sourceSize: root.decodeSize
    }

    AnimatedImage {
        id: animation
        anchors.fill: parent
        source: root.gif ? root.source : ""
        // Crop the original frame at paint time to preserve its aspect ratio.
        fillMode: root.fitInside ? Image.PreserveAspectFit : Image.PreserveAspectCrop
        horizontalAlignment: Image.AlignHCenter
        verticalAlignment: Image.AlignVCenter
        cache: true
        paused: !root.playbackRequested

        Component.onCompleted: {
            if (typeof animation.loops === "number")
                animation.loops = AnimatedImage.Infinite
        }

        onStatusChanged: if (status === Image.Ready) Qt.callLater(animation.resumeIfNeeded)

        // Older Qt versions honor the loop count embedded in the file.
        onPlayingChanged: {
            if (root.playbackRequested && !playing && status === Image.Ready && frameCount > 1)
                Qt.callLater(animation.resumeIfNeeded)
        }

        function resumeIfNeeded() {
            if (root.playbackRequested && status === Image.Ready && !playing)
                playing = true
        }

        Connections {
            target: root
            function onPlaybackRequestedChanged() {
                if (root.playbackRequested)
                    Qt.callLater(animation.resumeIfNeeded)
            }
        }
    }
}
