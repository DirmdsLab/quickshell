pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "../../core"
import "../../ui"
import "../notifications"

// Dashboard-only history. The full list in NotificationSettings is unchanged.
ColumnLayout {
    id: root

    required property var center
    property int pageIndex: 0
    readonly property int entriesPerPage: 3
    readonly property int pageCount: Math.max(1, Math.ceil(rows.presented.length / entriesPerPage))
    onPageCountChanged: pageIndex = Math.max(0, Math.min(pageIndex, pageCount - 1))
    spacing: 7

    NotificationRows {
        id: rows
        entries: root.center.history
        visible: false
    }

    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumHeight: 0

        PanelLabel {
            anchors.centerIn: parent
            width: Math.max(0, parent.width - 24)
            visible: rows.presented.length === 0
            text: Preferences.keepHistory ? "No notifications yet." : "Notification history is turned off in Settings."
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            muted: true
        }

        ColumnLayout {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            spacing: 7

            Repeater {
                model: rows.model

                NotificationSwipeRow {
                    id: entry
                    required property int index
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    visible: entry.exitProgress < 1
                        && index >= root.pageIndex * root.entriesPerPage
                        && index < (root.pageIndex + 1) * root.entriesPerPage
                    removing: !rows.liveIds.has(modelData.id)
                    onExitFinished: rows.complete(modelData.id)
                    onDismissRequested: root.center.removeFromHistory(modelData.id)

                    Item {
                        id: summary
                        width: parent.width
                        implicitHeight: 72
                        readonly property string titleText: (entry.modelData.title || "Notification") + " · " + entry.modelData.app
                        readonly property string bodyText: entry.modelData.body || ""

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            anchors.topMargin: 4
                            anchors.bottomMargin: 4
                            spacing: 8

                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                Layout.alignment: Qt.AlignVCenter
                                spacing: 2

                                PanelLabel {
                                    id: heading
                                    Layout.fillWidth: true
                                    text: summary.titleText
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }

                                PanelLabel {
                                    Layout.fillWidth: true
                                    text: Qt.formatDateTime(entry.modelData.time, "dd MMM · hh:mm")
                                    font.pixelSize: 11
                                    muted: true
                                }

                                PanelLabel {
                                    id: body
                                    Layout.fillWidth: true
                                    visible: text.length > 0
                                    text: summary.bodyText
                                    font.pixelSize: 11
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                    muted: true
                                }
                            }

                            MaterialIconButton {
                                Layout.preferredWidth: 34
                                Layout.preferredHeight: 34
                                glyph: "close"
                                label: "Clear notification from " + entry.modelData.app
                                onClicked: root.center.removeFromHistory(entry.modelData.id)
                            }
                        }

                        HoverHandler { id: summaryHover }
                        ToolTip.delay: 700
                        ToolTip.visible: summaryHover.hovered && (heading.truncated || body.truncated)
                        ToolTip.text: summary.titleText + (summary.bodyText ? "\n" + summary.bodyText : "")
                    }
                }
            }
        }
    }

    DashboardPager {
        Layout.fillWidth: true
        visible: root.pageCount > 1
        pageIndex: root.pageIndex
        pageCount: root.pageCount
        onPageRequested: index => { root.pageIndex = index }
    }
}
