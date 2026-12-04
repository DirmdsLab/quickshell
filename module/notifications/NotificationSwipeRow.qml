pragma ComponentBehavior: Bound

import QtQuick

Item {
    id: root

    default property alias content: card.data
    required property bool removing
    property real exitFrom: 0
    property real exitProgress: 0
    signal dismissRequested(real offset)
    signal exitFinished()

    implicitHeight: card.height * (1 - exitProgress)
    clip: true
    visible: exitProgress < 1

    function updateExit() {
        exitProgress = removing ? 1 : 0
    }

    Component.onCompleted: updateExit()
    onRemovingChanged: updateExit()
    onExitProgressChanged: if (removing && exitProgress === 1) exitFinished()

    Behavior on exitProgress {
        NumberAnimation { duration: 235; easing.type: Easing.OutCubic }
    }

    Item {
        id: card
        width: parent.width
        height: children[0]?.implicitHeight ?? 0
        x: root.removing ? root.exitFrom + (-width - root.exitFrom) * root.exitProgress : swipe.slideX
        opacity: 1 - root.exitProgress
        enabled: !root.removing
    }

    NotificationSwipe {
        id: swipe
        enabled: !root.removing
        onSwiped: offset => {
            root.exitFrom = offset
            root.dismissRequested(offset)
        }
    }
}
