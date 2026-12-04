pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../../core"
import "../../core/GpuMetrics.js" as GpuMetrics
import "../../ui"

GridLayout {
    id: root

    required property bool active
    property var readings: ({})
    property real previousCpuTotal: -1
    property real previousCpuIdle: -1
    property var gpuDevices: []
    readonly property var gpu: gpuDevices.find(device => device.key === Preferences.performanceGpu)
        ?? gpuDevices[0] ?? ({})

    columns: width >= 610 ? 5 : 2
    columnSpacing: 10
    rowSpacing: 10

    function readMetrics(text) {
        const next = {}
        for (const line of text.split("\n")) {
            const split = line.indexOf("=")
            if (split <= 0)
                continue
            const key = line.slice(0, split)
            const value = line.slice(split + 1)
            if (key === "gpuSnapshot" || key === "gpuDevice")
                continue
            const number = GpuMetrics.metric(value)
            if (number !== undefined)
                next[key] = number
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
        gpuDevices = GpuMetrics.read(text)
    }

    function temperature(value) {
        return Number.isFinite(value) ? value + " °C" : "Temp unavailable"
    }

    function capacity(used, total) {
        if (!Number.isFinite(used) || !Number.isFinite(total) || total <= 0)
            return "Capacity unavailable"
        return (used / 1048576).toFixed(1) + " / " + (total / 1048576).toFixed(1) + " GiB"
    }

    function gpuCapacity(used, total) {
        if (!Number.isFinite(used) || !(total > 0))
            return "Capacity unavailable"
        return (used / 1073741824).toFixed(2) + " / " + (total / 1073741824).toFixed(2) + " GiB"
    }

    Timer {
        interval: Preferences.performanceIntervalMs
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
            if (root.active && code === 0 && status === 0)
                root.readMetrics(report.text)
        }
    }

    PanelLabel {
        Layout.columnSpan: root.columns
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: root.gpuDevices.length > 0
        elide: Text.ElideRight
        text: [root.gpu.name, root.gpu.id, root.gpu.source].filter(Boolean).join(" · ")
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
        usage: root.gpu.usage ?? -1
        showLatestUsage: true
        detail: root.temperature(root.gpu.temp)
    }

    MetricCard {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        title: root.gpu.memoryTitle ?? "VRAM"
        usage: root.gpu.memoryTotal > 0 && Number.isFinite(root.gpu.memoryUsed)
            ? 100 * root.gpu.memoryUsed / root.gpu.memoryTotal : -1
        showLatestUsage: true
        detail: root.gpuCapacity(root.gpu.memoryUsed, root.gpu.memoryTotal)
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
