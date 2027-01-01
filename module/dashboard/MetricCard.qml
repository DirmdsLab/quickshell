pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../core"

Item {
    id: root

    required property string title
    required property string detail
    required property real usage
    property bool showLatestUsage: false
    property real fill: 0
    property bool ready: false
    property bool clickable: false

    signal clicked()

    implicitWidth: 148
    implicitHeight: 176

    onUsageChanged: {
        if (usage >= 0)
            fill = Math.min(100, usage)
    }

    Component.onCompleted: {
        fill = usage >= 0 ? Math.min(100, usage) : 0
        ready = true
    }

    Behavior on fill {
        enabled: root.ready
        NumberAnimation { duration: 650; easing.type: Easing.OutCubic }
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.clickable
        cursorShape: root.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.clicked()
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 4
        spacing: 3

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            Canvas {
                id: ring
                width: Math.min(parent.width, parent.height, 128)
                height: width
                anchors.centerIn: parent
                antialiasing: true

                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()

                Connections {
                    target: root
                    function onFillChanged() { ring.requestPaint() }
                    function onUsageChanged() { ring.requestPaint() }
                }
                Connections {
                    target: Theme
                    function onPrimaryChanged() { ring.requestPaint() }
                }

                onPaint: {
                    const ctx = getContext("2d")
                    const center = width / 2
                    const radius = Math.max(0, center - 6)
                    const start = Math.PI * 0.75
                    const length = Math.PI * 1.5

                    ctx.clearRect(0, 0, width, height)
                    ctx.lineWidth = 5
                    ctx.lineCap = "round"
                    ctx.strokeStyle = Theme.surfaceHighest
                    ctx.beginPath()
                    ctx.arc(center, center, radius, start, start + length, false)
                    ctx.stroke()

                    if (root.usage >= 0 && root.fill > 0) {
                        ctx.strokeStyle = Theme.primary
                        ctx.beginPath()
                        ctx.arc(center, center, radius, start, start + length * root.fill / 100, false)
                        ctx.stroke()
                    }
                }
            }

            Column {
                anchors.centerIn: ring
                spacing: 2

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.usage >= 0 ? Math.round(root.showLatestUsage ? root.usage : root.fill) + "%" : "—"
                    color: Theme.surfaceText
                    font.pixelSize: Math.min(26, Math.max(13, ring.width / 4))
                    font.weight: Font.Medium
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.title
                    color: Theme.surfaceVariantText
                    font.pixelSize: 11
                }
            }
        }

        Text {
            Layout.fillWidth: true
            Layout.minimumHeight: 20
            text: root.detail
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            wrapMode: Text.Wrap
            color: Theme.surfaceVariantText
            font.pixelSize: 11
        }
    }
}
