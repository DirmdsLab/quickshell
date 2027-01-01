pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "../../core"
import "../../ui"

GridLayout {
    id: root

    required property bool active
    property string distro: ""
    property real uptime: -1
    property string workspaceLabel: ""
    readonly property bool wide: width >= 430
    readonly property string clockFont: {
        const available = Array.from(Qt.fontFamilies())
        return ["Nunito", "Quicksand", "Varela Round", "Lato"].find(family => available.includes(family)) || "sans-serif"
    }
    readonly property string loginName: Quickshell.env("USER") || Quickshell.env("LOGNAME") || "User"
    readonly property string windowManager: Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")
        ? "Hyprland" : (Quickshell.env("XDG_CURRENT_DESKTOP") || "").split(":").join(" · ") || "—"

    columns: wide ? 2 : 1
    rowSpacing: 10
    columnSpacing: 28

    function uptimeLabel(seconds) {
        if (seconds < 0)
            return "—"
        const minutes = Math.floor(seconds / 60)
        const days = Math.floor(minutes / 1440)
        const hours = Math.floor(minutes / 60) % 24
        const remainder = minutes % 60
        return (days ? days + "d " : "") + (hours ? hours + "h " : "") + remainder + "m"
    }

    SystemClock { id: clock; enabled: root.active; precision: SystemClock.Minutes }

    onActiveChanged: if (active) workspaceRefresh.restart()

    Connections {
        target: Hyprland
        enabled: root.active

        function onRawEvent(event) {
            if (event.name === "workspace" || event.name === "workspacev2"
                    || event.name === "activespecial" || event.name === "activespecialv2"
                    || event.name === "focusedmon" || event.name === "focusedmonv2"
                    || event.name === "moveworkspacev2" || event.name === "configreloaded")
                workspaceRefresh.restart()
        }
    }

    Timer {
        id: workspaceRefresh
        interval: 30
        onTriggered: {
            if (!root.active || !Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE"))
                return
            if (workspaceProbe.running)
                restart()
            else
                workspaceProbe.running = true
        }
    }

    Process {
        id: workspaceProbe
        command: ["hyprctl", "-j", "monitors"]
        stdout: StdioCollector { id: monitorInfo }

        onExited: (code, status) => {
            if (code !== 0 || status !== 0)
                return
            try {
                const monitor = JSON.parse(monitorInfo.text).find(entry => entry.focused)
                const special = monitor?.specialWorkspace ?? monitor?.special_workspace
                root.workspaceLabel = special?.name && Number(special.id) !== 0
                    ? special.name.replace(/^special:/, "")
                    : String(monitor?.activeWorkspace?.id ?? "")
            } catch (error) {
                console.warn("Dashboard workspace:", error)
            }
        }
    }

    Timer {
        interval: 30000
        repeat: true
        running: root.active
        triggeredOnStart: true
        onTriggered: if (!probe.running) probe.running = true
    }

    Process {
        id: probe
        command: ["bash", Quickshell.shellPath("scripts/dashboard-metrics"), "overview"]
        stdout: SplitParser {
            onRead: line => {
                if (line.startsWith("distro="))
                    root.distro = line.slice(7).trim()
                else if (line.startsWith("uptime="))
                    root.uptime = Number(line.slice(7))
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredWidth: 250
        Layout.fillHeight: false
        Layout.alignment: Qt.AlignVCenter
        spacing: 5

        ProfileAvatar {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: root.wide ? 134 : 106
            Layout.preferredHeight: Layout.preferredWidth
            Layout.bottomMargin: 7
            initials: root.loginName.slice(0, 2).toUpperCase()
        }

        PanelLabel {
            Layout.fillWidth: true
            text: root.loginName
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            font.pixelSize: 22
            font.weight: Font.Medium
        }

        PanelLabel {
            Layout.fillWidth: true
            text: root.distro || "Linux"
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            muted: true
        }

        PanelLabel {
            Layout.fillWidth: true
            text: root.windowManager + " · Up " + root.uptimeLabel(root.uptime)
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            muted: true
        }

        PanelLabel {
            Layout.fillWidth: true
            visible: root.workspaceLabel !== ""
            text: "Workspace " + root.workspaceLabel
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            muted: true
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredWidth: 360
        Layout.fillHeight: false
        Layout.alignment: Qt.AlignVCenter
        spacing: 5

        CalendarCard {
            id: calendar
            today: clock.date
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.preferredHeight: detailOpen ? 246 : 194
        }

        RowLayout {
            Layout.fillWidth: true
            visible: !calendar.detailOpen
            Layout.leftMargin: 12
            Layout.rightMargin: 12
            spacing: 10

            PanelLabel {
                text: Qt.formatTime(clock.date, "HH:mm")
                color: Theme.surfaceText
                font.family: root.clockFont
                font.pixelSize: 36
                font.weight: Font.Normal
                font.letterSpacing: -0.4
            }

            PanelLabel {
                Layout.fillWidth: true
                text: Qt.formatDate(clock.date, "ddd, d MMM")
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideRight
                muted: true
            }
        }
    }
}
