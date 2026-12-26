pragma ComponentBehavior: Bound

import QtQuick

MouseArea {
    id: root

    required property color selectionColor
    property point startPoint: Qt.point(0, 0)
    property point currentPoint: Qt.point(0, 0)
    property bool armed: false
    property bool dragging: false
    readonly property int dragThreshold: 6

    acceptedButtons: Qt.LeftButton

    function begin(x, y) {
        startPoint = Qt.point(x, y)
        currentPoint = startPoint
        armed = true
        dragging = false
    }

    function update(x, y) {
        if (!armed)
            return
        currentPoint = Qt.point(Math.max(0, Math.min(width, x)), Math.max(0, Math.min(height, y)))
        if (!dragging)
            dragging = Math.hypot(currentPoint.x - startPoint.x, currentPoint.y - startPoint.y)
                >= dragThreshold
    }

    function reset() {
        armed = false
        dragging = false
    }

    onPressed: mouse => begin(mouse.x, mouse.y)
    onPositionChanged: mouse => update(mouse.x, mouse.y)
    onReleased: reset()
    onCanceled: reset()
    onEnabledChanged: if (!enabled) reset()

    Rectangle {
        visible: root.dragging
        x: Math.min(root.startPoint.x, root.currentPoint.x)
        y: Math.min(root.startPoint.y, root.currentPoint.y)
        width: Math.abs(root.currentPoint.x - root.startPoint.x)
        height: Math.abs(root.currentPoint.y - root.startPoint.y)
        color: Qt.rgba(root.selectionColor.r, root.selectionColor.g, root.selectionColor.b, 0.22)
        border.color: Qt.rgba(root.selectionColor.r, root.selectionColor.g, root.selectionColor.b, 0.85)
        border.width: 1
    }
}
