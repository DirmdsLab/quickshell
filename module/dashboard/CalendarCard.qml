pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../ui"

Item {
    id: root

    required property date today
    property date month: new Date(new Date().getFullYear(), new Date().getMonth(), 1)
    readonly property int firstWeekday: (month.getDay() + 6) % 7

    function stepMonth(direction) {
        month = new Date(month.getFullYear(), month.getMonth() + direction, 1)
    }

    function dateAt(index) {
        return new Date(month.getFullYear(), month.getMonth(), index - firstWeekday + 1)
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 8
        anchors.rightMargin: 8
        spacing: 5

        RowLayout {
            Layout.fillWidth: true

            MaterialIconButton {
                glyph: "back"
                label: "Previous month"
                implicitWidth: 34
                implicitHeight: 34
                onClicked: root.stepMonth(-1)
            }

            Text {
                Layout.fillWidth: true
                text: Qt.formatDate(root.month, "MMMM yyyy")
                horizontalAlignment: Text.AlignHCenter
                color: Theme.surfaceText
                font.pixelSize: 15
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            MaterialIconButton {
                glyph: "forward"
                label: "Next month"
                implicitWidth: 34
                implicitHeight: 34
                onClicked: root.stepMonth(1)
            }
        }

        GridLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: 7
            rowSpacing: 2
            columnSpacing: 2

            Repeater {
                model: ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
                Text {
                    required property string modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 26
                    horizontalAlignment: Text.AlignHCenter
                    text: modelData
                    color: Theme.surfaceVariantText
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                }
            }

            Repeater {
                model: 42

                Item {
                    id: cell
                    required property int index
                    readonly property date day: root.dateAt(index)
                    readonly property bool current: day.toDateString() === root.today.toDateString()
                    readonly property bool inMonth: day.getMonth() === root.month.getMonth()

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumWidth: 0
                    Layout.preferredWidth: 26
                    Layout.preferredHeight: 22

                    Rectangle {
                        anchors.centerIn: parent
                        width: Math.min(26, parent.width, parent.height)
                        height: width
                        radius: width / 2
                        visible: cell.current
                        color: Theme.primary
                    }

                    Text {
                        anchors.centerIn: parent
                        text: cell.day.getDate()
                        color: cell.current ? Theme.primaryText
                            : cell.inMonth ? Theme.surfaceText : Theme.outline
                        font.pixelSize: 12
                        font.weight: cell.current ? Font.DemiBold : Font.Normal
                    }
                }
            }
        }
    }
}
