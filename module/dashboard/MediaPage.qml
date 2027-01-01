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
    signal lyricsRequested(string selectedSource, string currentSource)
    property bool lyricsView: false
    property bool compactDashboard: false
    property int sourcePage: 0
    readonly property int sourcesPerPage: 4
    readonly property int sourcePageCount: Math.max(1, Math.ceil(sources.length / sourcesPerPage))
    onSourcePageCountChanged: sourcePage = Math.max(0, Math.min(sourcePage, sourcePageCount - 1))
    onSourcesOpenChanged: {
        if (sourcesOpen && compactDashboard) {
            const selected = sources.findIndex(entry => entry.busName === sourceId)
            sourcePage = Math.max(0, Math.floor(selected / sourcesPerPage))
        }
    }
    property real maximumPreviewSize: 360
    property real lyricsDuration: 0
    property bool sourcesOpen: false
    property string autoSourceId: ""
    property var previousPlaying: []
    readonly property bool wide: !lyricsView && width >= 515
    readonly property url defaultCover: Qt.resolvedUrl("../../Icon/UwU/bongocat.gif")
    readonly property bool useDefaultCover: Preferences.spectrumArtworkMode === "default"
    readonly property url coverSource: Preferences.spectrumArtworkMode === "custom" && Preferences.spectrumArtwork
        ? Preferences.spectrumArtwork
        : useDefaultCover ? defaultCover : player?.trackArtUrl || ""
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
    readonly property bool firefox: !!player && /firefox|librewolf|waterfox|floorp|org\.mozilla/.test(
        [player.dbusName, player.desktopEntry, player.identity].join(" ").toLowerCase())
    readonly property real nativeDuration: player?.lengthSupported && Number.isFinite(player.length)
        ? Math.max(0, player.length) : 0
    readonly property real reportedDuration: firefox ? firefoxClock.confirmedDuration : nativeDuration
    readonly property real duration: firefox ? firefoxClock.duration : nativeDuration
    readonly property bool positionAvailable: firefox ? firefoxClock.hasPosition : !!player?.positionSupported
    readonly property bool canScrub: reportedDuration > 0 && !!player?.canSeek && !!player?.positionSupported
        && positionAvailable
    readonly property bool canPlayOrPause: !!player && (player.isPlaying ? player.canPause : player.canPlay)
    property real elapsed: 0
    property real pendingSeek: -1
    property string seekSource: ""
    property var seekTrack: null
    readonly property bool outputUnmuted: !SystemState.muted && (!SystemState.sink || SystemState.volume > 0)
    readonly property bool showSpectrum: root.active && outputUnmuted && spectrumFrames.running
    property bool soundDetected: false
    readonly property bool coverAnimating: root.active && outputUnmuted && (soundDetected || !!player?.isPlaying)
    property var bands: []

    columns: wide ? 2 : 1
    columnSpacing: 18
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
        elapsed = firefox ? Math.max(0, firefoxClock.position()) : player?.positionSupported && Number.isFinite(player.position)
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
            if (firefox)
                firefoxClock.syncSeek(position)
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

    function cycleLoop() {
        if (player?.canControl && player.loopSupported) {
            player.loopState = player.loopState === MprisLoopState.None ? MprisLoopState.Playlist
                : player.loopState === MprisLoopState.Playlist ? MprisLoopState.Track : MprisLoopState.None
        }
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
        function onPositionChanged() {
            if (root.firefox)
                Qt.callLater(firefoxClock.probe)
            root.updatePosition()
        }
        function onPlaybackStateChanged() { root.updatePosition() }
    }

    onActiveChanged: {
        if (active) {
            updatePosition()
        } else {
            sourcesOpen = false
            cancelSeek()
            resetSpectrum()
        }
    }

    function resetSpectrum() {
        bands = []
        spectrumFrames.stop()
    }

    FirefoxTimeline {
        id: firefoxClock
        active: root.active && root.firefox
        player: root.firefox ? root.player : null
        nativeDuration: root.firefox ? root.nativeDuration : 0
        lyricsDuration: root.lyricsDuration
        onBasePositionChanged: if (root.firefox) Qt.callLater(root.updatePosition)
    }

    Timer {
        interval: root.lyricsView ? 100 : 250
        running: root.active && !!root.player?.isPlaying
        repeat: true
        triggeredOnStart: true
        onTriggered: root.updatePosition()
    }

    Timer { id: spectrumFrames; interval: 1000 }
    Timer { id: seekDelay; interval: 85; onTriggered: root.commitSeek() }

    PwNodePeakMonitor {
        id: outputMeter
        node: SystemState.sink
        enabled: root.active && root.outputUnmuted && !!node && (albumArt.gif || coverPlaceholder.visible)
        readonly property bool hasSignal: enabled && peak > 0.02

        onHasSignalChanged: if (hasSignal) root.soundDetected = true
        onEnabledChanged: if (!enabled) root.soundDetected = false
        onNodeChanged: root.soundDetected = false
    }

    Timer {
        interval: 250
        running: outputMeter.enabled && root.soundDetected && !outputMeter.hasSignal
        onTriggered: root.soundDetected = false
    }

    Process {
        id: spectrum
        command: ["bash", "-c", 'command -v cava >/dev/null 2>&1 || exit 0; exec cava -p "$1"',
            "dashboard-audio", Quickshell.shellPath("scripts/dashboard-cava.conf")]
        running: root.active && (!root.lyricsView || Preferences.lyricsVisualizer)
        stdout: SplitParser {
            onRead: line => {
                if (!root.active)
                    return
                const values = line.trim().split(";").filter(value => value !== "").map(Number)
                if (values.length !== 32 || values.some(value => !Number.isFinite(value)))
                    return
                root.bands = values
                spectrumFrames.restart()
            }
        }
        stderr: SplitParser { onRead: line => console.warn("Dashboard audio:", line) }
        onExited: root.resetSpectrum()
    }

    Item {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredWidth: 180
        Layout.preferredHeight: root.lyricsView ? Math.max(1, Math.min(root.width, root.maximumPreviewSize))
            : root.wide ? (root.compactDashboard ? 260 : 230) : 166

        Item {
            id: disc
            visible: !root.compactDashboard || !root.sourcesOpen
            width: Math.max(1, Math.min(parent.width, parent.height, root.lyricsView ? root.maximumPreviewSize : 184))
            height: width
            anchors.centerIn: parent

            Repeater {
                model: root.lyricsView ? 0 : 32

                Item {
                    id: barSlot
                    required property int index
                    anchors.fill: parent
                    rotation: index * 360 / 32
                    readonly property real value: root.showSpectrum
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
                width: parent.width * (root.lyricsView ? 1 : 0.69)
                height: width
                radius: width / 2
                color: root.lyricsView ? "transparent" : Theme.secondaryContainer

                AnimatedImage {
                    id: coverPlaceholder
                    anchors.centerIn: parent
                    width: parent.width * 0.8
                    height: parent.height * 0.8
                    visible: albumArt.status !== Image.Ready && playerIcon.status !== Image.Ready
                    source: root.defaultCover
                    fillMode: Image.PreserveAspectFit
                    paused: !root.coverAnimating
                }

                Image {
                    id: playerIcon
                    anchors.centerIn: parent
                    width: root.lyricsView ? Math.min(88, parent.width * 0.35) : parent.width * 0.52
                    height: width
                    source: albumArt.status !== Image.Ready ? root.resolvePlayerIcon() : ""
                    sourceSize: Qt.size(128, 128)
                    fillMode: Image.PreserveAspectFit
                }

                Rectangle {
                    id: coverMask
                    anchors.fill: parent
                    radius: root.lyricsView ? Math.min(24, width / 2) : width / 2
                    visible: false
                    layer.enabled: true
                }

                MediaArtwork {
                    id: albumArt
                    anchors.fill: parent
                    anchors.margins: root.useDefaultCover && !root.lyricsView ? parent.width * 0.1 : 0
                    source: root.coverSource
                    playbackRequested: root.coverAnimating
                    fitInside: root.lyricsView || root.useDefaultCover
                    layer.enabled: !root.useDefaultCover && (!root.lyricsView || fillsCanvas)
                    layer.effect: MultiEffect {
                        maskEnabled: true
                        maskSource: coverMask
                    }
                }
            }
        }
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 8
            visible: root.compactDashboard && root.sourcesOpen
            spacing: 4

            PanelLabel {
                Layout.fillWidth: true
                text: "Media sources"
                horizontalAlignment: Text.AlignHCenter
                font.weight: Font.DemiBold
            }

            Repeater {
                model: root.compactDashboard && root.sourcesOpen
                    ? root.sources.slice(root.sourcePage * root.sourcesPerPage,
                        (root.sourcePage + 1) * root.sourcesPerPage) : []

                ActionButton {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    Layout.minimumHeight: 32
                    Layout.preferredHeight: 32
                    Layout.maximumHeight: 32
                    flat: true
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
                text: "No media sources detected."
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                muted: true
            }

            Item { Layout.fillHeight: true }

            DashboardPager {
                Layout.fillWidth: true
                visible: root.sourcePageCount > 1
                pageIndex: root.sourcePage
                pageCount: root.sourcePageCount
                onPageRequested: index => { root.sourcePage = index }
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
            spacing: 6

            MaterialIconButton {
                glyph: "repeat"
                label: root.player?.loopState === MprisLoopState.Track ? "Repeat track"
                    : root.player?.loopState === MprisLoopState.Playlist ? "Repeat playlist" : "Repeat off"
                enabled: !!root.player?.canControl && !!root.player?.loopSupported
                selected: enabled && root.player.loopState !== MprisLoopState.None
                onClicked: root.cycleLoop()
            }

            MaterialIconButton {
                glyph: "previous"
                label: "Previous track"
                enabled: !!root.player && root.player.canGoPrevious
                onClicked: root.player.previous()
            }

            MaterialIconButton {
                glyph: root.player?.isPlaying ? "pause" : "play"
                label: root.player?.isPlaying ? "Pause" : "Play"
                tonal: true
                selected: true
                enabled: root.canPlayOrPause
                onClicked: {
                    if (root.player.isPlaying)
                        root.player.pause()
                    else
                        root.player.play()
                }
            }

            MaterialIconButton {
                glyph: "next"
                label: "Next track"
                enabled: !!root.player && root.player.canGoNext
                onClicked: root.player.next()
            }

            MaterialIconButton {
                glyph: "shuffle"
                label: "Shuffle"
                enabled: !!root.player?.canControl && !!root.player?.shuffleSupported
                selected: !!root.player?.shuffle
                onClicked: root.player.shuffle = !root.player.shuffle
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
                text: root.positionAvailable
                    ? root.timeLabel(root.duration > 0 ? seek.value : root.elapsed) : "—"
                color: Theme.surfaceVariantText
                font.pixelSize: 11
            }

            Text {
                text: root.duration > 0 ? (root.reportedDuration > 0 ? "" : "≈") + root.timeLabel(root.duration) : "—"
                color: Theme.surfaceVariantText
                font.pixelSize: 11
            }
        }
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            Layout.fillWidth: true
            Layout.maximumWidth: 260
            spacing: 7

            ActionButton {
                id: sourceButton
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                implicitHeight: 32
                topPadding: 4
                bottomPadding: 4
                Accessible.name: "Media source"
                Accessible.description: root.sourceLabel
                selected: root.sourcesOpen
                text: root.sourceLabel
                onClicked: root.sourcesOpen = !root.sourcesOpen
            }

            MaterialIconButton {
                id: lyricsButton
                visible: !root.lyricsView && Preferences.lyricsOverlayEnabled
                implicitWidth: 34
                implicitHeight: 32
                glyph: "lyrics"
                label: "Open Lyrics"
                tonal: true
                ToolTip.text: "Open Lyrics"
                ToolTip.delay: 600
                ToolTip.visible: lyricsButton.visible && lyricsButton.hovered
                onClicked: root.lyricsRequested(root.sourceId, root.player?.dbusName || "")
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            visible: root.sourcesOpen && !root.compactDashboard
            spacing: 3

            Repeater {
                model: root.sources

                ActionButton {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    Layout.preferredHeight: 32
                    flat: true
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
                text: "No media sources detected."
            }
        }

    }

}
