pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import "../../core"
import "../../ui"

GridLayout {
    id: root

    required property bool active
    required property string sourceId
    signal sourceRequested(string busName)
    property bool sourcesOpen: false
    property string autoSourceId: ""
    property var previousPlaying: []
    readonly property bool wide: width >= 515
    readonly property bool hasArtwork: !!Preferences.mediaArtwork
    readonly property url coverSource: Preferences.spectrumArtworkMode === "custom" && Preferences.spectrumArtwork
        ? Preferences.spectrumArtwork : player?.trackArtUrl || ""
    readonly property var players: {
        const connected = Mpris.players.values
        const result = []
        for (let index = 0; index < connected.length; index++) {
            const candidate = connected[index]
            if (candidate)
                result.push(candidate)
        }
        return result
    }
    readonly property var playingSources: players.filter(candidate => candidate.isPlaying).map(candidate => candidate.dbusName)
    readonly property var sources: {
        const result = [{ label: "Automatic", busName: "" }]
        const usedNames = new Map()
        for (const candidate of players) {
            const label = playerName(candidate)
            const count = (usedNames.get(label) || 0) + 1
            usedNames.set(label, count)
            result.push({
                label: count > 1 ? label + " · " + count : label,
                busName: candidate.dbusName
            })
        }
        return result
    }
    readonly property var player: players.find(candidate => candidate.dbusName === sourceId)
        || players.find(candidate => candidate.dbusName === autoSourceId)
        || players.find(candidate => candidate.isPlaying) || players[0] || null
    readonly property string sourceLabel: !player ? "Choose source" : sourceId
        ? (sources.find(entry => entry.busName === sourceId)?.label || playerName(player))
        : "Automatic · " + playerName(player)
    readonly property real duration: player?.lengthSupported && Number.isFinite(player.length)
        ? Math.max(0, player.length) : 0
    readonly property bool canScrub: duration > 0 && !!player?.canSeek && !!player?.positionSupported
    readonly property bool canPlayOrPause: !!player && (player.isPlaying ? player.canPause : player.canPlay)
    readonly property bool outputStreamActive: {
        for (const group of outputLinks.linkGroups) {
            if (group?.state === PwLinkState.Active && group.source?.isStream && group.source.audio)
                return true
        }
        return false
    }
    readonly property bool audible: root.active && !SystemState.muted && (!SystemState.sink || SystemState.volume > 0)
        && (spectrumReady ? audioHold.running
            : SystemState.sink && Pipewire.ready ? outputStreamActive : playingSources.length > 0)
    property real elapsed: 0
    property real pendingSeek: -1
    property string seekSource: ""
    property var seekTrack: null
    readonly property bool spectrumReady: spectrumFrames.running
    property var bands: []

    columns: wide ? (hasArtwork ? 3 : 2) : 1
    columnSpacing: 12
    rowSpacing: 12

    function playerName(candidate) {
        return candidate.identity || candidate.desktopEntry
            || candidate.dbusName.replace(/^org\.mpris\.MediaPlayer2\./, "")
    }

    function resolvePlayerIcon() {
        if (!player)
            return ""
        const id = player.desktopEntry || player.dbusName.split(".")[3]
        if (!id)
            return ""
        const icon = DesktopEntries.heuristicLookup(id)?.icon || id
        return icon.startsWith("/") ? Qt.resolvedUrl(icon) : Quickshell.iconPath(icon, true)
    }

    function updatePosition() {
        elapsed = player?.positionSupported && Number.isFinite(player.position)
            ? Math.max(0, player.position) : 0
    }

    function updateSourceList() {
        const newSource = playingSources.find(busName => !previousPlaying.includes(busName))
        if (newSource)
            autoSourceId = newSource
        else if (!players.some(candidate => candidate.dbusName === autoSourceId))
            autoSourceId = playingSources[0] || players[0]?.dbusName || ""

        previousPlaying = playingSources
        if (sourceId && !players.some(candidate => candidate.dbusName === sourceId))
            sourceRequested("")
    }

    function cancelSeek() {
        seekDelay.stop()
        pendingSeek = -1
    }

    function stageSeek(value) {
        if (!canScrub)
            return
        if (!seek.pressed) {
            seekSource = player.dbusName
            seekTrack = player.uniqueId
        }
        if (player.dbusName !== seekSource || player.uniqueId !== seekTrack)
            return
        pendingSeek = value
        if (!seek.pressed)
            seekDelay.restart()
    }

    function commitSeek() {
        if (!seek.pressed && pendingSeek >= 0 && canScrub
            && player.dbusName === seekSource && player.uniqueId === seekTrack) {
            const position = Math.max(0, Math.min(duration, pendingSeek))
            player.position = position
            elapsed = position
        }
        cancelSeek()
    }

    function timeLabel(seconds) {
        const value = Math.max(0, Math.floor(seconds))
        const minutes = Math.floor(value / 60)
        const hours = Math.floor(minutes / 60)
        const displayMinutes = hours ? hours + ":" + String(minutes % 60).padStart(2, "0") : minutes
        return displayMinutes + ":" + String(value % 60).padStart(2, "0")
    }

    onPlayersChanged: Qt.callLater(root.updateSourceList)
    onPlayingSourcesChanged: Qt.callLater(root.updateSourceList)
    Component.onCompleted: Qt.callLater(root.updateSourceList)

    onPlayerChanged: {
        cancelSeek()
        updatePosition()
    }

    Connections {
        target: root.player
        function onPostTrackChanged() {
            root.cancelSeek()
            root.updatePosition()
        }
        function onPositionChanged() { root.updatePosition() }
        function onPlaybackStateChanged() { root.updatePosition() }
    }

    onActiveChanged: {
        if (!active) {
            sourcesOpen = false
            cancelSeek()
            resetSpectrum()
        }
    }

    function resetSpectrum() {
        bands = []
        spectrumFrames.stop()
        audioHold.stop()
    }

    Timer {
        interval: 250
        running: root.active && !!root.player?.isPlaying
        repeat: true
        triggeredOnStart: true
        onTriggered: root.updatePosition()
    }

    Timer { id: audioHold; interval: 350 }
    Timer { id: spectrumFrames; interval: 1000 }
    Timer { id: seekDelay; interval: 85; onTriggered: root.commitSeek() }

    PwNodeLinkTracker {
        id: outputLinks
        node: root.active ? SystemState.sink : null
    }

    PwObjectTracker {
        objects: outputLinks.linkGroups
    }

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
                root.bands = values
                if (values.some(value => value > 0))
                    audioHold.restart()
                spectrumFrames.restart()
            }
        }
        stderr: SplitParser { onRead: line => console.warn("Dashboard audio:", line) }
        onExited: root.resetSpectrum()
    }

    RowLayout {
        Layout.columnSpan: root.columns
        Layout.fillWidth: true
        spacing: 8

        PanelLabel { text: "Source" }

        ActionButton {
            id: sourceButton
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Accessible.name: "Media source"
            Accessible.description: root.sourceLabel
            selected: root.sourcesOpen
            text: root.sourceLabel + (root.sourcesOpen ? "  ▴" : "  ▾")
            onClicked: root.sourcesOpen = !root.sourcesOpen
        }
    }

    ColumnLayout {
        Layout.columnSpan: root.columns
        Layout.fillWidth: true
        visible: root.sourcesOpen
        spacing: 4

        Repeater {
            model: root.sources

            ActionButton {
                required property var modelData
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.preferredHeight: 34
                text: modelData.label
                selected: root.sourceId === modelData.busName
                onClicked: {
                    root.sourceRequested(modelData.busName)
                    root.sourcesOpen = false
                    sourceButton.forceActiveFocus(Qt.OtherFocusReason)
                }
            }
        }

        PanelLabel {
            Layout.fillWidth: true
            visible: root.players.length === 0
            wrapMode: Text.WordWrap
            muted: true
            text: "No media sources detected. Start playback in an app with MPRIS support."
        }
    }

    Item {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredWidth: 180
        Layout.preferredHeight: root.wide ? 218 : 166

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
                    visible: albumArt.status !== Image.Ready && playerIcon.status !== Image.Ready
                    text: "♫"
                    color: Theme.secondaryContainerText
                    font.pixelSize: 35
                }

                Image {
                    id: playerIcon
                    anchors.centerIn: parent
                    width: parent.width * 0.52
                    height: width
                    source: albumArt.status !== Image.Ready ? root.resolvePlayerIcon() : ""
                    sourceSize: Qt.size(128, 128)
                    fillMode: Image.PreserveAspectFit
                }

                Rectangle {
                    id: coverMask
                    anchors.fill: parent
                    radius: width / 2
                    visible: false
                    layer.enabled: true
                }

                MediaArtwork {
                    id: albumArt
                    anchors.fill: parent
                    source: root.coverSource
                    animate: root.audible
                    decodeSize: Qt.size(280, 280)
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
                enabled: root.canPlayOrPause
                onClicked: {
                    if (root.player.isPlaying)
                        root.player.pause()
                    else
                        root.player.play()
                }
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
            enabled: root.canScrub
            onMoved: root.stageSeek(value)
            onPressedChanged: {
                if (pressed) {
                    root.cancelSeek()
                    root.seekSource = root.player?.dbusName || ""
                    root.seekTrack = root.player?.uniqueId ?? null
                } else if (root.pendingSeek >= 0) {
                    seekDelay.restart()
                }
            }

            Binding {
                target: seek
                property: "value"
                value: Math.min(root.duration, root.pendingSeek >= 0 ? root.pendingSeek : root.elapsed)
                when: !seek.pressed
                restoreMode: Binding.RestoreNone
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
                text: root.player && root.player.positionSupported
                    ? root.timeLabel(root.duration > 0 ? seek.value : root.elapsed) : "—"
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
        Layout.preferredHeight: root.wide ? 218 : 152

        MediaArtwork {
            anchors.fill: parent
            anchors.margins: 5
            source: Preferences.mediaArtwork
            animate: root.audible
        }
    }
}
