pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../../core"
import "../../ui"

PanelWindow {
    id: root

    required property var center
    property var notificationScreen: null
    property int topInset: 0
    property bool expanded: false
    property real frontProgress: 1
    property var exitSnapshot: null
    property int exitStackCount: 0
    property var outgoingFront: null
    property int outgoingCount: 0
    property real outgoingOffset: 0
    property real outgoingProgress: 1
    property int departingPeek: 0
    property real departingPeekHeight: 0
    property real rearProgress: 1
    property real expandedReservedHeight: 0
    property int swipeTargetId: -1
    readonly property int count: center ? center.entries.length : 0
    readonly property bool toastHovered: count > 0 && (stackHover.hovered || frontSwipe.active)
    readonly property int peekCount: Math.min(2, Math.max(0, count - 1))
    readonly property int displayPeekCount: count > 0 ? peekCount : Math.min(2, Math.max(0, exitStackCount - 1))
    readonly property var current: count > 0 ? center.entries[0].notice : null

    screen: notificationScreen
    anchors.top: true
    margins.top: topInset
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "uwu-notification"
    color: "transparent"
    implicitWidth: Math.max(1, Math.min(notificationScreen ? notificationScreen.width - 24 : 680, 680))
    implicitHeight: Math.ceil(stage.y + stage.height + stackMotion.slideOvershoot + 2)
    visible: !Preferences.overlaysPaused && !!notificationScreen && (count > 0 || stackMotion.progress > 0)

    onCountChanged: {
        if (count === 0) {
            frontAnimation.complete()
            Qt.callLater(root.releaseExitSnapshot)
        } else {
            exitSnapshot = null
            exitStackCount = 0
        }
    }

    onExpandedChanged: if (!expanded) expandedReservedHeight = 0

    function releaseExitSnapshot() {
        if (count === 0 && stackMotion.progress <= 0 && !stackMotion.open) {
            exitSnapshot = null
            exitStackCount = 0
            expanded = false
        }
    }

    function animateIncoming() {
        if (!expanded && count > 0 && stackMotion.progress >= 0.995
            && !frontSwipe.active && !frontAnimation.running && !frontExit.running) {
            frontAnimation.start()
        }
    }

    function closeStack(snapshot) {
        // A burst of expirations can drain the stack before its first departing
        // card has left. Keep the last visible stack intact for the final exit.
        if (outgoingFront && outgoingOffset === 0 && outgoingProgress < 0.55) {
            exitSnapshot = outgoingFront
            exitStackCount = outgoingCount
            frontExit.stop()
            outgoingFront = null
            outgoingProgress = 1
        } else {
            exitSnapshot = snapshot
            // Older cards can expire first while their rear layers are still visible.
            const visibleDepth = secondPeek.opacity >= 0.6 ? 2 : firstPeek.opacity >= 0.6 ? 1 : 0
            exitStackCount = Math.max(count, visibleDepth + 1)
        }
        rearExit.stop()
        departingPeek = 0
    }

    function animateOutgoing(snapshot, offset) {
        if (offset === 0 && frontExit.running && outgoingProgress < 0.45)
            return
        outgoingFront = snapshot
        outgoingCount = count
        outgoingOffset = offset
        outgoingProgress = 0
        frontExit.restart()
    }

    Connections {
        target: root.center
        function onToastClosing(notificationId, snapshot, swipeOffset) {
            if (Preferences.overlaysPaused)
                return
            if (root.expanded) {
                root.expandedReservedHeight = Math.max(root.expandedReservedHeight, expandedList.height)
                return
            }

            const position = root.center.entries.findIndex(entry => entry.id === notificationId)
            if (position === 0) {
                frontAnimation.complete()
                if (root.count === 1 && swipeOffset === 0)
                    root.closeStack(snapshot)
                else
                    root.animateOutgoing(snapshot, swipeOffset)
            } else if (position > 0 && position <= 2 && root.count > 3 && !rearExit.running) {
                // The live peek count stays the same when a fourth card
                // replaces an expiring visible rear layer.
                root.departingPeek = position
                root.departingPeekHeight = topCard.height
                rearExit.start()
            }
        }

        function onToastStacked() { Qt.callLater(root.animateIncoming) }
    }

    Connections {
        target: Preferences
        function onOverlaysPausedChanged() {
            if (!Preferences.overlaysPaused)
                return
            root.expanded = false
            frontExit.stop()
            rearExit.stop()
            root.exitSnapshot = null
            root.exitStackCount = 0
            root.outgoingFront = null
            root.departingPeek = 0
        }
    }

    Binding {
        target: root.center
        property: "paused"
        value: root.count > 0 && (root.expanded || root.toastHovered)
    }

    NotificationRows {
        id: expandedRows
        tracking: root.expanded
        entries: root.center?.entries || []
        visible: false

        onPresentedChanged: {
            if (root.expanded && root.count > 0 && presented.length <= root.count) {
                root.expandedReservedHeight = 0
                if (root.count === 1)
                    root.expanded = false
            }
        }
    }

    mask: Region {
        x: Math.round(stage.x)
        y: Math.round(stage.y)
        width: root.count > 0 && stackMotion.progress >= 0.2 ? Math.round(stage.width) : 0
        height: root.count > 0 && stackMotion.progress >= 0.2 ? Math.round(stage.height) : 0
        radius: 28
    }

    NumberAnimation {
        id: frontAnimation
        target: root
        property: "frontProgress"
        from: 0
        to: 1
        duration: 170
        easing.type: Easing.OutCubic
    }

    NumberAnimation {
        id: frontExit
        target: root
        property: "outgoingProgress"
        from: 0
        to: 1
        duration: root.outgoingOffset < 0 ? 235 : 285
        easing.type: Easing.OutCubic
        onFinished: root.outgoingFront = null
    }

    NumberAnimation {
        id: rearExit
        target: root
        property: "rearProgress"
        from: 0
        to: 1
        duration: 230
        easing.type: Easing.OutCubic
        onFinished: root.departingPeek = 0
    }

    Item {
        id: stage
        anchors.horizontalCenter: parent.horizontalCenter
        y: 9
        width: parent.width
        readonly property int reservedPeekCount: Math.max(root.displayPeekCount,
            firstPeek.opacity > 0 ? 1 : 0, secondPeek.opacity > 0 ? 2 : 0)
        height: root.expanded ? Math.max(expandedList.height, root.expandedReservedHeight)
            : Math.max(topCard.height, root.outgoingFront ? outgoingCard.height : 0,
                root.departingPeek ? root.departingPeekHeight : 0)
                + reservedPeekCount * 9 + (root.departingPeek ? 14 : 0)

        HoverHandler { id: stackHover }

        NotificationSwipe {
            id: frontSwipe
            enabled: !root.expanded && root.count > 0 && stackMotion.progress >= 0.2
            onActiveChanged: if (active) root.swipeTargetId = root.current?.id ?? -1
            onSwiped: offset => {
                if (root.swipeTargetId >= 0)
                    root.center.hideToast(root.swipeTargetId, offset)
            }
        }

        EdgePanelTransition {
            id: stackMotion
            open: root.count > 0 || (!!root.outgoingFront && root.outgoingOffset < 0)
            keepSlideAttached: false
            onProgressChanged: root.releaseExitSnapshot()

            Rectangle {
                id: secondPeek
                visible: !root.expanded && opacity > 0
                opacity: root.displayPeekCount >= 2 ? 1 : 0
                anchors.horizontalCenter: parent.horizontalCenter
                y: 18 * opacity
                width: Math.max(1, parent.width - 44)
                height: topCard.height
                radius: topCard.radius
                color: Theme.surfaceHighest
                Behavior on opacity { NumberAnimation { duration: 210; easing.type: Easing.OutCubic } }
            }

            Rectangle {
                id: firstPeek
                visible: !root.expanded && opacity > 0
                opacity: root.displayPeekCount >= 1 ? 1 : 0
                anchors.horizontalCenter: parent.horizontalCenter
                y: 9 * opacity
                width: Math.max(1, parent.width - 22)
                height: topCard.height
                radius: topCard.radius
                color: Theme.secondaryContainer
                Behavior on opacity { NumberAnimation { duration: 210; easing.type: Easing.OutCubic } }
            }

            Rectangle {
                visible: !root.expanded && root.departingPeek > 0
                anchors.horizontalCenter: parent.horizontalCenter
                y: root.departingPeek * 9 + 14 * root.rearProgress
                width: Math.max(1, parent.width - root.departingPeek * 22)
                height: root.departingPeekHeight
                radius: topCard.radius
                color: root.departingPeek === 1 ? Theme.secondaryContainer : Theme.surfaceHighest
                opacity: 1 - root.rearProgress
            }

            NotificationCard {
                id: topCard
                width: parent.width
                x: root.current?.id === root.swipeTargetId ? frontSwipe.slideX : 0
                y: root.current && root.outgoingFront ? 9 * (1 - root.outgoingProgress)
                    : 8 * (1 - root.frontProgress)
                opacity: root.current && root.outgoingFront ? 0.45 + 0.55 * root.outgoingProgress
                    : 0.55 + 0.45 * root.frontProgress
                scale: root.current && root.outgoingFront ? 0.955 + 0.045 * root.outgoingProgress : 1
                visible: !root.expanded && (!!root.current || !!root.exitSnapshot)
                notice: root.current
                snapshot: root.exitSnapshot
                stackCount: root.count || root.exitStackCount
                onExpandRequested: if (root.count > 1) root.expanded = true
            }

            NotificationCard {
                id: outgoingCard
                visible: !root.expanded && !!root.outgoingFront
                enabled: false
                width: parent.width
                snapshot: root.outgoingFront
                stackCount: root.outgoingCount
                opacity: 1 - root.outgoingProgress
                x: root.outgoingOffset < 0
                    ? root.outgoingOffset + (-width - root.outgoingOffset) * root.outgoingProgress : 0
                y: root.outgoingOffset < 0 ? 0 : -32 * root.outgoingProgress
                scale: root.outgoingOffset < 0 ? 1 : 1 - root.outgoingProgress * 0.10
            }

            Rectangle {
                id: expandedList
                width: parent.width
                visible: root.expanded
                height: expandedLayout.implicitHeight + 24
                radius: 29
                color: Theme.surfaceContainer

                ColumnLayout {
                    id: expandedLayout
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: 12
                    y: 12
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 8

                        PanelLabel {
                            Layout.fillWidth: true
                            text: root.count + " notifications"
                            font.weight: Font.DemiBold
                        }

                        ActionButton {
                            text: "Collapse"
                            onClicked: root.expanded = false
                        }
                    }

                    ScrollView {
                        id: scroll
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.min(cards.implicitHeight,
                            Math.max(48, (root.notificationScreen ? root.notificationScreen.height : 700) - root.topInset - 116), 470)
                        contentWidth: availableWidth
                        clip: true
                        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

                        ColumnLayout {
                            id: cards
                            width: scroll.availableWidth
                            spacing: 8

                            Repeater {
                                model: expandedRows.model
                                delegate: NotificationSwipeRow {
                                    id: row
                                    required property var modelData
                                    Layout.fillWidth: true
                                    removing: !expandedRows.liveIds.has(modelData.id)
                                    onDismissRequested: offset => root.center.hideToast(modelData.id, offset)
                                    onExitFinished: expandedRows.complete(modelData.id)

                                    NotificationCard {
                                        width: parent.width
                                        notice: row.removing ? null : row.modelData.notice
                                        snapshot: row.modelData.snapshot
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
