pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "../../core"
import "../../ui"

PanelCard {
    id: root

    required property var notificationCenter
    signal lyricsRequested(string selectedSource, string currentSource)
    property string page: "overview"
    property string mediaSource: ""
    readonly property var pages: [
        { id: "overview", label: "Overview", glyph: "apps" },
        { id: "media", label: "Media", glyph: "media" },
        { id: "performance", label: "Performance", glyph: "performance" },
        { id: "notifications", label: "Notifications", glyph: "bell" }
    ]

    width: parent ? Math.max(1, Math.min(708, parent.width - 28)) : 708
    height: Math.max(1, Math.min(parent ? parent.height - 95 : 416, 416,
        93 + (historyHeader.visible ? historyHeader.implicitHeight + 8 : 0)
        + Math.max(133, pageLoader.implicitHeight)))
    anchors.top: parent.top
    anchors.horizontalCenter: parent.horizontalCenter
    centeredOnEdge: true
    outlineFrame: false

    Behavior on height {
        enabled: root.open
        NumberAnimation { duration: 210; easing.type: Easing.OutCubic }
    }

    function setPage(name) {
        if (pages.some(entry => entry.id === name))
            page = name
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 17
        anchors.topMargin: 6
        spacing: 9

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 52
            spacing: 2

            Repeater {
                model: root.pages

                Button {
                    id: tab
                    required property var modelData
                    readonly property bool currentPage: root.page === modelData.id
                    readonly property color ink: currentPage ? Theme.primary : Theme.surfaceVariantText

                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.minimumWidth: 0
                    Layout.fillHeight: true
                    padding: 0
                    hoverEnabled: true
                    text: modelData.label
                    onClicked: root.setPage(modelData.id)

                    background: Rectangle {
                        radius: 12
                        color: Theme.surfaceText
                        opacity: tab.down ? 0.13 : tab.hovered || tab.visualFocus ? 0.07 : 0
                    }

                    contentItem: Item {
                        Column {
                            width: parent.width
                            anchors.centerIn: parent
                            spacing: 3

                            MaterialIcon {
                                anchors.horizontalCenter: parent.horizontalCenter
                                glyph: tab.modelData.glyph
                                tint: tab.ink
                                size: 18
                            }

                            PanelLabel {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                text: tab.text
                                color: tab.ink
                                font.pixelSize: 12
                                font.weight: tab.currentPage ? Font.DemiBold : Font.Normal
                                elide: Text.ElideRight
                            }
                        }

                        Rectangle {
                            anchors.bottom: parent.bottom
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: Math.min(parent.width, 40)
                            height: 2
                            radius: 1
                            color: Theme.primary
                            visible: tab.currentPage
                        }
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Theme.outlineVariant
            opacity: 0.55
        }

        RowLayout {
            id: historyHeader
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
                flat: true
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
            contentHeight: pageLoader.implicitHeight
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

    Component { id: overviewPage; OverviewPage { active: root.open } }
    Component {
        id: mediaPage
        MediaPage {
            active: root.open
            sourceId: root.mediaSource
            onSourceRequested: busName => { root.mediaSource = busName }
            onLyricsRequested: (selectedSource, currentSource) => root.lyricsRequested(selectedSource, currentSource)
        }
    }
    PerformanceSampler {
        id: performanceSampler
        open: root.open
    }

    Component { id: performancePage; PerformancePage { sampler: performanceSampler } }
    Component { id: notificationsPage; NotificationsPage { center: root.notificationCenter } }
}
