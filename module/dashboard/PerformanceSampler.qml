pragma ComponentBehavior: Bound

import QtQuick
import "../../core"

Item {
    id: root
    visible: false
    property bool open: false
    readonly property var readings: PerformanceService.readings
    readonly property var gpuDevices: PerformanceService.gpuDevices
    readonly property var disks: PerformanceService.disks
    onOpenChanged: PerformanceService.setDemand(root, open)
    Component.onCompleted: PerformanceService.setDemand(root, open)
    Component.onDestruction: PerformanceService.setDemand(root, false)
}
