pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../ui"

SidePanel {
    id: root

    readonly property bool adjusting: volume.pressed || brightness.pressed

    width: 78
    height: 300

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 17
        spacing: 10

        VerticalLevel {
            id: volume
            Layout.fillWidth: true
            Layout.fillHeight: true
            label: "Volume"
            glyph: SystemState.muted ? "∅" : "♫"
            level: SystemState.volume
            available: !!SystemState.sink && !!SystemState.sink.audio
            wheelEnabled: true
            onAdjusted: value => SystemState.setLevel(SystemState.sink, value)
        }

        VerticalLevel {
            id: brightness
            Layout.fillWidth: true
            Layout.fillHeight: true
            label: "Brightness"
            glyph: "☀"
            level: SystemState.brightness
            available: SystemState.brightnessAvailable
            onAdjusted: value => SystemState.setBrightness(value)
        }
    }
}
