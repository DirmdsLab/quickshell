pragma ComponentBehavior: Bound

import QtQuick

Item {
    id: root

    required property var settings
    required property var levels
    required property bool active
    readonly property real stride: width / settings.barCount
    readonly property real gap: Math.min(settings.barGap, Math.max(0, stride - 1))
    readonly property real maximumBarHeight: height * settings.maximumHeight / 100
    readonly property real gradientStartHeight: maximumBarHeight * settings.gradientStart / 100

    visible: active || opacity > 0
    opacity: active ? settings.opacity / 100 : 0

    Behavior on opacity {
        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
    }

    Repeater {
        model: root.visible ? root.settings.barCount : 0

        delegate: Rectangle {
            id: bar

            required property int index

            anchors.bottom: parent.bottom
            x: index * root.stride + root.gap / 2
            width: root.stride - root.gap
            height: (root.levels[index] ?? 0) * root.maximumBarHeight
            color: root.settings.gradientEnabled ? root.settings.gradientBottomColor : root.settings.color
            gradient: root.settings.gradientEnabled && height > root.gradientStartHeight ? barGradient : null
            radius: root.settings.style === "pill" ? Math.min(width, height) / 2
                : root.settings.style === "rounded" ? Math.min(8, width / 2, height / 2) : 0

            property Gradient barGradient: Gradient {
                GradientStop { position: 0; color: root.settings.gradientTopColor }
                GradientStop {
                    position: bar.height > 0 ? Math.max(0, 1 - root.gradientStartHeight / bar.height) : 0
                    color: root.settings.gradientBottomColor
                }
                GradientStop { position: 1; color: root.settings.gradientBottomColor }
            }

            Behavior on height {
                SmoothedAnimation {
                    velocity: Math.max(300, root.height * 3)
                    maximumEasingTime: 90
                }
            }
        }
    }
}
