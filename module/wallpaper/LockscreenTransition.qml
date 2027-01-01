pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import "../../core"

// A separate, temporary curtain above the workspace-21 startup windows.
// Never change the normal wallpaper controller's state or lockscreen input.
Scope {
    id: root

    property string phase: "idle"
    readonly property bool transitioning: phase !== "idle"
    property string ownerToken: ""
    property string imagePath: ""
    property color fill: Theme.surface
    property point center: Qt.point(0.5, 0.5)
    property real opening: 1

    function begin(token, path, accent) {
        if (!token || transitioning || Quickshell.screens.length === 0)
            return false
        ownerToken = token
        imagePath = path
        fill = Theme.irisColor(accent)
        center = Qt.point(0.15 + Math.random() * 0.7, 0.15 + Math.random() * 0.7)
        opening = 1
        phase = "closing"
        watchdog.restart()
        mapDelay.restart()
        return true
    }

    function stateFor(token) {
        return token && token === ownerToken ? phase : "idle"
    }

    function reveal(token) {
        if (!token || token !== ownerToken || phase !== "covered")
            return false
        phase = "opening"
        openIris.start()
        return true
    }

    function abort(token) {
        if (!token || token !== ownerToken)
            return false
        reset()
        return true
    }

    function reset() {
        phase = "idle"
        mapDelay.stop()
        watchdog.stop()
        closeIris.stop()
        openIris.stop()
        ownerToken = ""
        opening = 1
        imagePath = ""
    }

    // Give the newly mapped layer a frame before starting the iris.
    Timer {
        id: mapDelay
        interval: 45
        onTriggered: if (root.phase === "closing") closeIris.start()
    }

    property NumberAnimation closeAnimation: NumberAnimation {
        id: closeIris
        target: root
        property: "opening"
        from: 1
        to: 0
        duration: 310
        easing.type: Easing.InOutCubic
        onFinished: if (root.phase === "closing") root.phase = "covered"
    }

    property NumberAnimation openAnimation: NumberAnimation {
        id: openIris
        target: root
        property: "opening"
        from: 0
        to: 1
        duration: 500
        easing.type: Easing.InOutCubic
        onFinished: if (root.phase === "opening") root.reset()
    }

    // Release the visual cover even if the calling script is killed.
    Timer {
        id: watchdog
        interval: 20000
        onTriggered: root.reset()
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: iris

            required property ShellScreen modelData
            readonly property bool imageReady: curtain.status === Image.Ready
            readonly property real centerX: width * root.center.x
            readonly property real centerY: height * root.center.y
            readonly property real radius: root.opening * (2 + Math.hypot(
                Math.max(centerX, width - centerX), Math.max(centerY, height - centerY)))

            screen: modelData
            visible: root.transitioning
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            mask: Region {}
            WlrLayershell.namespace: "uwu-wallpaper-iris"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            Shape {
                anchors.fill: parent
                visible: !iris.imageReady
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    strokeWidth: -1
                    fillColor: root.fill
                    fillRule: ShapePath.OddEvenFill
                    startX: 0
                    startY: 0
                    PathLine { x: iris.width; y: 0 }
                    PathLine { x: iris.width; y: iris.height }
                    PathLine { x: 0; y: iris.height }
                    PathLine { x: 0; y: 0 }
                    PathAngleArc {
                        centerX: iris.centerX
                        centerY: iris.centerY
                        radiusX: iris.radius
                        radiusY: iris.radius
                        startAngle: 0
                        sweepAngle: 360
                        moveToStart: true
                    }
                }
            }

            Item {
                id: apertureMask
                anchors.fill: parent
                visible: false
                layer.enabled: iris.imageReady

                Rectangle {
                    x: iris.centerX - iris.radius
                    y: iris.centerY - iris.radius
                    width: iris.radius * 2
                    height: width
                    radius: iris.radius
                    antialiasing: true
                    color: "white"
                }
            }

            Image {
                id: curtain
                readonly property string path: root.imagePath
                anchors.fill: parent
                visible: iris.imageReady
                source: path ? "file://" + path.split("/").map(encodeURIComponent).join("/") : ""
                asynchronous: true
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(iris.modelData.width, iris.modelData.height)
                layer.enabled: iris.imageReady
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: apertureMask
                    maskInverted: true
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 0.3
                }
            }
        }
    }
}
