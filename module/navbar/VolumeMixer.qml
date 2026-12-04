pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire
import "../../core"
import "../../ui"

Rectangle {
    id: root

    required property bool hasOutput
    required property int maxAppListHeight
    readonly property var streams: {
        const result = []
        for (const node of Pipewire.nodes.values) {
            if (node?.type === PwNodeType.AudioOutStream && node.audio)
                result.push(node)
        }
        return result
    }
    readonly property var applications: {
        const groups = new Map()
        for (const node of streams) {
            if (!node.ready)
                continue
            const props = node.properties
            const name = props["application.name"] || node.description || node.nickname || node.name
            const key = props["application.id"] || props["application.name"] || props["application.process.binary"] || node.id
            const existing = groups.get(key)
            if (existing)
                existing.nodes.push(node)
            else
                groups.set(key, { name: name, icon: props["application.icon-name"] || "", nodes: [node] })
        }
        return Array.from(groups.values()).sort((left, right) => left.name.localeCompare(right.name))
    }

    radius: 24
    color: Theme.surfaceLow
    implicitHeight: layout.implicitHeight + 20

    PwObjectTracker { objects: root.streams }

    ColumnLayout {
        id: layout
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 10
        spacing: 5

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            MaterialIconButton {
                glyph: SystemState.muted ? "muted" : "volume"
                label: SystemState.muted ? "Unmute output" : "Mute output"
                enabled: root.hasOutput
                onClicked: SystemState.toggleMute(SystemState.sink)
            }

            LevelSlider {
                Layout.fillWidth: true
                label: "Output volume"
                showLabel: false
                available: root.hasOutput
                level: SystemState.volume
                onAdjusted: value => SystemState.setLevel(SystemState.sink, value)
            }
        }

        PanelLabel {
            Layout.leftMargin: 9
            text: root.applications.length ? "App volume" : "No apps playing audio"
            muted: true
        }

        ListView {
            id: apps
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(root.maxAppListHeight, count * 68)
            Layout.minimumHeight: 0
            visible: count > 0
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: root.applications
            ScrollBar.vertical: ScrollBar { id: appScroll }

            delegate: ColumnLayout {
                id: appRow

                required property var modelData
                readonly property bool muted: modelData.nodes.every(node => node?.audio?.muted)
                readonly property real volume: Math.max(0, ...modelData.nodes.map(node => (node?.audio?.volume ?? 0) * 100))

                width: apps.width - (appScroll.visible ? 9 : 0)
                height: 68
                spacing: 0

                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: 9
                    Layout.topMargin: 6
                    spacing: 8

                    Item {
                        Layout.preferredWidth: 18
                        Layout.preferredHeight: 18

                        Image {
                            id: appIcon
                            anchors.fill: parent
                            source: appRow.modelData.icon ? Quickshell.iconPath(appRow.modelData.icon, true) : ""
                            sourceSize: Qt.size(24, 24)
                            fillMode: Image.PreserveAspectFit
                        }

                        MaterialIcon {
                            anchors.centerIn: parent
                            glyph: "apps"
                            size: 16
                            visible: appIcon.status !== Image.Ready
                        }
                    }

                    PanelLabel {
                        Layout.fillWidth: true
                        text: appRow.modelData.name
                        elide: Text.ElideRight
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    MaterialIconButton {
                        glyph: appRow.muted ? "muted" : "volume"
                        label: (appRow.muted ? "Unmute " : "Mute ") + appRow.modelData.name
                        implicitHeight: 35
                        onClicked: {
                            const mute = !appRow.muted
                            for (const node of appRow.modelData.nodes) {
                                if (node?.audio)
                                    node.audio.muted = mute
                            }
                        }
                    }

                    LevelSlider {
                        Layout.fillWidth: true
                        label: appRow.modelData.name + " volume"
                        showLabel: false
                        level: appRow.volume
                        onAdjusted: value => {
                            for (const node of appRow.modelData.nodes)
                                SystemState.setLevel(node, value)
                        }
                    }
                }
            }
        }
    }
}
