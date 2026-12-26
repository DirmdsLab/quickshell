pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    required property bool active
    required property int barCount
    readonly property int sourceBarCount: 64
    property var samples: []
    property real lastFrameTime: 0
    readonly property var levels: {
        if (samples.length !== sourceBarCount)
            return []

        return Array.from({ length: barCount }, (_, index) => {
            const start = Math.floor(index * sourceBarCount / barCount)
            const end = Math.floor((index + 1) * sourceBarCount / barCount)
            const peak = Math.max(...samples.slice(start, end))
            return Math.max(0, Math.min(100, peak)) / 100
        })
    }

    function resetSamples() {
        samples = []
        lastFrameTime = 0
        frameTimeout.stop()
    }

    function acceptFrame(values) {
        const now = Date.now()
        const elapsed = lastFrameTime ? Math.max(1, Math.min(100, now - lastFrameTime)) : 1000 / 60
        lastFrameTime = now
        // Follow rising peaks quickly and let the bars fall more gradually.
        const rise = 1 - Math.exp(-elapsed / 30)
        const fall = 1 - Math.exp(-elapsed / 90)
        samples = values.map((value, index) => {
            const previous = samples[index] ?? 0
            return previous + (value - previous) * (value > previous ? rise : fall)
        })
        frameTimeout.restart()
    }

    onActiveChanged: {
        if (!active)
            resetSamples()
    }

    Timer {
        id: frameTimeout
        interval: 1000
        onTriggered: root.resetSamples()
    }

    Process {
        command: ["bash", "-c",
            'command -v cava >/dev/null 2>&1 || exit 0; exec cava -p <(sed -e "s/^bars = .*/bars = $2/" -e "s/^framerate = .*/framerate = 60/" "$1")',
            "desktop-audio", Quickshell.shellPath("scripts/dashboard-cava.conf"), String(root.sourceBarCount)]
        running: root.active

        stdout: SplitParser {
            onRead: line => {
                if (!root.active)
                    return
                const values = line.trim().split(";").filter(value => value !== "").map(Number)
                if (values.length !== root.sourceBarCount || values.some(value => !Number.isFinite(value)))
                    return
                root.acceptFrame(values)
            }
        }

        stderr: SplitParser { onRead: line => console.warn("Desktop audio bars:", line) }
        onExited: root.resetSamples()
    }
}
