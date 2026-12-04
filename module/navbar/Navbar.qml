pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../../core"
import "../../ui"

PanelCard {
    id: root

    signal navigate(string destination)
    property bool mixerOpen: false
    property real mixerReveal: mixerOpen ? 1 : 0
    property real lastSampleTime: 0
    property var lastCounters: new Map()
    property real downloadRate: -1
    property real uploadRate: -1

    readonly property bool hasOutput: !!SystemState.sink?.audio
    readonly property var shortcuts: [
        { glyph: "controls", name: "Quick settings", page: "quicksettings" },
        { glyph: "apps", name: "Launcher", page: "launcher" },
        { glyph: "clipboard", name: "Clipboard", page: "clipboard" },
        { glyph: "bell", name: "Notifications", page: "notifications" },
        { glyph: "settings", name: "Settings", page: "settings" }
    ]

    outlineFrame: false
    width: parent ? Math.max(1, Math.min(392, parent.width - 12)) : 392
    height: content.implicitHeight + 28
    anchors.top: parent.top
    anchors.right: parent.right

    Behavior on mixerReveal {
        enabled: root.visible
        NumberAnimation {
            duration: root.mixerOpen ? 245 : 185
            easing.type: root.mixerOpen ? Easing.OutCubic : Easing.InOutCubic
        }
    }

    onOpenChanged: {
        if (!open) {
            lastSampleTime = 0
            lastCounters = new Map()
            downloadRate = -1
            uploadRate = -1
            trafficProbe.running = false
        } else {
            SystemState.refresh()
        }
    }
    onVisibleChanged: if (!visible) mixerOpen = false

    function readTraffic(text) {
        let sampleTime = 0
        const counters = new Map()
        for (const line of text.trim().split("\n")) {
            const [name, rx, tx] = line.trim().split(/\s+/)
            if (tx === undefined) {
                if (name === "time")
                    sampleTime = Number(rx)
            } else if (Number.isFinite(Number(rx)) && Number.isFinite(Number(tx))) {
                counters.set(name, [Number(rx), Number(tx)])
            }
        }

        const elapsed = sampleTime - lastSampleTime
        let downloaded = 0
        let uploaded = 0
        let matchingLink = false
        if (lastSampleTime > 0 && elapsed > 0 && elapsed < 5) {
            for (const [name, current] of counters) {
                const last = lastCounters.get(name)
                if (!last || current[0] < last[0] || current[1] < last[1])
                    continue
                downloaded += current[0] - last[0]
                uploaded += current[1] - last[1]
                matchingLink = true
            }
        }
        downloadRate = matchingLink ? downloaded / elapsed : -1
        uploadRate = matchingLink ? uploaded / elapsed : -1
        lastSampleTime = sampleTime
        lastCounters = counters
    }

    function rateLabel(bytes) {
        if (bytes < 0)
            return "—"
        const rate = bytes * (Preferences.networkSpeedUnit === "Mbps" ? 8 : 1) / 1000000
        return rate.toFixed(rate >= 100 ? 0 : rate >= 10 ? 1 : 2)
    }

    Timer {
        interval: 1000
        repeat: true
        triggeredOnStart: true
        running: root.open
        onTriggered: if (!trafficProbe.running) trafficProbe.running = true
    }

    Process {
        id: trafficProbe
        command: ["bash", Quickshell.shellPath("scripts/navbar-traffic")]
        stdout: StdioCollector { id: trafficReport }
        onExited: (code, status) => {
            if (root.open)
                root.readTraffic(code === 0 && status === 0 ? trafficReport.text : "")
        }
    }

    ColumnLayout {
        id: content
        x: 14
        y: 13
        width: root.width - 28
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            spacing: 5

            Button {
                id: speedButton
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Accessible.name: "Download " + root.rateLabel(root.downloadRate) + ", upload "
                    + root.rateLabel(root.uploadRate) + " " + Preferences.networkSpeedUnit
                Accessible.description: "Switch network speed unit"
                implicitHeight: 48
                padding: 8
                hoverEnabled: true

                onClicked: Preferences.apply("networkSpeedUnit", Preferences.networkSpeedUnit === "Mbps" ? "MB/s" : "Mbps")

                contentItem: RowLayout {
                    spacing: 5

                    RateValue { glyph: "download"; rate: root.downloadRate }
                    RateValue { glyph: "upload"; rate: root.uploadRate }

                    PanelLabel {
                        text: Preferences.networkSpeedUnit
                        muted: true
                        font.pixelSize: 11
                    }
                }

                background: Rectangle {
                    radius: 23
                    color: speedButton.pressed ? Theme.secondaryContainer
                        : speedButton.hovered ? Theme.surfaceHighest : Theme.surfaceHigh
                    border.width: speedButton.visualFocus ? 2 : 0
                    border.color: Theme.primary
                }
            }

            MaterialIconButton {
                glyph: SystemState.muted ? "muted" : "volume"
                label: root.mixerOpen ? "Collapse volume mixer" : "Expand volume mixer"
                selected: root.mixerOpen
                tonal: true
                onClicked: root.mixerOpen = !root.mixerOpen
            }

            MaterialIconButton {
                glyph: "close"
                label: "Close navbar"
                onClicked: root.hide()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            uniformCellSizes: true
            Layout.topMargin: 10
            spacing: 2

            Repeater {
                model: root.shortcuts

                MaterialIconButton {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.minimumWidth: 28
                    glyph: modelData.glyph
                    label: modelData.name
                    onClicked: root.navigate(modelData.page)
                }
            }

            MaterialIconButton {
                Layout.fillWidth: true
                Layout.minimumWidth: 28
                glyph: "lock"
                label: "Lock session"
                enabled: SystemState.status.lock === "yes"
                onClicked: {
                    root.hide()
                    SystemState.lock()
                }
            }
        }

        Item {
            id: mixerClip
            Layout.fillWidth: true
            Layout.preferredHeight: (mixerView.implicitHeight + 10) * root.mixerReveal
            visible: root.mixerOpen || root.mixerReveal > 0
            clip: true

            Loader {
                id: mixerView
                width: mixerClip.width
                y: 10 - (1 - root.mixerReveal) * 8
                opacity: root.mixerReveal
                enabled: root.mixerOpen
                active: root.visible && mixerClip.visible
                sourceComponent: mixer
            }
        }
    }

    Component {
        id: mixer

        VolumeMixer {
            hasOutput: root.hasOutput
            maxAppListHeight: Math.max(60, Math.min(210, (root.parent?.height ?? 600) - 240))
        }
    }

    component RateValue: RowLayout {
        required property string glyph
        required property real rate

        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: 2

        MaterialIcon {
            glyph: parent.glyph
            size: 16
            tint: Theme.primary
        }

        PanelLabel {
            Layout.fillWidth: true
            text: root.rateLabel(parent.rate)
            font.pixelSize: 13
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
    }
}
