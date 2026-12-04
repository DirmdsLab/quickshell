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
    implicitHeight: Math.ceil(stage.y + stage.height + stackMotion.slideOvershoot + 2)
    visible: !!notificationScreen && (count > 0 || stackMotion.progress > 0)

    onCountChanged: {
        if (count <= 1)
            expanded = false
        if (count === 0) {
            frontAnimation.complete()
            Qt.callLater(root.releaseExitSnapshot)
        } else {
            exitSnapshot = null
        }
    }

    function releaseExitSnapshot() {
        if (count === 0 && stackMotion.progress <= 0)
            exitSnapshot = null
    }

    Connections {
        target: root.center
        function onLastToastClosing(notification) {
            root.exitSnapshot = {
                appName: notification.appName,
                summary: notification.summary,
                body: notification.body,
                urgency: notification.urgency,
                actions: Array.from(notification.actions || [], action => ({ text: action.text }))
            }
        }

        function onToastStacked() {
            if (!root.expanded && stackMotion.progress >= 0.995)
                frontAnimation.restart()
        }
    }

    Binding {
        target: root.center
        property: "paused"
        value: root.count > 0 && (root.expanded || stackHover.hovered)
    }

    mask: Region {
        x: Math.round(stage.x)
        y: Math.round(stage.y)
        width: root.count > 0 && stackMotion.progress >= 0.995 ? Math.round(stage.width) : 0
        height: root.count > 0 && stackMotion.progress >= 0.995 ? Math.round(stage.height) : 0
        radius: 28
    }

    NumberAnimation {
        id: frontAnimation
        target: root
        property: "frontProgress"
        from: 0
        to: 1
        duration: 460
        easing.type: Easing.InOutSine
    }

    Item {
        id: stage
        anchors.horizontalCenter: parent.horizontalCenter
        y: 9
        width: parent.width
        height: root.expanded ? expandedList.height : topCard.height + root.peekCount * 9

        HoverHandler { id: stackHover }

        EdgePanelTransition {
            id: stackMotion
            open: root.count > 0
            keepSlideAttached: false
            onProgressChanged: root.releaseExitSnapshot()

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

            Item {
                width: parent.width
                height: topCard.height
                visible: !root.expanded

                MagicLamp {
                    anchors.fill: parent
                    progress: root.frontProgress
                    elasticity: Preferences.panelElasticity
                    mouth: Qt.rect((width - mouthWidth) / 2, 0, mouthWidth, Math.min(14, height * 0.12))
                    readonly property real mouthWidth: Math.min(96, width * 0.33)

                    NotificationCard {
                        id: topCard
                        width: parent.width
                        notice: root.current
                        snapshot: root.exitSnapshot
                        stackCount: root.count
                        onExpandRequested: root.expanded = true
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: root.count > 0 && root.frontProgress < 0.995
                    acceptedButtons: Qt.AllButtons
                }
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
}
