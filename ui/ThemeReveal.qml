pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects

// Capture only this window's shell content, never the screen or wallpaper.
// Old and live content use complementary masks in the same coordinate space.
Item {
    id: root

    default property alias content: scene.data
    readonly property bool prepared: phase === "ready"
    readonly property bool playing: phase === "playing"
    property string phase: "idle"
    property point origin: Qt.point(0, 0)
    property real limit: 1
    property real radius: 0
    property int generation: 0
    property var frame: null
    property var completion: null

    function prepare(point, extent, done) {
        cancel()
        if (!visible || width < 1 || height < 1 || GraphicsInfo.api === GraphicsInfo.Software)
            return false
        const token = ++generation
        origin = point
        limit = Math.max(1, extent)
        radius = 0
        completion = done
        phase = "capturing"
        captureDeadline.restart()
        const started = scene.grabToImage(result => {
            if (root.generation !== token || root.phase !== "capturing")
                return
            if (!result || !result.url) {
                root.cancel()
                return
            }
            // Retain QQuickItemGrabResult for as long as its image URL is used.
            root.frame = result
            root.checkFrame()
        })
        if (!started) {
            // The caller counts a failed start separately.
            completion = null
            cancel()
            return false
        }
        return true
    }

    function checkFrame() {
        if (phase !== "capturing" || !frame)
            return
        if (previous.status === Image.Error) {
            cancel()
        } else if (previous.status === Image.Ready) {
            captureDeadline.stop()
            phase = "ready"
            const done = completion
            completion = null
            if (done)
                done(true)
        }
    }

    function start() {
        if (!prepared)
            return false
        phase = "playing"
        radius = 0
        expand.start()
        return true
    }

    function cancel() {
        ++generation
        captureDeadline.stop()
        expand.stop()
        const done = completion
        completion = null
        phase = "idle"
        frame = null
        radius = 0
        if (done)
            done(false)
    }

    onWidthChanged: if (phase !== "idle") cancel()
    onHeightChanged: if (phase !== "idle") cancel()
    onVisibleChanged: if (!visible && phase !== "idle") cancel()

    property Timer deadline: Timer {
        id: captureDeadline
        interval: 400
        onTriggered: root.cancel()
    }

    property NumberAnimation revealAnimation: NumberAnimation {
        id: expand
        target: root
        property: "radius"
        from: 0
        to: root.limit
        duration: 500
        easing.type: Easing.InOutCubic
        onFinished: root.cancel()
    }

    property Item aperture: Item {
        id: circleMask
        parent: root
        anchors.fill: parent
        visible: false
        layer.enabled: root.playing

        Rectangle {
            x: root.origin.x - root.radius
            y: root.origin.y - root.radius
            width: root.radius * 2
            height: width
            radius: root.radius
            color: "white"
            antialiasing: true
        }
    }

    property Item liveContent: Item {
        id: scene
        parent: root
        anchors.fill: parent
        // Input continues to go to the original items. Only their rendering is masked.
        layer.enabled: root.playing
        layer.smooth: true
        layer.effect: MultiEffect {
            maskEnabled: true
            autoPaddingEnabled: false
            maskSource: circleMask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 0.15
        }
    }

    property Image previousFrame: Image {
        id: previous
        parent: root
        anchors.fill: parent
        z: 10000
        source: root.frame ? root.frame.url : ""
        visible: root.playing
        asynchronous: false
        smooth: true
        fillMode: Image.Stretch
        onStatusChanged: root.checkFrame()
        layer.enabled: root.playing
        layer.smooth: true
        layer.effect: MultiEffect {
            maskEnabled: true
            autoPaddingEnabled: false
            maskSource: circleMask
            maskInverted: true
            maskThresholdMin: 0.5
            maskSpreadAtMin: 0.15
        }
    }
}
