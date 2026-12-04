pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "FirefoxMedia.js" as FirefoxMedia

Scope {
    id: root

    required property bool active
    required property var player
    required property real nativeDuration
    required property real lyricsDuration
    readonly property string service: player?.dbusName || ""
    readonly property string title: player?.trackTitle || ""
    readonly property bool playing: !!player?.isPlaying
    readonly property string trackKey: title ? JSON.stringify([service, player?.uniqueId, title]) : ""
    readonly property real reportedDuration: FirefoxMedia.freshDuration(nativeDuration, previousDuration) ? nativeDuration : 0
    readonly property real confirmedDuration: sampledDuration || reportedDuration
    readonly property real duration: confirmedDuration || FirefoxMedia.duration(lyricsDuration)
    readonly property bool hasPosition: basePosition >= 0 && !!trackKey && trackKey === currentTrack
    property real previousDuration: 0
    property real rememberedDuration: 0
    property real sampledDuration: 0
    property real basePosition: -1
    property double baseTime: 0
    property bool advancing: false
    property real rate: 1
    property real lastSample: -1
    property bool waitingForTrackPosition: false
    property string currentTrack: ""
    property string currentService: ""
    property string requestedTrack: ""
    property double ignoreSamplesUntil: 0

    function position() {
        return hasPosition ? basePosition + (advancing ? Math.max(0, Date.now() - baseTime) / 1000 * rate : 0) : -1
    }

    function anchor(seconds) {
        basePosition = seconds
        baseTime = Date.now()
        advancing = playing
        rate = player?.rate > 0 ? player.rate : 1
    }

    function beginTrack() {
        if (currentTrack !== trackKey) {
            const samePlayer = !!currentTrack && service === currentService
            previousDuration = samePlayer ? rememberedDuration : 0
            currentTrack = trackKey
            currentService = service
            sampledDuration = 0
            lastSample = -1
            ignoreSamplesUntil = 0
            waitingForTrackPosition = samePlayer
            rememberedDuration = reportedDuration
            const rawTime = player?.positionSupported ? player.position : -1
            if (!title)
                anchor(-1)
            else if (!samePlayer && FirefoxMedia.validPosition(rawTime, confirmedDuration))
                anchor(rawTime)
            else
                anchor(0)
        }
        probe()
    }

    function probe() {
        if (!active || !trackKey || probeProcess.running)
            return
        requestedTrack = trackKey
        probeProcess.exec(["busctl", "--user", "--json=short", "--timeout=2s",
            "call", service, "/org/mpris/MediaPlayer2", "org.freedesktop.DBus.Properties",
            "GetAll", "s", "org.mpris.MediaPlayer2.Player"])
    }

    function applySample(text) {
        if (!active || requestedTrack !== trackKey || currentTrack !== trackKey || Date.now() < ignoreSamplesUntil)
            return
        const sample = FirefoxMedia.readTiming(text, title)
        if (!sample)
            return

        const freshLength = FirefoxMedia.freshDuration(sample.duration, previousDuration)
        if (freshLength) {
            sampledDuration = sample.duration
            rememberedDuration = sample.duration
        }
        const seconds = sample.position
        const localTime = position()
        if (!FirefoxMedia.validPosition(seconds, confirmedDuration) || seconds === lastSample
            || (waitingForTrackPosition && !freshLength && Math.abs(seconds - localTime) > 4))
            return

        lastSample = seconds
        waitingForTrackPosition = false
        // Keep a smooth clock between Firefox's rounded position replies.
        if (!playing || localTime < 0 || Math.abs(seconds - localTime) > 1.25)
            anchor(seconds)
    }

    function syncSeek(seconds) {
        ignoreSamplesUntil = Date.now() + 600
        waitingForTrackPosition = false
        anchor(seconds)
    }

    onTrackKeyChanged: Qt.callLater(root.beginTrack)
    onActiveChanged: if (active) Qt.callLater(root.beginTrack)
    onPlayingChanged: {
        if (hasPosition)
            anchor(position())
        Qt.callLater(root.probe)
    }
    Component.onCompleted: Qt.callLater(root.beginTrack)

    Connections {
        target: root.player
        function onRateChanged() {
            if (root.hasPosition)
                root.anchor(root.position())
        }
    }

    Timer {
        interval: 1400
        running: root.active && root.playing && !!root.trackKey
        repeat: true
        onTriggered: root.probe()
    }

    Process {
        id: probeProcess
        stdout: StdioCollector { id: output }
        stderr: StdioCollector {}
        onExited: (code, status) => {
            if (code === 0 && status === 0)
                root.applySample(output.text)
            if (root.active && root.requestedTrack !== root.trackKey)
                Qt.callLater(root.probe)
        }
    }
}
