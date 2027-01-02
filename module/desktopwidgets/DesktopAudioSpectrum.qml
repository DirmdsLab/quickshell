pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../core"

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

        const result = new Array(barCount)
        for (let index = 0; index < barCount; index++) {
            const start = Math.floor(index * sourceBarCount / barCount)
            const end = Math.floor((index + 1) * sourceBarCount / barCount)
            let peak = 0
            for (let sample = start; sample < end; sample++)
                peak = Math.max(peak, samples[sample])
            result[index] = Math.max(0, Math.min(100, peak)) / 100
        }
        return result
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
        const next = values.map((value, index) => {
            const previous = samples[index] ?? 0
            const result = previous + (value - previous) * (value > previous ? rise : fall)
            return value === 0 && result < 0.001 ? 0 : result
        })
        if (samples.length !== next.length || next.some((value, index) => value !== samples[index]))
            samples = next
        frameTimeout.restart()
    }

    onActiveChanged: {
        AudioSpectrumService.setDemand(root, true, active)
        if (!active)
            resetSamples()
    }
    Component.onCompleted: AudioSpectrumService.setDemand(root, true, active)
    Component.onDestruction: AudioSpectrumService.setDemand(root, true, false)

    Timer {
        id: frameTimeout
        interval: 1000
        onTriggered: root.resetSamples()
    }

    Connections {
        target: AudioSpectrumService
        enabled: root.active
        function onDesktopFrame(values) { root.acceptFrame(values) }
    }
}
