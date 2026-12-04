pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import "../../core"
import "../../ui"

GridLayout {
    id: root

    required property bool active
    readonly property bool wide: width >= 515
    readonly property bool hasArtwork: !!Preferences.mediaArtwork
    readonly property bool animatedArtwork: Preferences.mediaArtwork.toLowerCase().split(/[?#]/)[0].endsWith(".gif")
    readonly property var players: Mpris.players.values
    readonly property var player: players.find(candidate => candidate.isPlaying) || players[0] || null
    readonly property real duration: player && player.lengthSupported ? Math.max(0, player.length) : 0
    readonly property bool audible: root.active && !SystemState.muted && (!SystemState.sink || SystemState.volume > 0)
        && (spectrumReady ? audioHold.running : players.some(candidate => candidate.isPlaying))
    property real elapsed: 0
    property bool spectrumReady: false
    property var bands: []

    columns: wide ? (hasArtwork ? 3 : 2) : 1
    columnSpacing: 12
    rowSpacing: 12

    function updatePosition() {
        elapsed = player && player.positionSupported ? Math.max(0, player.position) : 0
    }

    function timeLabel(seconds) {
        const value = Math.floor(seconds)
        const minutes = Math.floor(value / 60)
        return minutes + ":" + String(value % 60).padStart(2, "0")
    }

    onPlayerChanged: updatePosition()

    onActiveChanged: {
        if (!active) {
            bands = []
            spectrumReady = false
            audioHold.stop()
        }
    }

    Timer {
        interval: 350
        running: root.active && !!root.player
        repeat: true
        triggeredOnStart: true
        onTriggered: root.updatePosition()
    }

    Timer { id: audioHold; interval: 280 }

    Process {
        id: spectrum
        command: ["bash", "-c", 'command -v cava >/dev/null 2>&1 || exit 0; exec cava -p "$1"',
            "dashboard-audio", Quickshell.shellPath("scripts/dashboard-cava.conf")]
        running: root.active
        stdout: SplitParser {
            onRead: line => {
                if (!root.active)
                    return
                const values = line.trim().split(";").filter(value => value !== "").map(Number)
                if (values.length !== 32 || values.some(value => !Number.isFinite(value)))
                    return
                root.spectrumReady = true
                root.bands = values
                if (values.some(value => value >= 3))
                    audioHold.restart()
            }
        }
        stderr: SplitParser { onRead: line => console.warn("Dashboard audio:", line) }
        onExited: {
            root.spectrumReady = false
            root.bands = []
            audioHold.stop()
        }
    }

    Item {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredWidth: 180
        Layout.preferredHeight: root.wide ? 244 : 173

        Item {
            id: disc
            width: Math.max(1, Math.min(parent.width, parent.height, 166))
            height: width
            anchors.centerIn: parent

            Repeater {
                model: 32

                Item {
                    id: barSlot
                    required property int index
                    anchors.fill: parent
                    rotation: index * 360 / 32
                    readonly property real value: root.spectrumReady && root.audible
                        ? Math.max(0, Math.min(1, (root.bands[index] || 0) / 100)) : 0

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: disc.height * 0.13 - height
                        width: Math.max(2, disc.width * 0.022)
                        height: disc.height * (0.035 + barSlot.value * 0.09)
                        radius: width / 2
                        color: barSlot.value > 0 ? Theme.primary : Theme.outlineVariant
                        Behavior on height { NumberAnimation { duration: 65 } }
                    }
                }
            }

            Rectangle {
                id: cover
                anchors.centerIn: parent
                width: parent.width * 0.69
                height: width
                radius: width / 2
                color: Theme.secondaryContainer

                Text {
                    anchors.centerIn: parent
                    visible: albumArt.status !== Image.Ready
                    text: "♫"
                    color: Theme.secondaryContainerText
                    font.pixelSize: 35
                }

                Rectangle {
                    id: coverMask
                    anchors.fill: parent
                    radius: width / 2
                    visible: false
                    layer.enabled: true
                }

                Image {
                    id: albumArt
                    anchors.fill: parent
                    source: root.player ? root.player.trackArtUrl : ""
                    sourceSize: Qt.size(280, 280)
                    asynchronous: true
                    fillMode: Image.PreserveAspectCrop
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        maskEnabled: true
                        maskSource: coverMask
                    }
                }
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredWidth: 265
        Layout.alignment: Qt.AlignVCenter
        spacing: 7

        Text {
            Layout.fillWidth: true
            text: root.player ? root.player.trackTitle || root.player.identity || "Media" : "Nothing playing"
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            color: Theme.surfaceText
            font.pixelSize: 20
            font.weight: Font.DemiBold
        }

        Text {
            Layout.fillWidth: true
            visible: !!text
            text: root.player ? [root.player.trackArtist, root.player.trackAlbum]
                .filter(value => !!value).join(" · ") : ""
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            color: Theme.surfaceVariantText
            font.pixelSize: 12
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 7

            ActionButton {
                text: "⏮"
                Accessible.name: "Previous track"
                enabled: !!root.player && root.player.canGoPrevious
                onClicked: root.player.previous()
            }

            ActionButton {
                text: root.player && root.player.isPlaying ? "Ⅱ" : "▶"
                Accessible.name: root.player && root.player.isPlaying ? "Pause" : "Play"
                selected: true
                enabled: !!root.player && root.player.canTogglePlaying
                onClicked: root.player.togglePlaying()
            }

            ActionButton {
                text: "⏭"
                Accessible.name: "Next track"
                enabled: !!root.player && root.player.canGoNext
                onClicked: root.player.next()
            }
        }

        Slider {
            id: seek
            Layout.fillWidth: true
            Accessible.name: "Track position"
            to: Math.max(1, root.duration)
            enabled: root.duration > 0 && !!root.player && root.player.canSeek && root.player.positionSupported
            onMoved: {
                root.player.position = value
                root.elapsed = value
            }

            Binding {
                target: seek
                property: "value"
                value: Math.min(root.duration, root.elapsed)
                when: !seek.pressed
            }

            background: Rectangle {
                x: seek.leftPadding
                y: seek.topPadding + (seek.availableHeight - height) / 2
                width: seek.availableWidth
                height: 5
                radius: height / 2
                color: Theme.surfaceHighest

                Rectangle {
                    width: seek.position * parent.width
                    height: parent.height
                    radius: parent.radius
                    color: Theme.primary
                }
            }

            handle: Rectangle {
                x: seek.leftPadding + seek.visualPosition * (seek.availableWidth - width)
                y: seek.topPadding + (seek.availableHeight - height) / 2
                implicitWidth: 10
                implicitHeight: 14
                radius: 4
                color: seek.enabled ? Theme.primary : Theme.outline
            }
        }

        RowLayout {
            Layout.fillWidth: true

            Text {
                Layout.fillWidth: true
                text: root.timeLabel(seek.value)
                color: Theme.surfaceVariantText
                font.pixelSize: 11
            }

            Text {
                text: root.duration > 0 ? root.timeLabel(root.duration) : "—"
                color: Theme.surfaceVariantText
                font.pixelSize: 11
            }
        }
    }

    Item {
        id: artwork
        visible: root.hasArtwork
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredWidth: 156
        Layout.preferredHeight: root.wide ? 244 : 152

        Image {
            anchors.fill: parent
            anchors.margins: 5
            source: root.hasArtwork && !root.animatedArtwork ? Preferences.mediaArtwork : ""
            fillMode: Image.PreserveAspectFit
            sourceSize: Qt.size(400, 400)
            asynchronous: true
        }

        AnimatedImage {
            anchors.fill: parent
            anchors.margins: 5
            source: root.hasArtwork && root.animatedArtwork ? Preferences.mediaArtwork : ""
            fillMode: Image.PreserveAspectFit
            sourceSize: Qt.size(400, 400)
            cache: false
            playing: root.hasArtwork && root.animatedArtwork
            paused: !root.audible
        }
    }
}
