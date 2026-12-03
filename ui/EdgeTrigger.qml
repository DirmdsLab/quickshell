import QtQuick

Item {
    id: root
    property bool available: true
    readonly property bool hovered: pointer.hovered
    signal entered()

    onAvailableChanged: if (!available) dwell.stop()

    HoverHandler {
        id: pointer
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onHoveredChanged: {
            if (hovered && root.available)
                dwell.restart()
            else
                dwell.stop()
        }
    }

    Timer {
        id: dwell
        interval: 110
        onTriggered: {
            if (root.available && root.hovered)
                root.entered()
        }
    }
}
