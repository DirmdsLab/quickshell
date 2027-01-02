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
    property string displayedPage: "overview"
    property bool pageMotionReady: false
    property int pageDirection: 1
    readonly property int selectedTab: Math.max(0, pages.findIndex(entry => entry.id === page))
    property string mediaSource: ""
    readonly property var pages: [
        { id: "overview", label: "Overview", glyph: "apps" },
        { id: "media", label: "Media", glyph: "media" },
        { id: "performance", label: "Performance", glyph: "performance" },
        { id: "notifications", label: "Notifications", glyph: "bell" }
    ]

    // Use one panel size for every tab, including the Disk subpage.
    readonly property int panelWidth: 708
    readonly property int panelHeight: 416
    width: parent ? Math.max(1, Math.min(panelWidth, parent.width - 28)) : panelWidth
    height: parent ? Math.max(1, Math.min(panelHeight, parent.height - 95)) : panelHeight
    anchors.top: parent.top
    anchors.horizontalCenter: parent.horizontalCenter
    centeredOnEdge: true
    outlineFrame: false

    function setPage(name) {
        if (pages.some(entry => entry.id === name))
            page = name
    }

    function directionToPage() {
        return pages.findIndex(entry => entry.id === page)
            >= pages.findIndex(entry => entry.id === displayedPage) ? 1 : -1
    }

    function resetPageMotion() {
        pageExit.stop()
        pageEnter.stop()
        displayedPage = page
        pageBody.x = 0
        pageBody.opacity = 1
    }

    function animatePageChange() {
        if (!pageMotionReady)
            return
        if (!open) {
            resetPageMotion()
            return
        }
        if (pageExit.running)
            return // Its completion uses the most recent requested page.
        if (displayedPage === page)
            return
        pageEnter.stop()
        pageDirection = directionToPage()
        pageExit.start()
    }

    onPageChanged: animatePageChange()
    onOpenChanged: if (!open && pageMotionReady) resetPageMotion()
    Component.onCompleted: {
        pageMotionReady = true
        resetPageMotion()
    }

    ParallelAnimation {
        id: pageExit
        NumberAnimation { target: pageBody; property: "opacity"; to: 0; duration: 100; easing.type: Easing.InCubic }
        NumberAnimation { target: pageBody; property: "x"; to: -18 * root.pageDirection; duration: 100; easing.type: Easing.InCubic }
        onFinished: {
            root.pageDirection = root.directionToPage()
            root.displayedPage = root.page
            pageBody.x = 22 * root.pageDirection
            pageBody.opacity = 0
            pageEnter.start()
        }
    }

    ParallelAnimation {
        id: pageEnter
        NumberAnimation { target: pageBody; property: "opacity"; to: 1; duration: 220; easing.type: Easing.OutCubic }
        NumberAnimation { target: pageBody; property: "x"; to: 0; duration: 250; easing.type: Easing.OutCubic }
    }

    Item {
        anchors.fill: parent
        anchors.margins: 17
        anchors.topMargin: 6
        clip: true

        Item {
            anchors.centerIn: parent
            width: root.panelWidth - 34
            height: root.panelHeight - 23
            scale: Math.max(0, Math.min(1, parent.width / width, parent.height / height))

            ColumnLayout {
                anchors.fill: parent
                spacing: 9

                Item {
                    id: tabStrip
                    Layout.fillWidth: true
                    Layout.minimumHeight: 52
                    Layout.preferredHeight: 52
                    Layout.maximumHeight: 52

                    RowLayout {
                        id: tabRow
                        anchors.fill: parent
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
                                    Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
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
                                            Behavior on color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
                                            font.pixelSize: 12
                                            font.weight: tab.currentPage ? Font.DemiBold : Font.Normal
                                            elide: Text.ElideRight
                                        }
                                    }

                                }
                            }
                        }
                    }

                    Rectangle {
                        readonly property real cellWidth: Math.max(0,
                            (tabStrip.width - (root.pages.length - 1) * tabRow.spacing) / root.pages.length)
                        x: root.selectedTab * (cellWidth + tabRow.spacing) + (cellWidth - width) / 2
                        anchors.bottom: parent.bottom
                        width: Math.min(cellWidth, 40)
                        height: 2
                        radius: 1
                        color: Theme.primary
                        Behavior on x {
                            enabled: root.open
                            NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.minimumHeight: 1
                    Layout.preferredHeight: 1
                    Layout.maximumHeight: 1
                    color: Theme.outlineVariant
                    opacity: 0.55
                }

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumWidth: 0
                    Layout.minimumHeight: 0
                    clip: true

                    Item {
                        id: pageBody
                        width: parent.width
                        height: parent.height
                        enabled: !pageExit.running && root.displayedPage === root.page

                        ColumnLayout {
                            anchors.fill: parent
                            spacing: 9

                            RowLayout {
                                id: historyHeader
                                Layout.fillWidth: true
                                Layout.minimumHeight: 40
                                Layout.preferredHeight: 40
                                Layout.maximumHeight: 40
                                visible: root.displayedPage === "notifications"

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

                            Loader {
                                id: pageLoader
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Layout.minimumWidth: 0
                                Layout.minimumHeight: 0
                                active: root.visible
                                sourceComponent: {
                                    switch (root.displayedPage) {
                                    case "media": return mediaPage
                                    case "performance": return performancePage
                                    case "notifications": return notificationsPage
                                    default: return overviewPage
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Component { id: overviewPage; OverviewPage { active: root.open } }
    Component {
        id: mediaPage
        MediaPage {
            active: root.open
            compactDashboard: true
            sourceId: root.mediaSource
            onSourceRequested: busName => { root.mediaSource = busName }
            onLyricsRequested: (selectedSource, currentSource) => root.lyricsRequested(selectedSource, currentSource)
        }
    }
    PerformanceSampler {
        id: performanceSampler
        // Prefetch while the Performance tab enters, retain data during exit.
        open: root.open && (root.page === "performance" || root.displayedPage === "performance")
    }

    Component { id: performancePage; PerformancePage { sampler: performanceSampler } }
    Component { id: notificationsPage; DashboardHistory { center: root.notificationCenter } }
}
