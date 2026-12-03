import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Notifications
import "../../core"
import "../../ui"

PanelWindow {
    id: root

    required property var center
    property var notificationScreen: null
    property real reveal: center.current ? 1 : 0
    property string heading: ""
    property string body: ""
    property string app: ""
    property bool urgent: false
    readonly property var actions: center.current ? center.current.actions : []

    screen: notificationScreen
    anchors.top: true
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "uwu-notification"
    color: "transparent"
    implicitWidth: Math.max(1, Math.min(notificationScreen ? notificationScreen.width - 24 : 500, 500,
        Math.max(actions.length ? 390 : 245, 126 + titleMetrics.advanceWidth, 91 + bodyMetrics.advanceWidth)))
    implicitHeight: Math.ceil(card.height + 10)
    visible: !!notificationScreen && (!!center.current || reveal > 0)

    mask: Region {
        x: Math.round(card.x)
        y: Math.round(card.y)
        width: root.center.current ? Math.round(card.width) : 0
        height: root.center.current ? Math.round(card.height) : 0
        radius: card.radius
    }

    function updateContent() {
        const notification = center.current
        if (!notification)
            return
        heading = notification.summary || "Notification"
        body = notification.body
        app = notification.appName || "Notification"
        urgent = notification.urgency === NotificationUrgency.Critical
    }

    TextMetrics {
        id: titleMetrics
        text: root.heading
        font.pixelSize: 15
        font.weight: Font.DemiBold
    }

    TextMetrics {
        id: bodyMetrics
        text: root.body
        font.pixelSize: 13
    }

    Connections {
        target: root.center
        function onCurrentChanged() { root.updateContent() }
    }

    Connections {
        target: root.center.current
        function onSummaryChanged() { root.updateContent() }
        function onBodyChanged() { root.updateContent() }
        function onAppNameChanged() { root.updateContent() }
        function onUrgencyChanged() { root.updateContent() }
    }

    Behavior on reveal {
        NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
    }

    Rectangle {
        id: card
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(9 - (1 - root.reveal) * 22)
        width: Math.round(Math.min(parent.width, 112 + (parent.width - 112) * root.reveal))
        height: content.implicitHeight + 26
        radius: Math.min(30, height / 2)
        color: root.urgent ? Theme.errorContainer : Theme.surfaceHigh
        opacity: root.reveal
        clip: true

        HoverHandler {
            id: hover
            onHoveredChanged: root.center.hovered = hovered
        }

        ColumnLayout {
            id: content
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 16
            anchors.rightMargin: 12
            y: 13
            spacing: 6
            opacity: Math.max(0, (root.reveal - 0.35) / 0.65)

            RowLayout {
                Layout.fillWidth: true
                spacing: 11

                Rectangle {
                    Layout.preferredWidth: 38
                    Layout.preferredHeight: 38
                    radius: 19
                    color: root.urgent ? Theme.error : Theme.primaryContainer

                    Text {
                        anchors.centerIn: parent
                        text: root.urgent ? "!" : "●"
                        color: root.urgent ? Theme.surface : Theme.primaryContainerText
                        font.pixelSize: 15
                        font.bold: true
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        Layout.fillWidth: true
                        text: root.app
                        textFormat: Text.PlainText
                        color: root.urgent ? Theme.errorContainerText : Theme.surfaceVariantText
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        text: root.heading
                        textFormat: Text.PlainText
                        color: root.urgent ? Theme.errorContainerText : Theme.surfaceText
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                }

                ActionButton {
                    Layout.preferredWidth: 34
                    Layout.preferredHeight: 34
                    leftPadding: 0
                    rightPadding: 0
                    text: "×"
                    Accessible.name: "Dismiss notification"
                    onClicked: if (root.center.current) root.center.current.dismiss()
                }
            }

            Text {
                Layout.fillWidth: true
                Layout.leftMargin: 49
                visible: root.body.length > 0
                text: root.body
                textFormat: Text.PlainText
                color: root.urgent ? Theme.errorContainerText : Theme.surfaceVariantText
                wrapMode: Text.Wrap
                elide: Text.ElideRight
                maximumLineCount: 3
                font.pixelSize: 13
            }

            Flow {
                Layout.fillWidth: true
                Layout.leftMargin: 49
                visible: root.actions.length > 0
                spacing: 5

                Repeater {
                    model: root.actions
                    delegate: ActionButton {
                        required property var modelData
                        text: modelData.text || "Open"
                        width: Math.min(implicitWidth, parent.width)
                        onClicked: modelData.invoke()
                    }
                }
            }
        }
    }
}
