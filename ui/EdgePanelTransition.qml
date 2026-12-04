import QtQuick
import "../core"

Item {
    id: root

    default property alias panelContent: body.data
    required property bool open
    property bool fromBottom: false
    property bool pinToCorner: false
    property bool attachToLeft: false
    property bool keepSlideAttached: true
    property real originX: panelWidth / 2
    property real leftBleed: 0
    property real rightBleed: 0
    property real topBleed: 0
    property real bottomBleed: 0

    readonly property real panelWidth: parent ? parent.width : 0
    readonly property real panelHeight: parent ? parent.height : 0
    readonly property real mouthWidth: Math.min(96, panelWidth * 0.33)
    readonly property real mouthHeight: Math.min(14, panelHeight * 0.12)
    readonly property real slideOvershoot: effect.slideOvershoot
    property real progress: open ? 1 : 0

    x: -leftBleed
    y: -topBleed
    width: panelWidth + leftBleed + rightBleed
    height: panelHeight + topBleed + bottomBleed

    Behavior on progress {
        NumberAnimation {
            duration: root.open ? 460 : 390
            easing.type: Easing.InOutSine
        }
    }

    property MagicLamp effect: MagicLamp {
        parent: root
        anchors.fill: parent
        progress: root.progress
        elasticity: Preferences.panelElasticity
        keepSlideAttached: root.keepSlideAttached
        fromBottom: root.fromBottom
        pinToCorner: root.pinToCorner
        cornerAnchor: Qt.point(root.leftBleed + (root.attachToLeft ? 0 : root.panelWidth),
            root.topBleed + (root.fromBottom ? root.panelHeight : 0))
        keepVisible: root.open
        mouth: Qt.rect(root.leftBleed + root.originX - root.mouthWidth / 2,
            root.topBleed + (root.fromBottom ? root.panelHeight - root.mouthHeight : 0),
            root.mouthWidth, root.mouthHeight)

        Item {
            id: body
            x: root.leftBleed
            y: root.topBleed
            width: root.panelWidth
            height: root.panelHeight
        }
    }

    // Keep focus and hover active, but wait for the controls to reach their final
    // positions before accepting pointer clicks on them.
    property MouseArea pointerGuard: MouseArea {
        parent: root
        z: 1
        x: root.leftBleed
        y: root.topBleed
        width: root.panelWidth
        height: root.panelHeight
        enabled: root.open && root.progress < 0.995
        acceptedButtons: Qt.AllButtons
        onWheel: wheel => { wheel.accepted = true }
    }
}
