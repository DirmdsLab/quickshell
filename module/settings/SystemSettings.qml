import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../core"
import "../../ui"

ColumnLayout {
    id: root

    spacing: 8

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Battery"
        detail: SystemState.battery ? Math.round(SystemState.battery.percentage * 100) + "%"
            + (SystemState.battery.healthSupported ? " · Health " + Math.round(SystemState.battery.healthPercentage * 100) + "%" : "")
            : "No laptop battery detected"
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Battery saver"
        detail: SystemState.status.profile ? "Power profile: " + SystemState.status.profile
            : "Power Profiles Daemon is unavailable."

        ActionButton {
            selected: SystemState.status.profile === "power-saver"
            text: selected ? "Turn off" : "Turn on"
            enabled: !!SystemState.status.profile && !SystemState.action
            onClicked: SystemState.control("Battery saver", ["profile", selected ? "balanced" : "power-saver"])
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Home storage"
        detail: SystemState.status.storage || "Reading storage…"

        ActionButton {
            text: "Open Home"
            onClicked: SystemState.run("Open Home", ["xdg-open", Quickshell.env("HOME")])
        }

        ActionButton {
            text: "Open Cache"
            onClicked: SystemState.run("Open Cache", ["xdg-open",
                Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache"])
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Screen lock"
        detail: "Lock the current Hyprland session."

        ActionButton {
            text: "Lock now"
            enabled: SystemState.status.lock === "yes"
            onClicked: SystemState.lock()
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Date & time"
        detail: Qt.formatDateTime(clock.date, "dddd, d MMMM yyyy · hh:mm")
            + (SystemState.status.timezone ? " · " + SystemState.status.timezone : "")
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Session language"
        detail: SystemState.status.locale || "Reading system locale…"
    }

    SettingRow {
        Layout.fillWidth: true
        label: "System updates"
        detail: SystemState.status.updates ? "Open your software manager."
            : "Updates are managed by your distribution's package manager."

        ActionButton {
            text: "Open updates"
            enabled: !!SystemState.status.updates
            onClicked: {
                const manager = SystemState.status.updates
                const args = manager === "discover" ? ["--mode", "update"]
                    : manager === "gnome-software" ? ["--mode=updates"] : ["--updates"]
                Quickshell.execDetached([manager].concat(args))
            }
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: SystemState.status.system || "System information"
        detail: [SystemState.status.host, SystemState.status.kernel, SystemState.status.architecture]
            .filter(Boolean).join(" · ")
    }
}
