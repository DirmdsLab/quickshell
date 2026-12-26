pragma ComponentBehavior: Bound

import QtQuick

Item {
    id: root

    required property var settings
    required property var levels
    required property bool active
    readonly property real stride: width / settings.barCount
    readonly property real gap: Math.min(6, stride * 0.18)

    visible: active || opacity > 0
    opacity: active ? settings.opacity / 100 : 0

    Behavior on opacity {
        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
    }

    Repeater {
        model: root.visible ? root.settings.barCount : 0

        delegate: Rectangle {
            required property int index

            anchors.bottom: parent.bottom
            x: index * root.stride + root.gap / 2
            width: root.stride - root.gap
            height: (root.levels[index] ?? 0) * root.height * root.settings.maximumHeight / 100
            color: root.settings.color
            radius: root.settings.style === "pill" ? Math.min(width, height) / 2
                : root.settings.style === "rounded" ? Math.min(8, width / 2, height / 2) : 0

            Behavior on height {
                SmoothedAnimation {
                    velocity: Math.max(300, root.height * 4)
                    maximumEasingTime: 120
                }
            }
        }
    }
}
