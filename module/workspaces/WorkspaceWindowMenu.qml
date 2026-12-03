pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import "../../core"
import "../../ui"

FocusScope {
    id: root

    property var workspace: null
    required property var entries
    property point origin: Qt.point(0, 0)
    signal windowSelected(var window)
    signal dismissed()

    anchors.fill: parent
    z: 2
    visible: !!workspace && entries.length > 1

    function showFor(workspace, origin) {
        root.origin = origin
        root.workspace = workspace
    }

    function dismiss() {
        workspace = null
    }

    onEntriesChanged: {
        if (workspace && entries.length < 2)
            dismiss()
    }

    onVisibleChanged: {
        if (visible) {
            Qt.callLater(() => {
                if (!root.visible)
                    return
                list.currentIndex = 0
                list.contentY = 0
                list.forceActiveFocus()
            })
        } else {
            dismissed()
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: root.dismiss()
    }

    Rectangle {
        id: panel
        width: Math.max(1, Math.min(370, root.width - 24))
        height: Math.max(1, Math.min(root.height - 24, 404, root.entries.length * 46 + 16))
        x: Math.max(12, Math.min(root.width - width - 12,
            root.origin.x + width + 20 <= root.width ? root.origin.x + 8 : root.origin.x - width))
        y: Math.max(12, Math.min(root.origin.y, root.height - height - 12))
        radius: 22
        color: Theme.surfaceContainer
        border.width: 1
        border.color: Theme.outlineVariant

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
        }

        ListView {
            id: list
            anchors.fill: parent
            anchors.margins: 8
            model: root.visible ? root.entries : []
            keyNavigationEnabled: true
            boundsBehavior: Flickable.StopAtBounds
            clip: true

            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            Keys.onReturnPressed: {
                if (root.entries[currentIndex])
                    root.windowSelected(root.entries[currentIndex])
            }
            Keys.onEnterPressed: {
                if (root.entries[currentIndex])
                    root.windowSelected(root.entries[currentIndex])
            }

            delegate: ActionButton {
                id: windowButton
                required property var modelData
                required property int index

                width: list.width
                height: 46
                focusPolicy: Qt.NoFocus
                selected: ListView.isCurrentItem
                text: modelData?.title || modelData?.lastIpcObject?.class || "Window"
                onHoveredChanged: {
                    if (hovered)
                        list.currentIndex = index
                }
                onClicked: root.windowSelected(modelData)

                contentItem: PanelLabel {
                    text: windowButton.text
                    color: windowButton.selected ? Theme.primaryContainerText : Theme.surfaceText
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                }
            }
        }
    }
}
