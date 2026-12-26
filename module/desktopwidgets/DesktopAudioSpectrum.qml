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

    onActiveChanged: {
        if (!active) {
            samples = []
            frameTimeout.stop()
        }
    }

    Timer {
        id: frameTimeout
        interval: 1000
        onTriggered: root.samples = []
    }

    Process {
        command: ["bash", "-c",
            'command -v cava >/dev/null 2>&1 || exit 0; exec cava -p <(sed -e "s/^bars = .*/bars = $2/" -e "s/^framerate = .*/framerate = 45/" "$1")',
            "desktop-audio", Quickshell.shellPath("scripts/dashboard-cava.conf"), String(root.sourceBarCount)]
        running: root.active

        stdout: SplitParser {
            onRead: line => {
                if (!root.active)
                    return
                const values = line.trim().split(";").filter(value => value !== "").map(Number)
                if (values.length !== root.sourceBarCount || values.some(value => !Number.isFinite(value)))
                    return
                root.samples = values
                frameTimeout.restart()
            }
        }

        stderr: SplitParser { onRead: line => console.warn("Desktop audio bars:", line) }
        onExited: {
            root.samples = []
            frameTimeout.stop()
        }
    }
}
