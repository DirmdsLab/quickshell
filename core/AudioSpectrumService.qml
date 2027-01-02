pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root
    visible: false
    property var desktopConsumers: []
    property var mediaConsumers: []
    readonly property bool desktopNeeded: desktopConsumers.length > 0
    readonly property bool mediaNeeded: mediaConsumers.length > 0
    readonly property int desiredBars: desktopNeeded ? 64 : mediaNeeded ? 32 : 0
    property int currentBars: 0
    property real nextMediaTime: 0
    property real lastNonzeroTime: 0
    property real lastEmitTime: 0
    signal desktopFrame(var values)
    signal mediaFrame(var values)

    function setDemand(consumer, desktop, enabled) {
        const old = desktop ? desktopConsumers : mediaConsumers
        if (old.includes(consumer) === enabled)
            return
        const next = enabled ? [...old, consumer] : old.filter(item => item !== consumer)
        if (desktop)
            desktopConsumers = next
        else
            mediaConsumers = next
    }

    onDesiredBarsChanged: {
        if (desiredBars === 0) {
            reconfigure.stop()
            retry.stop()
            if (capture.running)
                capture.running = false
            currentBars = 0
        } else {
            // Keep the 64-band stream while Media remains open after Desktop
            // disappears, avoiding stop/start when a panel briefly obscures it.
            if (desiredBars === 64 || currentBars === 0 || !capture.running)
                reconfigure.restart()
            else if (currentBars === 64 && desiredBars === 32)
                reconfigure.restart()
        }
    }

    function startCapture() {
        if (!desiredBars || capture.running)
            return
        currentBars = desiredBars
        nextMediaTime = 0
        lastNonzeroTime = 0
        lastEmitTime = 0
        capture.command = ["bash", "-c",
            'command -v cava >/dev/null 2>&1 || exit 127; exec cava -p <(sed -e "s/^bars = .*/bars = $2/" -e "s/^framerate = .*/framerate = $3/" "$1")',
            "shared-audio", Quickshell.shellPath("scripts/dashboard-cava.conf"),
            String(currentBars), currentBars === 64 ? "60" : "28"]
        capture.running = true
    }

    function acceptLine(line) {
        const values = line.trim().split(";").filter(value => value !== "").map(Number)
        if (values.length !== currentBars || values.some(value => !Number.isFinite(value)))
            return
        const now = Date.now()
        if (values.some(value => value !== 0))
            lastNonzeroTime = now
        // Once the existing smoothing has settled at silence, only emit
        // occasional zero heartbeats. Keep CAVA awake for instant attack.
        if (now - lastNonzeroTime > 900 && now - lastEmitTime < 250)
            return
        lastEmitTime = now
        if (desktopNeeded && currentBars === 64)
            desktopFrame(values)
        if (mediaNeeded && (currentBars === 32 || now >= nextMediaTime)) {
            // Maintain an average 28Hz rate even when 60Hz samples arrive
            // every 16-17ms. A long idle gap never accumulates a backlog.
            nextMediaTime = !nextMediaTime || now - nextMediaTime > 1000 / 28
                ? now + 1000 / 28 : nextMediaTime + 1000 / 28
            mediaFrame(currentBars === 32 ? values : Array.from({ length: 32 }, (_, index) =>
                Math.max(values[index * 2], values[index * 2 + 1])))
        }
    }

    Timer {
        id: reconfigure
        interval: root.currentBars === 64 && root.desiredBars === 32 ? 1200 : 0
        onTriggered: {
            if (!root.desiredBars)
                return
            if (capture.running) {
                if (root.currentBars !== root.desiredBars)
                    capture.running = false
            } else {
                root.startCapture()
            }
        }
    }

    Timer {
        id: retry
        interval: 1500
        onTriggered: root.startCapture()
    }

    Process {
        id: capture
        stdout: SplitParser { onRead: line => root.acceptLine(line) }
        stderr: SplitParser { onRead: line => console.warn("Shared audio spectrum:", line) }
        onExited: (code, status) => {
            const oldBars = root.currentBars
            root.currentBars = 0
            if (!root.desiredBars)
                return
            if (oldBars !== root.desiredBars)
                Qt.callLater(root.startCapture)
            else if (code !== 127)
                retry.restart()
        }
    }
}
