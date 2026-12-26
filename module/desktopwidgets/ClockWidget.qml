pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

Item {
    id: root

    required property var settings
    property real maximumTextWidth: Infinity
    property real sizeFactor: 1
    readonly property bool cardStyle: settings.style === "iphone"
    readonly property bool compactStyle: settings.style === "compact"
    readonly property real padding: (cardStyle ? 20 : settings.background ? 12 : 0) * sizeFactor
    readonly property string clockTime: Qt.formatTime(clock.date, "HH:mm")
    readonly property string clockDate: clock.date.toLocaleDateString(Qt.locale(),
        cardStyle ? "ddd, d MMM" : compactStyle ? "d MMM yyyy" : "dddd, d MMMM yyyy")

    implicitWidth: Math.ceil(Math.max(cardStyle ? 180 * sizeFactor : 0,
        Math.max(timeLabel.implicitWidth, dateLabel.implicitWidth,
            extraLabel.visible ? Math.min(maximumTextWidth, extraLabel.implicitWidth) : 0) + 2 * padding))
    implicitHeight: Math.ceil(labels.implicitHeight + 2 * padding)

    SystemClock {
        id: clock
        enabled: root.visible
        precision: SystemClock.Minutes
    }

    Rectangle {
        anchors.fill: parent
        visible: root.settings.background
        radius: (root.cardStyle ? 30 : 14) * root.sizeFactor
        color: root.cardStyle ? "#183047" : "#d9232935"

        Rectangle {
            anchors.fill: parent
            visible: root.cardStyle
            radius: parent.radius
            gradient: Gradient {
                GradientStop { position: 0; color: "#25486a" }
                GradientStop { position: 1; color: "#101e32" }
            }
        }
    }

    Column {
        id: labels

        anchors.right: parent.right
        anchors.rightMargin: root.padding
        anchors.verticalCenter: parent.verticalCenter
        width: root.width - 2 * root.padding
        spacing: (root.cardStyle ? 4 : 2) * root.sizeFactor

        Text {
            id: timeLabel
            width: labels.width
            horizontalAlignment: root.cardStyle || root.compactStyle ? Text.AlignHCenter : Text.AlignRight
            text: root.clockTime
            color: root.settings.textColor
            font.family: root.settings.fontFamily
            font.pixelSize: Math.round((root.compactStyle ? 42 : root.cardStyle ? 54 : 64) * root.sizeFactor)
        }

        Text {
            id: dateLabel
            width: labels.width
            horizontalAlignment: root.cardStyle || root.compactStyle ? Text.AlignHCenter : Text.AlignRight
            text: root.cardStyle ? root.clockDate.toLocaleUpperCase() : root.clockDate
            color: root.settings.textColor
            font.family: root.settings.fontFamily
            font.pixelSize: Math.round((root.compactStyle ? 16 : root.cardStyle ? 17 : 22) * root.sizeFactor)
        }

        Text {
            id: extraLabel

            visible: root.settings.showExtraText && text.length > 0
            width: labels.width
            horizontalAlignment: {
                switch (root.settings.extraTextAlignment) {
                case "left": return Text.AlignLeft
                case "center": return Text.AlignHCenter
                case "right": return Text.AlignRight
                default: return dateLabel.horizontalAlignment
                }
            }
            text: root.settings.extraText
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: root.settings.textColor
            font.family: root.settings.fontFamily
            font.pixelSize: Math.round(dateLabel.font.pixelSize * 0.8)
        }
    }
}
