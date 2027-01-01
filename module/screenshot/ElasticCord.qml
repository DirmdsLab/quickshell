pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes

// The endpoints are pinned to the screen and cursor/crop corner. Gravity
// pulls the middle of the cable down; its control points have damped spring
// inertia. Bound X only: this keeps the ropes outside the crop while allowing
// horizontal cables to sag below their endpoints, like the reference.
Shape {
    id: root

    required property point anchorPoint
    required property point cornerPoint
    required property color cordColor
    property bool animate: true
    readonly property real dx: cornerPoint.x - anchorPoint.x
    readonly property real dy: cornerPoint.y - anchorPoint.y
    readonly property real span: Math.hypot(dx, dy)
    // A nearly horizontal cable has more visible slack than a vertical one.
    // Y grows downward in Qt Quick, so sag is always positive (gravity).
    readonly property real horizontalFraction: Math.abs(dx) / Math.max(1, span)
    readonly property real sag: Math.min(176, span * 0.21 * horizontalFraction * horizontalFraction)

    property real c1x: anchorPoint.x + dx / 3
    property real c2x: anchorPoint.x + dx * 2 / 3
    property real c1y: anchorPoint.y + dy / 3 + sag
    property real c2y: anchorPoint.y + dy * 2 / 3 + sag

    function bounded(value, first, last) {
        return Math.max(Math.min(first, last), Math.min(Math.max(first, last), value))
    }

    // Limit Y to the screen, not to the two endpoints. Near-horizontal
    // cables must be allowed to droop; X alone keeps the curve out of the
    // crop on the matching side. Bounds also suppress runaway overshoot.
    function boundedY(value) {
        return bounded(value, 0, height)
    }

    Behavior on c1x {
        enabled: root.animate && root.visible
        SpringAnimation { spring: 3.2; damping: 0.46; epsilon: 0.35 }
    }
    Behavior on c2x {
        enabled: root.animate && root.visible
        SpringAnimation { spring: 2.6; damping: 0.44; epsilon: 0.35 }
    }
    Behavior on c1y {
        enabled: root.animate && root.visible
        SpringAnimation { spring: 3.2; damping: 0.46; epsilon: 0.35 }
    }
    Behavior on c2y {
        enabled: root.animate && root.visible
        SpringAnimation { spring: 2.6; damping: 0.44; epsilon: 0.35 }
    }

    preferredRendererType: Shape.CurveRenderer
    antialiasing: true

    ShapePath {
        fillColor: "transparent"
        strokeColor: Qt.rgba(root.cordColor.r, root.cordColor.g, root.cordColor.b, 0.22)
        strokeWidth: 5
        capStyle: ShapePath.RoundCap
        startX: root.anchorPoint.x
        startY: root.anchorPoint.y
        PathCubic {
            control1X: root.bounded(root.c1x, root.anchorPoint.x, root.cornerPoint.x)
            control1Y: root.boundedY(root.c1y)
            control2X: root.bounded(root.c2x, root.anchorPoint.x, root.cornerPoint.x)
            control2Y: root.boundedY(root.c2y)
            x: root.cornerPoint.x
            y: root.cornerPoint.y
        }
    }
    ShapePath {
        fillColor: "transparent"
        strokeColor: root.cordColor
        strokeWidth: 2.0
        capStyle: ShapePath.RoundCap
        startX: root.anchorPoint.x
        startY: root.anchorPoint.y
        PathCubic {
            control1X: root.bounded(root.c1x, root.anchorPoint.x, root.cornerPoint.x)
            control1Y: root.boundedY(root.c1y)
            control2X: root.bounded(root.c2x, root.anchorPoint.x, root.cornerPoint.x)
            control2Y: root.boundedY(root.c2y)
            x: root.cornerPoint.x
            y: root.cornerPoint.y
        }
    }
}
