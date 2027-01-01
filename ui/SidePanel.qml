pragma ComponentBehavior: Bound

import QtQuick
import "../core"

FocusScope {
    id: root

    default property alias panelContent: content.data
    property bool open: false
    property bool escapeEnabled: true
    property bool leftSide: false
    readonly property bool hovered: pointer.hovered
    readonly property int cornerRadius: 27

    width: 70
    height: parent ? Math.min(300, Math.max(100, parent.height - 72)) : 300
    anchors.left: leftSide ? parent.left : undefined
    anchors.right: leftSide ? undefined : parent.right
    anchors.verticalCenter: parent.verticalCenter
    visible: open || transition.progress > 0

    function show() { open = true }
    function hide() { open = false }
    function focusPanel() { if (open) forceActiveFocus() }

    property HoverHandler sidePointer: HoverHandler {
        id: pointer
        parent: root
    }

    Shortcut {
        sequence: "Escape"
        context: Qt.WindowShortcut
        enabled: root.open && root.escapeEnabled
        onActivated: root.hide()
    }

    // Rotate the shared top-edge effect to the panel's screen edge.
    property Item sideMotion: Item {
        parent: root
        anchors.centerIn: parent
        width: root.height
        height: root.width
        rotation: root.leftSide ? -90 : 90

        EdgePanelTransition {
            id: transition
            open: root.open

            Item {
                id: content
                anchors.centerIn: parent
                width: root.width
                height: root.height
                rotation: root.leftSide ? 90 : -90

                Canvas {
                    id: frame

                    anchors.fill: parent
                    z: -1
                    antialiasing: true
                    onAvailableChanged: if (available) requestPaint()
                    onWidthChanged: requestPaint()
                    onHeightChanged: requestPaint()

                    Connections {
                        target: Theme
                        function onSurfaceContainerChanged() { frame.requestPaint() }
                        function onGlassProgressChanged() { frame.requestPaint() }
                    }

                    Connections {
                        target: root
                        function onLeftSideChanged() { frame.requestPaint() }
                    }

                    onPaint: {
                        const context = getContext("2d")
                        // Fit the joins within the existing panel and shader bounds.
                        const join = Math.min(9, width / 4, height / 4)
                        const farEdge = height - join
                        const radius = Math.min(root.cornerRadius, width - join, (farEdge - join) / 2)

                        context.clearRect(0, 0, width, height)
                        context.save()
                        if (!root.leftSide) {
                            context.translate(width, 0)
                            context.scale(-1, 1)
                        }

                        context.beginPath()
                        context.moveTo(0, 0)
                        context.quadraticCurveTo(0, join, join, join)
                        context.lineTo(width - radius, join)
                        context.quadraticCurveTo(width, join, width, join + radius)
                        context.lineTo(width, farEdge - radius)
                        context.quadraticCurveTo(width, farEdge, width - radius, farEdge)
                        context.lineTo(join, farEdge)
                        context.quadraticCurveTo(0, farEdge, 0, height)
                        context.closePath()
                        context.fillStyle = Theme.panelPaint(context, height)
                        context.fill()
                        context.restore()
                    }
                }
            }
        }
    }
}
