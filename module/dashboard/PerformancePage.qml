pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../../core"

GridLayout {
    id: root

    required property bool active
    property var readings: ({})
    property real previousCpuTotal: -1
    property real previousCpuIdle: -1

    columns: width >= 500 ? 4 : 2
    columnSpacing: 10
    rowSpacing: 10

    function readMetrics(text) {
        const next = {}
        for (const line of text.split("\n")) {
            const split = line.indexOf("=")
            if (split <= 0)
                continue
            const value = Number(line.slice(split + 1))
            if (Number.isFinite(value))
                next[line.slice(0, split)] = value
        }

        const total = next.cpuTotal - previousCpuTotal
        const idle = next.cpuIdle - previousCpuIdle
        if (previousCpuTotal >= 0 && total > 0 && idle >= 0)
            next.cpuUsage = 100 * (1 - idle / total)
        if (Number.isFinite(next.cpuTotal) && Number.isFinite(next.cpuIdle)) {
            previousCpuTotal = next.cpuTotal
            previousCpuIdle = next.cpuIdle
        }
        if (next.ramTotal > 0 && Number.isFinite(next.ramUsed))
            next.ramUsage = next.ramUsed / next.ramTotal * 100
        readings = next
    }

    function temperature(value) {
        return Number.isFinite(value) ? value + " °C" : "Temp unavailable"
    }

    function capacity(used, total) {
        if (!Number.isFinite(used) || !Number.isFinite(total) || total <= 0)
            return "Capacity unavailable"
        return (used / 1048576).toFixed(1) + " / " + (total / 1048576).toFixed(1) + " GiB"
    }

    Timer {
        interval: 1100
        repeat: true
        triggeredOnStart: true
        running: root.active
        onTriggered: if (!sample.running) sample.running = true
    }

    Process {
        id: sample
        command: ["bash", Quickshell.shellPath("scripts/dashboard-metrics"), "performance"]
        stdout: StdioCollector { id: report }
        onExited: (code, status) => {
            if (code === 0 && status === 0)
                root.readMetrics(report.text)
        }
    }

    MetricCard {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        title: "CPU"
        usage: root.readings.cpuUsage ?? -1
        detail: root.temperature(root.readings.cpuTemp)
    }

    MetricCard {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        title: "GPU"
        usage: root.readings.gpuUsage ?? -1
        detail: root.temperature(root.readings.gpuTemp)
    }

    MetricCard {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        title: "RAM"
        usage: root.readings.ramUsage ?? -1
        detail: root.capacity(root.readings.ramUsed, root.readings.ramTotal)
    }

    MetricCard {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        title: "Storage /"
        usage: root.readings.diskUsage ?? -1
        detail: root.capacity(root.readings.diskUsed, root.readings.diskTotal)
    }
}
