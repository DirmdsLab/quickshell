pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "../../core"
import "../../ui"

Item {
    id: root

    required property date today
    property date month: new Date(new Date().getFullYear(), new Date().getMonth(), 1)
    property bool detailOpen: false
    property date selected: new Date()
    property bool loadingNote: false
    property string highlightedKey: ""
    readonly property int firstWeekday: month.getDay()
    readonly property string selectedKey: detailOpen ? store.keyFor(selected) : ""

    function stepMonth(direction) {
        month = new Date(month.getFullYear(), month.getMonth() + direction, 1)
    }

    function goToday() {
        month = new Date(today.getFullYear(), today.getMonth(), 1)
    }

    function dateAt(index) {
        return new Date(month.getFullYear(), month.getMonth(), index - firstWeekday + 1)
    }

    function activate(day) {
        const key = store.keyFor(day)
        if (key === highlightedKey)
            openDay(day)
        else
            highlightedKey = key
    }

    function openDay(day) {
        highlightedKey = store.keyFor(day)
        selected = new Date(day.getFullYear(), day.getMonth(), day.getDate())
        month = new Date(day.getFullYear(), day.getMonth(), 1)
        loadingNote = true
        noteEdit.text = store.entry(store.keyFor(selected)).note
        loadingNote = false
        timeField.text = ""
        titleField.text = ""
        detailOpen = true
    }

    function plural(value, unit) {
        return value + " " + unit + (value === 1 ? "" : "s")
    }

    function relativeLabel(target, now) {
        const start = new Date(target.getFullYear(), target.getMonth(), target.getDate())
        const todayStart = new Date(now.getFullYear(), now.getMonth(), now.getDate())
        if (start.getTime() === todayStart.getTime())
            return "Today"
        const difference = start.getTime() - now.getTime()
        const minutes = Math.floor(Math.abs(difference) / 60000)
        const days = Math.floor(minutes / 1440)
        const hours = Math.floor(minutes / 60) % 24
        const rest = minutes % 60
        const parts = []
        if (days > 0)
            parts.push(plural(days, "day"))
        if (hours > 0)
            parts.push(plural(hours, "hour"))
        if (days === 0 && hours === 0)
            parts.push(plural(rest, "minute"))
        return parts.join(" ") + (difference > 0 ? " left" : " ago")
    }

    function submitAgenda() {
        const title = titleField.text.trim()
        if (!title)
            return
        if (!timeField.acceptableInput) {
            timeField.forceActiveFocus()
            return
        }
        let time = timeField.text
        if (time) {
            const parts = time.split(":")
            time = parts[0].padStart(2, "0") + ":" + parts[1]
        }
        store.addAgenda(selectedKey, time, title)
        titleField.text = ""
        timeField.text = ""
    }

    CalendarStore { id: store }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 8
        anchors.rightMargin: 8
        spacing: 5
        visible: !root.detailOpen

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

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.RightButton
                    onClicked: root.goToday()
                }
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
                model: ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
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
                    readonly property bool highlighted: store.keyFor(day) === root.highlightedKey
                    readonly property bool marked: store.hasEntry(store.keyFor(day))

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
                        visible: cell.current || cell.highlighted || area.containsMouse
                        color: cell.current ? Theme.primary : Theme.surfaceHigh
                        border.width: cell.highlighted ? 2 : 0
                        border.color: cell.current ? Theme.primaryText : Theme.primary
                    }

                    Text {
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: cell.marked ? -2 : 0
                        text: cell.day.getDate()
                        color: cell.current ? Theme.primaryText
                            : cell.inMonth ? Theme.surfaceText : Theme.outline
                        font.pixelSize: 12
                        font.weight: cell.current ? Font.DemiBold : Font.Normal
                    }

                    Rectangle {
                        visible: cell.marked
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 2
                        width: 4
                        height: 4
                        radius: 2
                        color: cell.current ? Theme.primaryText : Theme.primary
                    }

                    MouseArea {
                        id: area
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.activate(cell.day)
                    }
                }
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 8
        anchors.rightMargin: 8
        spacing: 5
        visible: root.detailOpen

        RowLayout {
            Layout.fillWidth: true
            spacing: 4

            MaterialIconButton {
                glyph: "back"
                label: "Back to calendar"
                implicitWidth: 34
                implicitHeight: 34
                onClicked: root.detailOpen = false
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                Text {
                    Layout.fillWidth: true
                    text: Qt.formatDate(root.selected, "dddd, d MMMM yyyy")
                    color: Theme.surfaceText
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                Text {
                    Layout.fillWidth: true
                    text: root.relativeLabel(root.selected, root.today)
                    color: Theme.primary
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }
            }
        }

        Text {
            text: "Notes"
            color: Theme.surfaceVariantText
            font.pixelSize: 10
            font.weight: Font.DemiBold
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 48
            radius: 12
            color: Theme.surfaceContainer
            border.width: noteEdit.activeFocus ? 2 : 1
            border.color: noteEdit.activeFocus ? Theme.primary : Theme.outlineVariant

            Flickable {
                id: noteFlick
                anchors.fill: parent
                anchors.margins: 2
                clip: true
                contentWidth: width
                contentHeight: noteEdit.implicitHeight
                boundsBehavior: Flickable.StopAtBounds

                TextArea.flickable: TextArea {
                    id: noteEdit
                    wrapMode: TextArea.Wrap
                    padding: 6
                    leftPadding: 8
                    rightPadding: 8
                    color: Theme.surfaceText
                    placeholderText: "Write a note…"
                    placeholderTextColor: Theme.surfaceVariantText
                    selectionColor: Theme.primary
                    selectedTextColor: Theme.primaryText
                    font.pixelSize: 12
                    background: null
                    onTextChanged: if (!root.loadingNote && root.detailOpen) store.setNote(root.selectedKey, text)
                }
            }
        }

        Text {
            readonly property int count: store.entry(root.selectedKey).agendas.length
            text: count > 0 ? "Agenda (" + count + ")" : "Agenda"
            color: Theme.surfaceVariantText
            font.pixelSize: 10
            font.weight: Font.DemiBold
        }

        ListView {
            id: agendaList
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 30
            clip: true
            spacing: 3
            boundsBehavior: Flickable.StopAtBounds
            model: store.entry(root.selectedKey).agendas

            delegate: Rectangle {
                id: agendaRow
                required property var modelData
                width: ListView.view.width
                height: 28
                radius: 10
                color: Theme.surfaceContainer

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 2
                    spacing: 8

                    Text {
                        Layout.preferredWidth: 46
                        text: agendaRow.modelData.time || "All day"
                        color: Theme.primary
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        text: agendaRow.modelData.title
                        textFormat: Text.PlainText
                        color: Theme.surfaceText
                        font.pixelSize: 12
                        elide: Text.ElideRight
                    }

                    MaterialIconButton {
                        glyph: "close"
                        label: "Delete agenda"
                        implicitWidth: 24
                        implicitHeight: 24
                        onClicked: store.removeAgenda(root.selectedKey, agendaRow.modelData.id)
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                visible: agendaList.count === 0
                text: "No agenda for this day"
                color: Theme.surfaceVariantText
                font.pixelSize: 11
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 5

            EntryField {
                id: timeField
                Layout.preferredWidth: 66
                implicitHeight: 32
                padding: 8
                placeholderText: "HH:mm"
                maximumLength: 5
                font.pixelSize: 12
                validator: RegularExpressionValidator { regularExpression: /^(([01]?\d|2[0-3]):[0-5]\d)?$/ }
                onAccepted: titleField.forceActiveFocus()
            }

            EntryField {
                id: titleField
                Layout.fillWidth: true
                implicitHeight: 32
                padding: 8
                placeholderText: "Add agenda"
                font.pixelSize: 12
                onAccepted: root.submitAgenda()
            }

            ActionButton {
                text: "Add"
                primaryAction: true
                implicitHeight: 32
                topPadding: 4
                bottomPadding: 4
                enabled: titleField.text.trim().length > 0
                onClicked: root.submitAgenda()
            }
        }
    }
}
