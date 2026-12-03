import QtQuick
import "../core"

FocusScope {
    id: root

    default property alias panelContent: foreground.data
    property bool open: false
    property real originX: width / 2
    property bool attachToBottom: false
    property bool attachToLeft: false
    readonly property int cornerRadius: 27
    readonly property int edgeCurve: 18
    readonly property bool hovered: pointer.hovered

    visible: open || transition.progress > 0

    function show() { open = true }
    function hide() { open = false }
    function toggle() { open ? hide() : show() }
    function focusPanel() {
        if (open)
            forceActiveFocus()
    }

    property EdgePanelTransition transition: EdgePanelTransition {
        parent: root
        open: root.open
        originX: root.originX
        fromBottom: root.attachToBottom
        pinToCorner: true
        attachToLeft: root.attachToLeft
        leftBleed: root.attachToLeft ? 2 : root.edgeCurve
        rightBleed: root.attachToLeft ? root.edgeCurve : 2
        topBleed: root.edgeCurve
        bottomBleed: root.edgeCurve

        Canvas {
            id: background

            x: root.attachToLeft ? -2 : -root.edgeCurve
            y: -root.edgeCurve
            width: root.width + root.edgeCurve + 2
            height: root.height + 2 * root.edgeCurve
            antialiasing: true

            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()

            Connections {
                target: Theme
                function onDarkChanged() { background.requestPaint() }
            }

            onPaint: {
                const context = getContext("2d")
                const left = root.edgeCurve
                const right = left + root.width
                const bottom = root.height
                const curve = root.edgeCurve
                const radius = Math.min(root.cornerRadius, bottom / 2)

                context.clearRect(0, 0, width, height)
                context.save()
                context.translate(root.attachToLeft ? right + 2 : 0, curve + (root.attachToBottom ? bottom : 0))
                context.scale(root.attachToLeft ? -1 : 1, root.attachToBottom ? -1 : 1)

                function traceFreeEdges() {
                    context.moveTo(0, -2)
                    context.quadraticCurveTo(left, 0, left, curve)
                    context.lineTo(left, bottom - radius)
                    context.quadraticCurveTo(left, bottom, left + radius, bottom)
                    context.lineTo(right - curve, bottom)
                    context.quadraticCurveTo(right, bottom, right + 2, bottom + curve)
                }

                // The canvas bleeds past both attached edges to avoid a visible seam.
                context.beginPath()
                traceFreeEdges()
                context.lineTo(right + 2, -2)
                context.closePath()
                context.fillStyle = Theme.surfaceContainer
                context.fill()

                context.beginPath()
                traceFreeEdges()
                context.strokeStyle = Theme.outlineVariant
                context.lineWidth = 1
                context.stroke()
                context.restore()
            }
        }

        Item {
            id: foreground
            anchors.fill: parent
        }
    }

    HoverHandler {
        id: pointer
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    }

    Shortcut {
        sequence: "Escape"
        context: Qt.WindowShortcut
        enabled: root.open
        onActivated: root.hide()
    }
}
