pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../core"
import "../../ui"

ActionButton {
    id: root

    required property var windowEntry
    property bool captureAllowed: false
    readonly property var windowHandle: windowEntry?.wayland || null
    readonly property string appId: String(windowEntry?.lastIpcObject?.class || windowHandle?.appId || "")

    text: windowEntry?.title || appId || "Window"
    focusPolicy: Qt.NoFocus
    padding: 0

    contentItem: Item {
        scale: root.down ? 0.975 : 1

        Behavior on scale {
            NumberAnimation { duration: 130; easing.type: Easing.OutCubic }
        }

        Rectangle {
            id: frame
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: footer.top
            anchors.margins: 9
            radius: 11
            color: Theme.surface
            clip: true

            Loader {
                id: snapshot
                anchors.fill: parent
                anchors.margins: 2
                active: root.captureAllowed && !!root.windowHandle
                asynchronous: true
                source: "WorkspaceWindowCapture.qml"
                opacity: item?.hasContent ? 1 : 0

                onLoaded: {
                    item.preserveAspect = true
                    item.windowHandle = Qt.binding(() => root.windowHandle)
                }

                Behavior on opacity {
                    NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                }
            }

            Image {
                id: appIcon
                anchors.centerIn: parent
                width: 42
                height: 42
                opacity: 1 - snapshot.opacity
                visible: status === Image.Ready && opacity > 0
                source: root.appId ? Quickshell.iconPath(root.appId, true) : ""
                fillMode: Image.PreserveAspectFit
            }

            PanelLabel {
                anchors.centerIn: parent
                width: Math.max(0, parent.width - 20)
                text: root.appId || root.text
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                color: Theme.surfaceVariantText
                opacity: 1 - snapshot.opacity
                visible: opacity > 0 && appIcon.status !== Image.Ready
            }
        }

        PanelLabel {
            id: footer
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 13
            anchors.rightMargin: 13
            height: 33
            text: root.text
            color: root.selected ? Theme.primaryContainerText : Theme.surfaceText
            verticalAlignment: Text.AlignVCenter
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
    }
}
