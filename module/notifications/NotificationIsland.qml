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
    property real reveal: count > 0 ? 1 : 0
    readonly property int count: center ? center.entries.length : 0
    readonly property bool toastHovered: count > 0 && stackHover.hovered
    readonly property int peekCount: Math.min(2, Math.max(0, count - 1))
    readonly property var current: count > 0 ? center.entries[0].notice : null

    screen: notificationScreen
    anchors.top: true
    margins.top: topInset
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "uwu-notification"
    color: "transparent"
    implicitWidth: Math.max(1, Math.min(notificationScreen ? notificationScreen.width - 24 : 680, 680))
    implicitHeight: Math.ceil(stage.height + 11)
    visible: !!notificationScreen && (count > 0 || reveal > 0)

    onCountChanged: {
        if (count <= 1)
            expanded = false
    }

    Binding {
        target: root.center
        property: "paused"
        value: root.count > 0 && (root.expanded || stackHover.hovered)
    }

    mask: Region {
        x: Math.round(stage.x)
        y: Math.round(stage.y)
        width: root.count > 0 ? Math.round(stage.width) : 0
        height: root.count > 0 ? Math.round(stage.height) : 0
        radius: 28
    }

    Behavior on reveal {
        NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
    }

    Item {
        id: stage
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(9 - (1 - root.reveal) * 24)
        width: Math.round(Math.min(parent.width, 126 + (parent.width - 126) * root.reveal))
        height: root.expanded ? expandedList.height : topCard.height + root.peekCount * 9
        opacity: root.reveal

        HoverHandler { id: stackHover }

        Rectangle {
            visible: !root.expanded && root.peekCount >= 2
            anchors.horizontalCenter: parent.horizontalCenter
            y: 18
            width: Math.max(1, parent.width - 44)
            height: topCard.height
            radius: topCard.radius
            color: Theme.surfaceHighest
        }

        Rectangle {
            visible: !root.expanded && root.peekCount >= 1
            anchors.horizontalCenter: parent.horizontalCenter
            y: 9
            width: Math.max(1, parent.width - 22)
            height: topCard.height
            radius: topCard.radius
            color: Theme.secondaryContainer
        }

        NotificationCard {
            id: topCard
            width: parent.width
            visible: !root.expanded
            notice: root.current
            stackCount: root.count
            onExpandRequested: root.expanded = true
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
                            model: root.expanded ? root.center.entries : []
                            delegate: NotificationCard {
                                required property var modelData
                                Layout.fillWidth: true
                                notice: modelData.notice
                            }
                        }
                    }
                }
            }
        }
    }
}
