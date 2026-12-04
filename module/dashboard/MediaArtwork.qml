pragma ComponentBehavior: Bound

import QtQuick

Item {
    id: root

    required property url source
    required property bool animate
    property int fillMode: Image.PreserveAspectFit
    property size decodeSize: Qt.size(400, 400)
    readonly property bool gif: source.toString().split(/[?#]/)[0].toLowerCase().endsWith(".gif")
    readonly property int status: gif ? animation.status : still.status

    Image {
        id: still
        anchors.fill: parent
        source: root.gif ? "" : root.source
        fillMode: root.fillMode
        sourceSize: root.decodeSize
    }

    AnimatedImage {
        id: animation
        anchors.fill: parent
        source: root.gif ? root.source : ""
        fillMode: root.fillMode
        sourceSize: root.decodeSize
        cache: !root.source.toString().startsWith("file:")
        playing: false
        paused: !root.animate

        function ensurePlaying() {
            if (root.animate && status === Image.Ready && frameCount > 1 && !playing)
                playing = true
        }

        onStatusChanged: if (status === Image.Ready) Qt.callLater(animation.ensurePlaying)
        onFrameCountChanged: if (frameCount > 1) Qt.callLater(animation.ensurePlaying)
        onPlayingChanged: if (!playing) Qt.callLater(animation.ensurePlaying)

        Connections {
            target: root
            function onAnimateChanged() { Qt.callLater(animation.ensurePlaying) }
        }
    }
}
