pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../ui"

ColumnLayout {
    id: root

    required property var center

    spacing: 8

    SettingRow {
        Layout.fillWidth: true
        label: "Do Not Disturb"
        detail: "Only critical alerts appear while enabled."

        ActionButton {
            text: Preferences.doNotDisturb ? "On" : "Off"
            selected: Preferences.doNotDisturb
            onClicked: Preferences.apply("doNotDisturb", !Preferences.doNotDisturb)
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Notification sound"
        detail: SystemState.status.sound === "yes" ? "Play a sound when a notification appears."
            : "Install canberra-gtk-play to enable notification sounds."

        ActionButton {
            text: Preferences.notificationSound ? "On" : "Off"
            selected: Preferences.notificationSound
            enabled: SystemState.status.sound === "yes" || Preferences.notificationSound
            onClicked: Preferences.apply("notificationSound", !Preferences.notificationSound)
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Notification history"
        detail: "Keep notifications from this session."

        ActionButton {
            text: Preferences.keepHistory ? "On" : "Off"
            selected: Preferences.keepHistory
            onClicked: Preferences.apply("keepHistory", !Preferences.keepHistory)
        }

        ActionButton {
            text: "Clear"
            enabled: root.center.history.length > 0
            onClicked: root.center.clearHistory()
        }
    }

    PanelLabel {
        text: "App notifications"
        font.weight: Font.DemiBold
    }

    PanelLabel {
        visible: root.center.knownApps.length === 0 && Preferences.mutedApps.length === 0
        muted: true
        text: "Apps appear here after sending a notification."
    }

    Repeater {
        model: root.center.knownApps.concat(Preferences.mutedApps.filter(app => !root.center.knownApps.includes(app)))
        delegate: SettingRow {
            id: appRow
            required property string modelData
            Layout.fillWidth: true
            label: modelData

            ActionButton {
                selected: !Preferences.mutedApps.includes(appRow.modelData)
                text: selected ? "Allowed" : "Muted"
                onClicked: Preferences.toggleApp(appRow.modelData)
            }
        }
    }

    Repeater {
        model: root.center.history
        delegate: SettingRow {
            required property var modelData
            Layout.fillWidth: true
            label: (modelData.title || "Notification") + " · " + modelData.app
            detail: Qt.formatDateTime(modelData.time, "dd MMM · hh:mm")
                + (modelData.body ? "\n" + modelData.body : "")
        }
    }
}
