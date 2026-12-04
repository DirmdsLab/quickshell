import QtQuick

Item {
    id: root

    default property alias content: sceneItem.data
    required property real progress
    required property rect mouth
    property real elasticity: 1
    property bool keepSlideAttached: false
    property bool fromBottom: false
    property bool pinToCorner: false
    property point cornerAnchor: Qt.point(0, 0)
    property bool keepVisible: false

    readonly property bool deforming: progress > 0 && progress < 1
    readonly property rect bounds: {
        const x = Math.max(0, Math.min(width - 1, mouth.x))
        const y = Math.max(0, Math.min(height - 1, mouth.y))
        return Qt.rect(x, y, Math.max(1, Math.min(width - x, mouth.width)),
            Math.max(1, Math.min(height - y, mouth.height)))
    }
    readonly property bool useMesh: deforming && (elasticity > 0 || keepSlideAttached)
        && GraphicsInfo.api !== GraphicsInfo.Software
        && warp.status !== ShaderEffect.Error
    readonly property bool useScale: deforming && elasticity > 0 && !useMesh
    readonly property real fallbackProgress: progress * progress * (3 - 2 * progress)
    readonly property real renderScale: 1 / Math.max(1, width / 2560, height / 1440)
    readonly property real slideOvershoot: Math.min(18, height * 0.065) * (1 - elasticity)
    readonly property real slideOffset: {
        const direction = fromBottom ? 1 : -1
        const remaining = 1 - progress
        const travel = height * remaining * remaining * remaining
        // A short pass beyond the resting position also supplies a recoil on close.
        const rebound = Math.min(18, height * 0.065) * 6.75 * progress * progress * remaining
        return direction * (travel - rebound)
    }
    readonly property real outwardSlide: fromBottom ? -slideOffset : slideOffset
    readonly property bool holdSlideEdge: keepSlideAttached && elasticity < 1 && outwardSlide > 0
    readonly property real slideStretch: holdSlideEdge && !useMesh
        ? (1 - elasticity) * outwardSlide / Math.max(1, fromBottom ? cornerAnchor.y : height - cornerAnchor.y) : 0

    visible: keepVisible || progress > 0
    opacity: Math.min(1, progress / 0.115)

    // Render the original items at rest. The texture exists only during motion.
    property Item scene: Item {
        id: sceneItem
        parent: root
        width: root.width
        height: root.height
        x: root.useScale && !root.pinToCorner
            ? root.bounds.x * (1 - root.fallbackProgress) * root.elasticity : 0
        y: root.useMesh ? 0 : (root.holdSlideEdge
                ? (root.pinToCorner ? 0 : -root.cornerAnchor.y * root.slideStretch)
                : root.slideOffset * (1 - root.elasticity))
            + (root.useScale && !root.pinToCorner
                ? root.bounds.y * (1 - root.fallbackProgress) * root.elasticity : 0)

        transform: Scale {
            origin.x: root.pinToCorner ? root.cornerAnchor.x : 0
            origin.y: root.pinToCorner ? root.cornerAnchor.y : 0
            xScale: root.useScale ? root.fallbackProgress
                + (1 - root.fallbackProgress) * (1 - root.elasticity
                    + root.elasticity * root.bounds.width / Math.max(1, root.width)) : 1
            yScale: (root.useScale ? root.fallbackProgress
                + (1 - root.fallbackProgress) * (1 - root.elasticity
                    + root.elasticity * root.bounds.height / Math.max(1, root.height)) : 1)
                + root.slideStretch
        }
    }

    property ShaderEffectSource texture: ShaderEffectSource {
        parent: root
        sourceItem: root.useMesh ? root.scene : null
        hideSource: root.useMesh
        visible: false
        smooth: true
        textureSize: Qt.size(Math.max(1, Math.round(root.width * root.renderScale)),
            Math.max(1, Math.round(root.height * root.renderScale)))
    }

    property ShaderEffect deformEffect: ShaderEffect {
        id: warp
        parent: root
        anchors.fill: parent
        visible: root.useMesh

        property var source: root.texture
        property real unfold: root.progress
        property real bottomOrigin: root.fromBottom ? 1 : 0
        property real cornerPinned: root.pinToCorner ? 1 : 0
        property real elasticity: root.elasticity
        property real slideOffset: root.slideOffset
        property real holdSlideEdge: root.holdSlideEdge ? 1 : 0
        property vector2d cornerPosition: Qt.vector2d(root.cornerAnchor.x, root.cornerAnchor.y)
        property vector2d panelSize: Qt.vector2d(root.width, root.height)
        property vector4d mouthBounds: Qt.vector4d(root.bounds.x, root.bounds.y, root.bounds.width, root.bounds.height)

        mesh: GridMesh { resolution: Qt.size(34, 38) }
        vertexShader: "shaders/magic-lamp.vert.qsb"
    }
}
