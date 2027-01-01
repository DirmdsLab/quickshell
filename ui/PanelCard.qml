import QtQuick
import "../core"

FocusScope {
    id: root

    default property alias panelContent: foreground.data
    property bool open: false
    property bool escapeEnabled: true
    property bool outlineFrame: true
    property real originX: width / 2
    property bool attachToBottom: false
    property bool attachToLeft: false
    property bool centeredOnEdge: false
    readonly property int cornerRadius: 27
    readonly property int edgeCurve: 18
    readonly property bool mirrorFrame: attachToLeft && !centeredOnEdge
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
        id: panelTransition
        parent: root
        open: root.open
        originX: root.originX
        fromBottom: root.attachToBottom
        pinToCorner: !root.centeredOnEdge
        attachToLeft: root.mirrorFrame
        leftBleed: root.mirrorFrame ? 2 : root.edgeCurve
        rightBleed: root.mirrorFrame || root.centeredOnEdge ? root.edgeCurve : 2
        topBleed: root.edgeCurve
        bottomBleed: root.edgeCurve

        Canvas {
            id: background

            x: -panelTransition.leftBleed
            y: -root.edgeCurve
            width: root.width + panelTransition.leftBleed + panelTransition.rightBleed
            height: root.height + 2 * root.edgeCurve
            antialiasing: true

            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()

            Connections {
                target: Theme
                function onSurfaceContainerChanged() { background.requestPaint() }
                function onGlassProgressChanged() { background.requestPaint() }
                function onOutlineVariantChanged() { background.requestPaint() }
            }

            Connections {
                target: root
                function onCenteredOnEdgeChanged() { background.requestPaint() }
                function onMirrorFrameChanged() { background.requestPaint() }
                function onAttachToBottomChanged() { background.requestPaint() }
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
                context.translate(root.mirrorFrame ? right + 2 : 0, curve + (root.attachToBottom ? bottom : 0))
                context.scale(root.mirrorFrame ? -1 : 1, root.attachToBottom ? -1 : 1)

                function traceFreeEdges() {
                    context.moveTo(0, -2)
                    context.quadraticCurveTo(left, 0, left, curve)
                    context.lineTo(left, bottom - radius)
                    context.quadraticCurveTo(left, bottom, left + radius, bottom)
                    if (root.centeredOnEdge) {
                        context.lineTo(right - radius, bottom)
                        context.quadraticCurveTo(right, bottom, right, bottom - radius)
                        context.lineTo(right, curve)
                        context.quadraticCurveTo(right, 0, right + curve, -2)
                    } else {
                        context.lineTo(right - curve, bottom)
                        context.quadraticCurveTo(right, bottom, right + 2, bottom + curve)
                    }
                }

                // Keep the closing segment outside the screen edge.
                context.beginPath()
                traceFreeEdges()
                if (!root.centeredOnEdge)
                    context.lineTo(right + 2, -2)
                context.closePath()
                context.fillStyle = Theme.panelPaint(context, height)
                context.fill()

                if (root.outlineFrame) {
                    context.beginPath()
                    traceFreeEdges()
                    context.strokeStyle = Theme.outlineVariant
                    context.lineWidth = 1
                    context.stroke()
                }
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
        enabled: root.open && root.escapeEnabled
        onActivated: root.hide()
    }
}
