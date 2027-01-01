pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import "../core"

// The Settings window is opaque. Reveal its live contents by removing the
// old frame from the expanding circle. The mask is a static radial distance
// field; only the threshold uniform changes while the reveal is running.
// Never layer the new Settings scene or the captured Image.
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
    property bool snapshotReady: false

    // Keep readback and both temporary effect textures small. The live page
    // stays at its normal resolution. No continuously updated GPU snapshot.
    readonly property real captureScale: Math.min(1, 768 / Math.max(1, width), 512 / Math.max(1, height))
    readonly property size captureSize: Qt.size(Math.max(1, Math.round(width * captureScale)),
        Math.max(1, Math.round(height * captureScale)))
    readonly property bool showSnapshot: snapshotReady && phase !== "idle"
    readonly property real maskScale: Math.min(1, 320 / Math.max(1, width), 240 / Math.max(1, height))
    readonly property size maskSize: Qt.size(Math.max(1, Math.round(width * maskScale)),
        Math.max(1, Math.round(height * maskScale)))

    clip: true

    function prepare(point, extent, done) {
        cancel()
        if (!visible || width < 1 || height < 1)
            return false
        const token = ++generation
        origin = point
        limit = Math.max(1, extent)
        radius = 0
        completion = done
        phase = "capturing"

        // A failed readback is not a reason to skip all animation. Use a
        // lightweight color interpolation and circular ripple instead.
        if (GraphicsInfo.api === GraphicsInfo.Software) {
            finishPreparation(false)
            return true
        }
        captureDeadline.restart()
        const started = scene.grabToImage(result => {
            if (root.generation !== token || root.phase !== "capturing")
                return
            if (!result || !result.url) {
                root.finishPreparation(false)
                return
            }
            root.frame = result
            root.checkFrame()
        }, captureSize)
        if (!started)
            finishPreparation(false)
        return true
    }

    function checkFrame() {
        if (phase !== "capturing" || !frame)
            return
        if (previous.status === Image.Error)
            finishPreparation(false)
        else if (previous.status === Image.Ready && !snapshotReady) {
            // Let the static mask and Image texture enter the scene graph while
            // the original theme is still displayed. Do not spend the first
            // animation frames creating effect textures.
            snapshotReady = true
            captureDeadline.stop()
            warmup.restart()
        }
    }

    function finishPreparation(success) {
        if (phase !== "capturing")
            return
        captureDeadline.stop()
        warmup.stop()
        snapshotReady = success
        if (!success)
            frame = null
        phase = "ready"
        const done = completion
        completion = null
        if (done)
            done(true)
    }

    function start() {
        if (!prepared)
            return false
        phase = "playing"
        radius = 0
        // shell.qml sets revealActive before start(). For a Settings-only
        // fallback, re-enable Theme's ordinary animated palette before the
        // coordinator applies the new mode. Overlay transitions are untouched.
        if (!snapshotReady)
            Theme.revealActive = false
        expand.start()
        return true
    }

    function cancel() {
        ++generation
        captureDeadline.stop()
        warmup.stop()
        expand.stop()
        const done = completion
        completion = null
        phase = "idle"
        snapshotReady = false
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
        // Finish before the coordinator's deadline; even a slow capture
        // still has a visible, capture-free fallback.
        interval: 240
        onTriggered: root.finishPreparation(false)
    }

    property Timer effectWarmup: Timer {
        id: warmup
        interval: 34
        onTriggered: root.finishPreparation(true)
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

    property Item liveContent: Item {
        id: scene
        parent: root
        anchors.fill: parent
    }

    // Alpha encodes normalized distance from the clicked button. Geometry,
    // gradient, origin and texture size are constant during playback. Qt's
    // MultiEffect updates only its mask threshold (no changing mask layer).
    property Shape aperture: Shape {
        id: distanceMask
        parent: root
        anchors.fill: parent
        visible: false
        layer.enabled: root.showSnapshot
        layer.textureSize: root.maskSize
        layer.smooth: true

        ShapePath {
            strokeWidth: -1
            fillGradient: RadialGradient {
                centerX: root.origin.x
                centerY: root.origin.y
                focalX: centerX
                focalY: centerY
                centerRadius: root.limit
                focalRadius: 0
                // Avoid both exact alpha endpoints: the fully covered and
                // fully revealed frames remain stable on all RHI backends.
                GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.025) }
                GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0.95) }
            }
            startX: 0
            startY: 0
            PathLine { x: root.width; y: 0 }
            PathLine { x: root.width; y: root.height }
            PathLine { x: 0; y: root.height }
            PathLine { x: 0; y: 0 }
        }
    }

    // Image is a native texture provider. MultiEffect can sample it directly,
    // avoiding the extra offscreen Image.layer.effect render target.
    property Image previousFrame: Image {
        id: previous
        parent: root
        anchors.fill: parent
        source: root.frame ? root.frame.url : ""
        visible: false
        asynchronous: false
        smooth: true
        fillMode: Image.Stretch
        onStatusChanged: root.checkFrame()
    }

    property MultiEffect snapshotEffect: MultiEffect {
        parent: root
        anchors.fill: parent
        z: 10000
        source: previous
        visible: root.showSnapshot
        autoPaddingEnabled: false
        maskEnabled: true
        maskSource: distanceMask
        maskInverted: false
        maskThresholdMin: Math.max(0, Math.min(1, root.radius / root.limit))
        maskThresholdMax: 1
        maskSpreadAtMin: 0.012
    }

    // This is deliberately not a screenshot or a shader. If a frame cannot
    // be captured, Settings still animates from the pressed theme button.
    property Rectangle fallbackRipple: Rectangle {
        parent: root
        z: 10001
        visible: root.playing && !root.snapshotReady
        x: root.origin.x - root.radius
        y: root.origin.y - root.radius
        width: root.radius * 2
        height: width
        radius: root.radius
        color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.09)
        border.width: 2
        border.color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.40)
        opacity: Math.max(0, 1 - root.radius / root.limit)
        antialiasing: true
    }
}
