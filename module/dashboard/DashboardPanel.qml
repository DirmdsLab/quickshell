pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "../../core"
import "../../ui"

FocusScope {
    id: root

    required property var notificationCenter
    property bool open: false
    property string page: "overview"
    readonly property bool hovered: pointer.hovered
    readonly property var pages: [
        { id: "overview", label: "Overview" },
        { id: "media", label: "Media" },
        { id: "performance", label: "Performance" },
        { id: "notifications", label: "Notifications" }
    ]

    width: parent ? Math.max(1, Math.min(696, parent.width - 28)) : 696
    height: parent ? Math.max(1, Math.min(350, parent.height - 95)) : 350
    anchors.top: parent.top
    anchors.horizontalCenter: parent.horizontalCenter
    visible: open || transition.progress > 0

    function show() { open = true }
    function hide() { open = false }
    function focusPanel() { if (open) forceActiveFocus() }
    function setPage(name) {
        if (pages.some(entry => entry.id === name))
            page = name
    }

    HoverHandler { id: pointer }

    Shortcut {
        sequence: "Escape"
        context: Qt.WindowShortcut
        enabled: root.open
        onActivated: root.hide()
    }

    EdgePanelTransition {
        id: transition
        open: root.open

        Rectangle {
            anchors.fill: parent
            radius: 28
            topLeftRadius: 0
            topRightRadius: 0
            color: Theme.surfaceContainer
            border.width: 1
            border.color: Theme.outlineVariant
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 12
            anchors.topMargin: 8
            spacing: 8

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 44
                radius: 20
                color: Theme.surfaceLow

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 4
                    spacing: 4

                    Repeater {
                        model: root.pages

                        ActionButton {
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            Layout.fillHeight: true
                            text: modelData.label
                            selected: root.page === modelData.id
                            onClicked: root.setPage(modelData.id)
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                visible: root.page === "notifications"

                PanelLabel {
                    Layout.fillWidth: true
                    Layout.leftMargin: 8
                    text: {
                        const count = root.notificationCenter.history.length
                        return count === 1 ? "1 notification" : count + " notifications"
                    }
                    muted: true
                }

                ActionButton {
                    text: "Clear all"
                    destructive: true
                    enabled: root.notificationCenter.history.length > 0
                    onClicked: root.notificationCenter.clearHistory()
                }
            }

            ScrollView {
                id: scroll
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentWidth: availableWidth
                contentHeight: pageLoader.item ? pageLoader.item.implicitHeight : 0
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                ScrollBar.vertical.policy: ScrollBar.AsNeeded

                Loader {
                    id: pageLoader
                    width: scroll.availableWidth
                    active: root.visible
                    sourceComponent: {
                        switch (root.page) {
                        case "media": return mediaPage
                        case "performance": return performancePage
                        case "notifications": return notificationsPage
                        default: return overviewPage
                        }
                    }
                    onLoaded: pageReveal.restart()
                    onSourceComponentChanged: {
                        if (scroll.contentItem)
                            scroll.contentItem.contentY = 0
                    }

                    NumberAnimation on opacity {
                        id: pageReveal
                        running: false
                        from: 0
                        to: 1
                        duration: 170
                        easing.type: Easing.OutCubic
                    }
                }
            }
        }
    }

    Component { id: overviewPage; OverviewPage { active: root.open } }
    Component { id: mediaPage; MediaPage { active: root.open } }
    Component { id: performancePage; PerformancePage { active: root.open } }
    Component { id: notificationsPage; NotificationsPage { center: root.notificationCenter } }
}
