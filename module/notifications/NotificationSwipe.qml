import QtQuick

DragHandler {
    id: root

    property real slideX: 0
    signal swiped(real offset)
    target: null
    acceptedButtons: Qt.LeftButton
    yAxis.enabled: false

    onActiveTranslationChanged: {
        if (active)
            slideX = Math.min(0, activeTranslation.x)
    }

    onGrabChanged: (transition, point) => {
        if (transition === PointerDevice.UngrabExclusive) {
            const threshold = Math.max(42, Math.min(96, parent.width * 0.24))
            if (enabled && slideX <= -threshold)
                swiped(slideX)
            slideX = 0
        } else if (transition === PointerDevice.CancelGrabExclusive) {
            slideX = 0
        }
    }

    Behavior on slideX {
        enabled: !root.active
        NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
    }
}
