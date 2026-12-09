pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../ui"

GridLayout {
    id: root

    required property var sampler
    readonly property var readings: sampler.readings
    readonly property var gpuDevices: sampler.gpuDevices
    readonly property var disks: sampler.disks
    property bool showDisks: false
    readonly property var rootDisk: disks.find(disk => disk.mount === "/") ?? ({})
    readonly property var gpu: gpuDevices.find(device => device.key === Preferences.performanceGpu)
        ?? gpuDevices[0] ?? ({})

    columns: width >= 610 ? 3 : 2
    columnSpacing: 10
    rowSpacing: 10

    function rate(value) {
        if (!Number.isFinite(value) || value < 0)
            return "—"
        const units = ["B/s", "KiB/s", "MiB/s", "GiB/s"]
        let index = 0
        while (value >= 1024 && index < units.length - 1) {
            value /= 1024
            index++
        }
        return value.toFixed(index === 0 ? 0 : 1) + " " + units[index]
    }

    function bytes(value) {
        if (!Number.isFinite(value) || value < 0)
            return "—"
        const units = ["B", "KiB", "MiB", "GiB", "TiB"]
        let index = 0
        while (value >= 1024 && index < units.length - 1) {
            value /= 1024
            index++
        }
        return value.toFixed(index < 2 ? 0 : 1) + " " + units[index]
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

    MetricCard {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: !root.showDisks
        title: "CPU"
        usage: root.readings.cpuUsage ?? -1
        detail: root.temperature(root.readings.cpuTemp)
    }

    MetricCard {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: !root.showDisks
        title: "GPU"
        usage: root.gpu.usage ?? -1
        showLatestUsage: true
        detail: root.temperature(root.gpu.temp)
    }

    MetricCard {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: !root.showDisks
        title: root.gpu.memoryTitle ?? "VRAM"
        usage: root.gpu.memoryTotal > 0 && Number.isFinite(root.gpu.memoryUsed)
            ? 100 * root.gpu.memoryUsed / root.gpu.memoryTotal : -1
        showLatestUsage: true
        detail: root.gpuCapacity(root.gpu.memoryUsed, root.gpu.memoryTotal)
    }

    MetricCard {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: !root.showDisks
        title: "RAM"
        usage: root.readings.ramUsage ?? -1
        detail: root.capacity(root.readings.ramUsed, root.readings.ramTotal)
    }

    MetricCard {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: !root.showDisks
        title: "Storage /"
        usage: root.readings.diskUsage ?? -1
        detail: root.capacity(root.readings.diskUsed, root.readings.diskTotal)
    }

    MetricCard {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: !root.showDisks
        clickable: true
        title: "Disk I/O"
        usage: root.rootDisk.busy ?? -1
        showLatestUsage: true
        detail: "Write " + root.rate(root.rootDisk.writeRate)
        onClicked: root.showDisks = true
    }

    ColumnLayout {
        Layout.fillWidth: true
        Layout.columnSpan: root.columns
        visible: root.showDisks
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            MaterialIconButton {
                glyph: "back"
                label: "Back to performance"
                onClicked: root.showDisks = false
            }

            Text {
                Layout.fillWidth: true
                text: "Disk read / write"
                color: Theme.surfaceText
                font.pixelSize: 16
                font.weight: Font.DemiBold
            }
        }

        Text {
            Layout.fillWidth: true
            visible: root.disks.length === 0
            text: "No mounted partitions found"
            color: Theme.surfaceVariantText
            font.pixelSize: 12
        }

        Repeater {
            model: root.disks

            Rectangle {
                id: row

                required property var modelData

                Layout.fillWidth: true
                implicitHeight: content.implicitHeight + 20
                radius: 16
                color: Theme.surfaceContainer

                ColumnLayout {
                    id: content
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 5

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            Layout.fillWidth: true
                            text: row.modelData.mount
                            elide: Text.ElideMiddle
                            color: Theme.surfaceText
                            font.pixelSize: 13
                            font.weight: Font.Medium
                        }

                        Text {
                            text: row.modelData.device + " · " + row.modelData.fstype
                            color: Theme.surfaceVariantText
                            font.pixelSize: 11
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 4
                        radius: 2
                        color: Theme.surfaceHighest

                        Rectangle {
                            width: row.modelData.usage > 0 ? parent.width * Math.min(100, row.modelData.usage) / 100 : 0
                            height: parent.height
                            radius: parent.radius
                            color: Theme.primary
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: root.bytes(row.modelData.used) + " / " + root.bytes(row.modelData.total)
                            + (row.modelData.usage >= 0 ? " (" + Math.round(row.modelData.usage) + "%)" : "")
                        color: Theme.surfaceVariantText
                        font.pixelSize: 11
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        Text {
                            Layout.fillWidth: true
                            text: "Read  " + root.rate(row.modelData.readRate)
                            color: Theme.surfaceText
                            font.pixelSize: 12
                        }

                        Text {
                            Layout.fillWidth: true
                            text: "Write  " + root.rate(row.modelData.writeRate)
                            color: Theme.surfaceText
                            font.pixelSize: 12
                        }

                        Text {
                            text: row.modelData.busy >= 0 ? "Busy " + Math.round(row.modelData.busy) + "%" : "Busy —"
                            color: Theme.surfaceVariantText
                            font.pixelSize: 11
                        }
                    }
                }
            }
        }
    }
}
