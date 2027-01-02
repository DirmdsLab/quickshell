pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "GpuMetrics.js" as GpuMetrics

Item {
    id: root

    visible: false
    property var consumers: []
    readonly property bool open: consumers.length > 0
    property int sampleGeneration: 0
    property bool needsBaseline: true

    function setDemand(consumer, enabled) {
        const present = consumers.includes(consumer)
        if (present === enabled)
            return
        consumers = enabled ? [...consumers, consumer] : consumers.filter(item => item !== consumer)
    }
    property var readings: ({})
    property var rawGpuDevices: []
    property var gpuBusy: ({})
    readonly property var gpuDevices: rawGpuDevices.map(device =>
        gpuBusy[device.id] !== undefined ? Object.assign({}, device, { usage: gpuBusy[device.id] }) : device)
    property var disks: []
    property var diskPrevious: ({})
    property real previousCpuTotal: -1
    property real previousCpuIdle: -1

    function readDisks(lines, now, baseline) {
        const previous = diskPrevious
        const nextPrevious = {}
        const result = []
        for (const line of lines) {
            const [mount, device, fstype, total, used, sectorsRead, sectorsWritten, ticks] = line.split("\t")
            const read = Number(sectorsRead)
            const written = Number(sectorsWritten)
            const busyTicks = Number(ticks)
            if (!mount || !device || !Number.isFinite(read) || !Number.isFinite(written) || !Number.isFinite(busyTicks))
                continue
            const key = device + "|" + mount
            const old = previous[key] || baseline[device]
            let readRate = -1
            let writeRate = -1
            let busy = -1
            if (old && now > old.time && read >= old.read && written >= old.written && busyTicks >= old.ticks) {
                const seconds = (now - old.time) / 1000
                readRate = (read - old.read) * 512 / seconds
                writeRate = (written - old.written) * 512 / seconds
                busy = Math.min(100, (busyTicks - old.ticks) / (seconds * 10))
            }
            nextPrevious[key] = { read: read, written: written, ticks: busyTicks, time: now }
            const totalBytes = Number(total) * 1024
            const usedBytes = Number(used) * 1024
            result.push({
                mount: mount, device: device, fstype: fstype,
                total: totalBytes, used: usedBytes,
                usage: totalBytes > 0 ? 100 * usedBytes / totalBytes : -1,
                readRate: readRate, writeRate: writeRate, busy: busy
            })
        }
        diskPrevious = nextPrevious
        disks = result
    }

    function readMetrics(text) {
        const next = {}
        const diskLines = []
        const diskBaselineLines = []
        for (const line of text.split("\n")) {
            if (line.startsWith("diskBaseline=")) {
                diskBaselineLines.push(line.slice("diskBaseline=".length))
                continue
            }
            if (line.startsWith("diskMount=")) {
                diskLines.push(line.slice("diskMount=".length))
                continue
            }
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

        const baselineTotal = previousCpuTotal >= 0 ? previousCpuTotal : next.cpuBaselineTotal
        const baselineIdle = previousCpuIdle >= 0 ? previousCpuIdle : next.cpuBaselineIdle
        const total = next.cpuTotal - baselineTotal
        const idle = next.cpuIdle - baselineIdle
        if (baselineTotal >= 0 && total > 0 && idle >= 0)
            next.cpuUsage = 100 * (1 - idle / total)
        if (Number.isFinite(next.cpuTotal) && Number.isFinite(next.cpuIdle)) {
            previousCpuTotal = next.cpuTotal
            previousCpuIdle = next.cpuIdle
        }
        if (next.ramTotal > 0 && Number.isFinite(next.ramUsed))
            next.ramUsage = next.ramUsed / next.ramTotal * 100
        readings = next
        rawGpuDevices = GpuMetrics.read(text)
        const baseline = {}
        if (Number.isFinite(next.diskBaselineTime)) {
            for (const line of diskBaselineLines) {
                const [device, read, written, ticks] = line.split("\t")
                if (device)
                    baseline[device] = { read: Number(read), written: Number(written),
                        ticks: Number(ticks), time: next.diskBaselineTime }
            }
        }
        readDisks(diskLines, next.diskSampleTime || Date.now(), baseline)
    }

    function readGpuBusy(line) {
        if (!open || !line.startsWith("gpuBusy="))
            return
        const [rawId, rawValue] = line.slice("gpuBusy=".length).split("\t")
        const value = Number(rawValue)
        if (!rawId || !Number.isFinite(value))
            return
        const next = Object.assign({}, gpuBusy)
        next[GpuMetrics.pciId(rawId) || rawId] = value
        gpuBusy = next
    }

    function refresh() {
        if (!open || sample.running)
            return
        sample.generation = sampleGeneration
        sample.command = ["bash", Quickshell.shellPath("scripts/dashboard-metrics"), "performance",
            needsBaseline ? "initial" : ""]
        sample.running = true
    }

    onOpenChanged: {
        sampleGeneration++
        if (open) {
            previousCpuTotal = -1
            previousCpuIdle = -1
            diskPrevious = ({})
            needsBaseline = true
            refresh()
        } else {
            gpuBusy = ({})
        }
    }

    Timer {
        interval: Preferences.performanceIntervalMs
        repeat: true
        running: root.open
        onTriggered: root.refresh()
    }

    Process {
        id: sample
        property int generation: 0
        stdout: StdioCollector { id: report }
        onExited: (code, status) => {
            if (!root.open)
                return
            if (generation !== root.sampleGeneration) {
                Qt.callLater(root.refresh)
                return
            }
            if (code === 0 && status === 0) {
                root.readMetrics(report.text)
                root.needsBaseline = false
            }
        }
    }

    Process {
        command: ["bash", Quickshell.shellPath("scripts/dashboard-metrics"), "gpu-watch"]
        running: root.open
        stdout: SplitParser {
            onRead: data => root.readGpuBusy(data)
        }
    }
}
