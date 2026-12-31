pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Quickshell
import "../../core"
import "../../ui"

AbstractButton {
    id: root

    required property var workspace
    property bool addWorkspace: false
    property bool highlighted: false
    property bool dropTarget: false
    property bool captureAllowed: false
    property int captureLimit: 6

    required property var windows
    signal windowMenuRequested()
    readonly property string workspaceName: workspace?.name || ""
    readonly property string displayName: /^\d+$/.test(workspaceName) ? "Workspace " + workspaceName
        : workspaceName === "special" ? "Special workspace" : workspaceName.replace(/^special:/, "")
    readonly property string monitorName: workspace?.monitor?.name || ""
    readonly property bool focusedWorkspace: !!workspace?.focused
    readonly property var monitorBounds: {
        const monitor = workspace?.monitor
        const screen = monitor ? Quickshell.screens.find(output => output.name === monitor.name) : null
        if (screen)
            return { x: screen.x, y: screen.y, width: screen.width, height: screen.height }
        const scale = monitor?.scale || 1
        return {
            x: monitor?.x || 0,
            y: monitor?.y || 0,
            width: (monitor?.width || 1600) / scale,
            height: (monitor?.height || 900) / scale
        }
    }

    text: displayName
    Accessible.name: addWorkspace ? "Focus an empty workspace" : [displayName, monitorName, focusedWorkspace ? "Current workspace" : "",
        windows.length > 1 ? windows.length + " windows" : ""].filter(Boolean).join(", ")
    hoverEnabled: true
    focusPolicy: Qt.NoFocus
    padding: 0

    TapHandler {
        acceptedButtons: Qt.RightButton
        enabled: root.enabled && root.windows.length > 1
        onTapped: root.windowMenuRequested()
    }

    function windowBounds(window, index) {
        const info = window.lastIpcObject
        const monitor = monitorBounds
        if (info?.at?.length >= 2 && info?.size?.length >= 2 && monitor.width > 0 && monitor.height > 0) {
            const rect = {
                x: (info.at[0] - monitor.x) / monitor.width,
                y: (info.at[1] - monitor.y) / monitor.height,
                width: info.size[0] / monitor.width,
                height: info.size[1] / monitor.height
            }
            if (rect.width > 0 && rect.height > 0 && rect.x < 1 && rect.y < 1
                    && rect.x + rect.width > 0 && rect.y + rect.height > 0)
                return rect
        }

        const columns = Math.max(1, Math.ceil(Math.sqrt(windows.length)))
        const rows = Math.max(1, Math.ceil(windows.length / columns))
        return {
            x: (index % columns + 0.08) / columns,
            y: (Math.floor(index / columns) + 0.08) / rows,
            width: 0.84 / columns,
            height: 0.84 / rows
        }
    }

    background: Rectangle {
        radius: 18
        color: root.focusedWorkspace || root.dropTarget ? Theme.primaryContainer
            : root.hovered || root.highlighted ? Theme.surfaceHighest : Theme.surfaceHigh
        border.width: root.dropTarget ? 3 : root.focusedWorkspace || root.highlighted ? 1 : 0
        border.color: Theme.primary

        Behavior on color { ColorAnimation { duration: 150 } }
    }

    contentItem: Item {
        scale: root.down ? 0.97 : 1

        Behavior on scale {
            NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
        }

        Text {
            anchors.centerIn: parent
            visible: root.addWorkspace
            text: "+"
            color: Theme.primary
            font.pixelSize: Math.max(1, Math.round(Math.min(parent.width, parent.height) * 0.32))
            font.weight: Font.Medium
        }

        Rectangle {
            id: backdrop
            visible: !root.addWorkspace
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: footer.top
            anchors.margins: 8
            radius: 12
            color: Theme.surface
            clip: true

            Item {
                id: desktop
                anchors.centerIn: parent
                readonly property real aspect: root.monitorBounds.width / Math.max(1, root.monitorBounds.height)
                width: Math.min(parent.width, parent.height * aspect)
                height: Math.min(parent.height, parent.width / Math.max(0.1, aspect))
                clip: true

                Repeater {
                    model: root.windows

                    delegate: Rectangle {
                        id: tile
                        required property var modelData
                        required property int index

                        readonly property var bounds: root.windowBounds(modelData, index)
                        readonly property var windowHandle: modelData.wayland
                        readonly property string appId: String(modelData.lastIpcObject?.class || windowHandle?.appId || "")

                        x: Math.round(bounds.x * desktop.width)
                        y: Math.round(bounds.y * desktop.height)
                        width: Math.max(4, Math.round(bounds.width * desktop.width))
                        height: Math.max(4, Math.round(bounds.height * desktop.height))
                        z: modelData.activated ? 3 : modelData.lastIpcObject?.floating ? 2 : 1
                        color: Theme.secondaryContainer
                        border.width: 1
                        border.color: modelData.activated ? Theme.primary : Theme.outlineVariant
                        radius: 4
                        clip: true

                        Loader {
                            id: snapshot
                            anchors.fill: parent
                            anchors.margins: 1
                            active: root.captureAllowed && !!tile.windowHandle && tile.index < root.captureLimit
                            asynchronous: true
                            opacity: item?.hasContent ? 1 : 0
                            Behavior on opacity {
                                NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                            }
                            source: "WorkspaceWindowCapture.qml"
                            onLoaded: item.windowHandle = Qt.binding(() => tile.windowHandle)
                        }

                        ColumnLayout {
                            anchors.centerIn: parent
                            width: Math.max(0, parent.width - 8)
                            spacing: 1
                            visible: opacity > 0 && tile.width > 22 && tile.height > 16
                            opacity: 1 - snapshot.opacity

                            Image {
                                Layout.alignment: Qt.AlignHCenter
                                Layout.preferredWidth: 17
                                Layout.preferredHeight: 17
                                visible: status === Image.Ready && tile.height >= 27
                                source: tile.appId ? Quickshell.iconPath(tile.appId, true) : ""
                                fillMode: Image.PreserveAspectFit
                            }

                            PanelLabel {
                                Layout.fillWidth: true
                                text: tile.modelData.title || tile.appId || "Window"
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                color: Theme.secondaryContainerText
                                font.pixelSize: 9
                            }
                        }
                    }
                }
            }

            PanelLabel {
                visible: root.windows.length === 0
                anchors.centerIn: parent
                text: "Empty workspace"
                muted: true
                font.pixelSize: 11
            }
        }

        Rectangle {
            visible: root.windows.length > 1
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: 13
            width: dots.width + 12
            height: 18
            radius: height / 2
            color: Theme.surfaceContainer
            border.color: Theme.outlineVariant
            border.width: 1

            Row {
                id: dots
                anchors.centerIn: parent
                spacing: 3

                Repeater {
                    model: Math.min(3, root.windows.length)
                    delegate: Rectangle {
                        width: 4
                        height: 4
                        radius: 2
                        color: Theme.primary
                    }
                }
            }
        }

        RowLayout {
            id: footer
            visible: !root.addWorkspace
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            height: 32
            spacing: 4

            PanelLabel {
                Layout.fillWidth: true
                text: root.displayName
                font.pixelSize: 13
                font.weight: Font.DemiBold
                elide: Text.ElideRight
                color: root.focusedWorkspace ? Theme.primaryContainerText : Theme.surfaceText
            }

            PanelLabel {
                Layout.maximumWidth: 74
                text: root.monitorName
                font.pixelSize: 10
                elide: Text.ElideRight
                color: root.focusedWorkspace ? Theme.primaryContainerText : Theme.surfaceVariantText
            }
        }
    }
}
