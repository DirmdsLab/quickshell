pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../core"
import "../../ui"

PanelCard {
    id: root

    signal navigate(string destination)

    width: parent ? Math.min(342, parent.width - 16) : 342
    height: content.implicitHeight + 30
    anchors.top: parent.top
    anchors.right: parent.right
    anchors.rightMargin: 10
    anchors.topMargin: 8 - (height + 8) * (1 - progress)

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    ColumnLayout {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 15
        anchors.rightMargin: 15
        y: 15
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    text: Qt.formatTime(clock.date, "hh:mm")
                    color: Theme.surfaceText
                    font.pixelSize: 28
                    font.weight: Font.Medium
                }
                Text {
                    Layout.fillWidth: true
                    text: Qt.formatDate(clock.date, "dddd, d MMMM")
                    color: Theme.surfaceVariantText
                    font.pixelSize: 12
                    elide: Text.ElideRight
                }
            }

            ActionButton {
                text: "Lock"
                enabled: SystemState.status.lock === "yes"
                onClicked: {
                    root.hide()
                    SystemState.lock()
                }
            }
        }

        GridLayout {
            Layout.fillWidth: true
            columns: 2
            columnSpacing: 6
            rowSpacing: 6

            Repeater {
                model: [
                    { label: "Quick settings", page: "quicksettings" },
                    { label: "Settings", page: "settings" },
                    { label: "Launcher", page: "launcher" },
                    { label: "Clipboard", page: "clipboard" },
                    { label: "Notifications", page: "notifications" }
                ]
                delegate: ActionButton {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    text: modelData.label
                    onClicked: root.navigate(modelData.page)
                }
            }

            ActionButton {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                text: "Close"
                onClicked: root.hide()
            }
        }
    }
}
