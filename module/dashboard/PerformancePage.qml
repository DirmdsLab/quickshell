pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../../core"
import "../../ui"

GridLayout {
    id: root

    required property bool active
    property var readings: ({})
    property real previousCpuTotal: -1
    property real previousCpuIdle: -1
    property var gpuDevices: []
    property int gpuIndex: 0
    readonly property var gpu: gpuDevices[gpuIndex] ?? ({})

    columns: width >= 610 ? 5 : 2
    columnSpacing: 10
    rowSpacing: 10

    function readMetrics(text) {
        const next = {}
        const driverDevices = []
        let snapshot = []
        for (const line of text.split("\n")) {
            const split = line.indexOf("=")
            if (split <= 0)
                continue
            const key = line.slice(0, split)
            const value = line.slice(split + 1)
            if (key === "gpuSnapshot") {
                snapshot = readSnapshot(value)
            } else if (key === "gpuDevice") {
                const [id, name, vendor, usage, temp, used, total] = value.split("\t")
                driverDevices.push({
                    id: id, name: name.trim(), vendor: vendor,
                    usage: metric(usage), temp: metric(temp),
                    memoryUsed: metric(used), memoryTotal: metric(total), source: "Driver"
                })
            } else {
                const number = metric(value)
                if (number !== undefined)
                    next[key] = number
            }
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
        const devices = snapshot.length ? snapshot.map(item => mergeGpu(item, snapshot, driverDevices)) : driverDevices
        if (gpuIndex >= devices.length)
            gpuIndex = 0
        gpuDevices = devices
    }

    function metric(value) {
        const text = String(value).trim()
        return /^-?\d+(?:\.\d+)?\s*(?:%|°?C)?$/.test(text) ? Number.parseFloat(text) : undefined
    }

    function readSnapshot(text) {
        try {
            const devices = JSON.parse(text)
            if (Array.isArray(devices))
                return devices.filter(item => typeof item?.device_name === "string")
        } catch (error) {
            // Older NVTOP builds may return invalid JSON. Driver data is also available.
        }
        return []
    }

    function gpuVendor(name) {
        if (/nvidia|geforce|quadro/i.test(name))
            return "NVIDIA"
        if (/amd|radeon|ati /i.test(name))
            return "AMD"
        if (/intel|arc /i.test(name))
            return "Intel"
        return ""
    }

    function mergeGpu(item, snapshot, driverDevices) {
        const vendor = gpuVendor(item.device_name)
        const bus = typeof item.pci === "string" ? item.pci.toLowerCase().slice(-12) : ""
        const matches = driverDevices.filter(device => device.vendor === vendor)
        const sameVendorCount = snapshot.filter(device => gpuVendor(device.device_name) === vendor).length
        const driver = bus ? driverDevices.find(device => device.id === bus)
            : matches.length === 1 && sameVendorCount === 1 ? matches[0] : undefined
        const nvtopUsage = metric(item.gpu_util)
        const dedicatedMemory = driver?.memoryTotal > 0 && Number.isFinite(driver.memoryUsed)
        return {
            id: driver?.id || bus,
            name: item.device_name,
            usage: nvtopUsage ?? driver?.usage,
            temp: metric(item.temp) ?? driver?.temp,
            memoryUsed: dedicatedMemory ? driver.memoryUsed : metric(item.mem_used),
            memoryTotal: dedicatedMemory ? driver.memoryTotal : metric(item.mem_total),
            memoryTitle: dedicatedMemory || vendor === "NVIDIA" ? "VRAM" : "GPU memory",
            source: nvtopUsage !== undefined ? "NVTOP" : driver?.usage !== undefined ? "Driver" : ""
        }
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

    RowLayout {
        Layout.columnSpan: root.columns
        Layout.fillWidth: true
        visible: root.gpuDevices.length > 0
        spacing: 6

        PanelLabel {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            elide: Text.ElideRight
            text: [root.gpu.name, root.gpu.id, root.gpu.source].filter(Boolean).join(" · ")
        }

        ActionButton {
            visible: root.gpuDevices.length > 1
            text: "‹"
            Accessible.name: "Previous GPU"
            onClicked: root.gpuIndex = (root.gpuIndex + root.gpuDevices.length - 1) % root.gpuDevices.length
        }

        PanelLabel {
            visible: root.gpuDevices.length > 1
            text: (root.gpuIndex + 1) + " / " + root.gpuDevices.length
            muted: true
        }

        ActionButton {
            visible: root.gpuDevices.length > 1
            text: "›"
            Accessible.name: "Next GPU"
            onClicked: root.gpuIndex = (root.gpuIndex + 1) % root.gpuDevices.length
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
