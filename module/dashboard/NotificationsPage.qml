pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../core"
import "../../ui"

ColumnLayout {
    id: root

    required property var center
    spacing: 7

    PanelLabel {
        Layout.fillWidth: true
        Layout.margins: 12
        visible: root.center.history.length === 0
        text: Preferences.keepHistory ? "No notifications yet." : "Notification history is turned off in Settings."
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        muted: true
    }

    ScriptModel {
        id: historyModel
        objectProp: "id"
        values: root.center.history
    }

    Repeater {
        model: historyModel

        SettingRow {
            id: entry
            required property var modelData
            Layout.fillWidth: true
            label: (modelData.title || "Notification") + " · " + modelData.app
            detail: Qt.formatDateTime(modelData.time, "dd MMM · hh:mm")
                + (modelData.body ? "\n" + modelData.body : "")

            background: Rectangle {
                radius: 18
                color: Theme.surfaceLow
            }

            ActionButton {
                Layout.preferredWidth: 34
                Layout.preferredHeight: 34
                leftPadding: 0
                rightPadding: 0
                text: "×"
                Accessible.name: "Clear notification from " + entry.modelData.app
                onClicked: root.center.removeFromHistory(entry.modelData.id)
            }
        }
    }
}
