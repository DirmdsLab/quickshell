pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import "../../core"
import "../../ui"

GridLayout {
    id: root

    required property bool active
    property string distro: ""
    property real uptime: -1
    readonly property bool wide: width >= 470
    readonly property string loginName: Quickshell.env("USER") || Quickshell.env("LOGNAME") || "User"
    readonly property string windowManager: Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")
        ? "Hyprland" : (Quickshell.env("XDG_CURRENT_DESKTOP") || "").split(":").join(" · ") || "—"

    columns: wide ? 2 : 1
    rowSpacing: 10
    columnSpacing: 10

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
        Layout.preferredWidth: 228
        spacing: 10

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 143
            radius: 22
            color: Theme.primaryContainer

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 3

                Rectangle {
                    id: avatar
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 54
                    Layout.preferredHeight: 54
                    radius: width / 2
                    color: Theme.primary

                    Text {
                        anchors.centerIn: parent
                        text: root.loginName.slice(0, 2).toUpperCase()
                        visible: portrait.status !== Image.Ready
                        color: Theme.primaryText
                        font.pixelSize: 18
                        font.weight: Font.DemiBold
                    }

                    Rectangle {
                        id: portraitMask
                        anchors.fill: parent
                        radius: width / 2
                        layer.enabled: true
                        visible: false
                    }

                    Image {
                        id: portrait
                        anchors.fill: parent
                        source: Preferences.hasProfilePhoto ? Preferences.profilePhotoUrl : ""
                        fillMode: Image.PreserveAspectCrop
                        sourceSize: Qt.size(144, 144)
                        asynchronous: true
                        cache: false
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            maskEnabled: true
                            maskSource: portraitMask
                        }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: root.distro || "Linux"
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    color: Theme.primaryContainerText
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                }

                Text {
                    Layout.fillWidth: true
                    text: root.windowManager + " · Up " + root.uptimeLabel(root.uptime)
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    color: Theme.primaryContainerText
                    font.pixelSize: 12
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 115
            radius: 22
            color: Theme.surfaceLow

            Column {
                anchors.centerIn: parent
                spacing: 2

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatTime(clock.date, "HH:mm")
                    color: Theme.surfaceText
                    font.pixelSize: 39
                    font.weight: Font.DemiBold
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatDate(clock.date, "ddd, d MMM")
                    color: Theme.surfaceVariantText
                    font.pixelSize: 13
                }
            }
        }
    }

    CalendarCard {
        today: clock.date
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredWidth: 362
        Layout.preferredHeight: 268
    }
}
