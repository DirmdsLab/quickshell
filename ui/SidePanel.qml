pragma ComponentBehavior: Bound

import QtQuick
import "../core"

FocusScope {
    id: root

    default property alias panelContent: content.data
    property bool open: false
    property bool leftSide: false
    readonly property bool hovered: pointer.hovered
    readonly property int cornerRadius: 24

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
        enabled: root.open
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

                Rectangle {
                    anchors.fill: parent
                    z: -1
                    radius: root.cornerRadius
                    topLeftRadius: root.leftSide ? 0 : radius
                    bottomLeftRadius: root.leftSide ? 0 : radius
                    topRightRadius: root.leftSide ? radius : 0
                    bottomRightRadius: root.leftSide ? radius : 0
                    color: Theme.surfaceContainer
                    border.width: 1
                    border.color: Theme.outlineVariant
                }
            }
        }
    }
}
