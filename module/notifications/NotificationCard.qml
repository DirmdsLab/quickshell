pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Notifications
import "../../core"
import "../../ui"

Rectangle {
    id: root

    property var notice: null
    property var snapshot: null
    property int stackCount: 1
    signal expandRequested()

    readonly property var displayedNotice: notice || snapshot
    readonly property bool urgent: !!displayedNotice && displayedNotice.urgency === NotificationUrgency.Critical
    readonly property var actions: displayedNotice ? displayedNotice.actions : []

    implicitHeight: content.implicitHeight + 28
    height: implicitHeight
    radius: Math.min(30, height / 2)
    color: urgent ? Theme.errorContainer : Theme.surfaceHigh
    clip: true

    ColumnLayout {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 16
        anchors.rightMargin: 14
        y: 14
        spacing: 7

        RowLayout {
            Layout.fillWidth: true
            spacing: 11

            Rectangle {
                Layout.preferredWidth: 40
                Layout.preferredHeight: 40
                radius: 20
                color: root.urgent ? Theme.error : Theme.primaryContainer

                PanelLabel {
                    anchors.centerIn: parent
                    text: root.urgent ? "!" : "●"
                    color: root.urgent ? Theme.surface : Theme.primaryContainerText
                    font.pixelSize: 15
                    font.bold: true
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 2

                PanelLabel {
                    Layout.fillWidth: true
                    text: root.displayedNotice ? root.displayedNotice.appName || "Notification" : ""
                    color: root.urgent ? Theme.errorContainerText : Theme.surfaceVariantText
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }

                PanelLabel {
                    Layout.fillWidth: true
                    text: root.displayedNotice ? root.displayedNotice.summary || "Notification" : ""
                    color: root.urgent ? Theme.errorContainerText : Theme.surfaceText
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
            }

            ActionButton {
                visible: root.stackCount > 1
                text: root.width > 400 ? root.stackCount + " notifications  ▾" : String(root.stackCount) + " ▾"
                Accessible.name: "Expand notification stack"
                onClicked: root.expandRequested()
            }

            ActionButton {
                Layout.preferredWidth: 34
                Layout.preferredHeight: 34
                leftPadding: 0
                rightPadding: 0
                text: "×"
                Accessible.name: "Hide notification banner"
                onClicked: if (root.notice) root.notice.dismiss()
            }
        }

        PanelLabel {
            Layout.fillWidth: true
            Layout.leftMargin: 51
            visible: text.length > 0
            text: root.displayedNotice ? root.displayedNotice.body : ""
            color: root.urgent ? Theme.errorContainerText : Theme.surfaceVariantText
            wrapMode: Text.Wrap
            elide: Text.ElideRight
            maximumLineCount: 3
            font.pixelSize: 13
        }

        Flow {
            Layout.fillWidth: true
            Layout.leftMargin: 51
            visible: root.actions.length > 0
            spacing: 5

            Repeater {
                model: root.actions
                delegate: ActionButton {
                    required property var modelData
                    text: modelData.text || "Open"
                    width: Math.min(implicitWidth, parent.width)
                    onClicked: if (root.notice) modelData.invoke()
                }
            }
        }
    }
}
