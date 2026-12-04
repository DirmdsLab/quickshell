pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../core"

Rectangle {
    id: root

    required property string title
    required property string detail
    required property real usage
    property bool showLatestUsage: false
    property real fill: 0

    implicitWidth: 148
    implicitHeight: 220
    radius: 22
    color: Theme.surfaceLow

    onUsageChanged: {
        if (usage >= 0)
            fill = Math.min(100, usage)
    }

    Behavior on fill {
        NumberAnimation { duration: 650; easing.type: Easing.OutCubic }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 7

        Text {
            Layout.fillWidth: true
            text: root.title
            horizontalAlignment: Text.AlignHCenter
            color: Theme.surfaceText
            font.pixelSize: 14
            font.weight: Font.DemiBold
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            Canvas {
                id: ring
                width: Math.min(parent.width, parent.height, 108)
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
                    function onDarkChanged() { ring.requestPaint() }
                }

                onPaint: {
                    const ctx = getContext("2d")
                    const center = width / 2
                    const radius = Math.max(0, center - 6)
                    const start = Math.PI * 0.75
                    const length = Math.PI * 1.5

                    ctx.clearRect(0, 0, width, height)
                    ctx.lineWidth = 7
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

            Text {
                anchors.centerIn: ring
                text: root.usage >= 0 ? Math.round(root.showLatestUsage ? root.usage : root.fill) + "%" : "—"
                color: Theme.surfaceText
                font.pixelSize: Math.min(23, Math.max(13, ring.width / 4))
                font.weight: Font.DemiBold
            }
        }

        Text {
            Layout.fillWidth: true
            Layout.minimumHeight: 30
            text: root.detail
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            wrapMode: Text.Wrap
            color: Theme.surfaceVariantText
            font.pixelSize: 11
        }
    }
}
