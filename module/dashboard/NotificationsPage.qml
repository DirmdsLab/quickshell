pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../ui"
import "../notifications"

ColumnLayout {
    id: root

    required property var center
    spacing: 7

    PanelLabel {
        Layout.fillWidth: true
        Layout.margins: 12
        visible: rows.presented.length === 0
        text: Preferences.keepHistory ? "No notifications yet." : "Notification history is turned off in Settings."
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        muted: true
    }

    NotificationRows {
        id: rows
        entries: root.center.history
        visible: false
    }

    Repeater {
        model: rows.model

        NotificationSwipeRow {
            id: entry
            required property var modelData
            Layout.fillWidth: true
            removing: !rows.liveIds.has(modelData.id)
            onExitFinished: rows.complete(modelData.id)
            onDismissRequested: root.center.removeFromHistory(modelData.id)

            SettingRow {
                width: parent.width
                label: (entry.modelData.title || "Notification") + " · " + entry.modelData.app
                detail: Qt.formatDateTime(entry.modelData.time, "dd MMM · hh:mm")
                    + (entry.modelData.body ? "\n" + entry.modelData.body : "")

                MaterialIconButton {
                    Layout.preferredWidth: 34
                    Layout.preferredHeight: 34
                    glyph: "close"
                    label: "Clear notification from " + entry.modelData.app
                    onClicked: root.center.removeFromHistory(entry.modelData.id)
                }
            }
        }
    }
}
