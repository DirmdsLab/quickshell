pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../ui"

PanelCard {
    id: root

    property string prompt: ""
    property var options: []
    property bool allowCustom: true
    property bool submitted: false
    property string answer: ""
    readonly property real transitionProgress: transition.progress
    readonly property int optionHeight: 48
    readonly property real selectionElasticity: Preferences.panelElasticity
    readonly property var matches: {
        const terms = input.text.trim().toLowerCase().split(/\s+/)
        return options.filter(option => {
            const label = option.toLowerCase()
            return terms.every(term => label.includes(term))
        })
    }
    signal finished(bool accepted, string value)

    width: Math.max(1, Math.min(560, parent.width - 56))
    height: Math.min(parent.height, 36 + heading.implicitHeight + 12 + 52
        + (options.length ? 12 + Math.min(options.length, 6) * (optionHeight + 6) - 6 : 0))
    anchors.bottom: parent.bottom
    anchors.horizontalCenter: parent.horizontalCenter
    attachToBottom: true
    centeredOnEdge: true
    outlineFrame: false

    onOpenChanged: if (!open) finished(submitted, answer)

    function prepare(request) {
        prompt = request.prompt
        options = request.options
        allowCustom = request.allowCustom
        submitted = false
        answer = ""
        input.clear()
        resetSelection()
    }

    function focusPanel() {
        if (open)
            input.forceActiveFocus()
    }

    function resetSelection() {
        choices.currentIndex = choices.count ? 0 : -1
        choices.positionViewAtBeginning()
    }

    function submit(value) {
        if (!open)
            return
        answer = value
        submitted = true
        hide()
    }

    function acceptInput(custom) {
        if (!custom && choices.currentIndex >= 0)
            submit(matches[choices.currentIndex])
        else if (allowCustom)
            submit(input.text)
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 18
        spacing: 12

        Text {
            id: heading
            Layout.fillWidth: true
            text: root.prompt
            textFormat: Text.PlainText
            color: Theme.surfaceText
            font.pixelSize: 16
            font.weight: Font.Medium
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            MaterialSearchField {
                id: input
                Layout.fillWidth: true
                Layout.preferredHeight: 52
                font.pixelSize: 16
                placeholderText: !root.options.length ? "Type a response…"
                    : root.allowCustom ? "Search or type a response…" : "Search options…"
                onTextChanged: Qt.callLater(root.resetSelection)

                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Up || event.key === Qt.Key_Down) {
                        if (choices.count) {
                            const step = event.key === Qt.Key_Up ? -1 : 1
                            choices.currentIndex = (choices.currentIndex + step + choices.count) % choices.count
                            choices.positionViewAtIndex(choices.currentIndex, ListView.Contain)
                        }
                        event.accepted = true
                    } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                        && !input.inputMethodComposing) {
                        root.acceptInput(!!(event.modifiers & Qt.ShiftModifier) && root.allowCustom)
                        event.accepted = true
                    }
                }
            }

            MaterialIconButton {
                glyph: "check"
                label: "Confirm"
                tonal: true
                enabled: root.allowCustom || choices.currentIndex >= 0
                onClicked: root.acceptInput(false)
            }

            MaterialIconButton {
                glyph: "close"
                label: "Cancel"
                onClicked: root.hide()
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: root.options.length > 0

            ListView {
                id: choices
                anchors.fill: parent
                clip: true
                spacing: 6
                model: root.matches
                keyNavigationEnabled: false
                boundsBehavior: Flickable.StopAtBounds
                highlightFollowsCurrentItem: false

                highlight: Item {
                    id: selection

                    readonly property real rowY: choices.currentItem?.y ?? 0
                    width: choices.width
                    height: root.optionHeight
                    y: rowY
                    visible: !!choices.currentItem

                    Behavior on y {
                        id: selectionMotion
                        enabled: root.open && root.transitionProgress >= 0.995
                            && Math.abs(selectionMotion.targetValue - selection.y) <= selection.height * 3

                        NumberAnimation {
                            duration: 150 + Math.round(110 * root.selectionElasticity)
                            easing.type: root.selectionElasticity > 0 ? Easing.OutBack : Easing.OutCubic
                            easing.overshoot: 1.8 * root.selectionElasticity
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: 18
                        color: Theme.secondaryContainer
                        transform: Scale {
                            origin.y: selection.height / 2
                            yScale: 1 + root.selectionElasticity * Math.min(0.18,
                                Math.abs(selection.rowY - selection.y) / 270)
                        }
                    }
                }

                delegate: Item {
                    id: option
                    required property string modelData
                    width: choices.width
                    height: root.optionHeight
                    Accessible.role: Accessible.ListItem
                    Accessible.name: modelData
                    Accessible.onPressAction: root.submit(modelData)

                    Text {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        verticalAlignment: Text.AlignVCenter
                        text: option.modelData
                        textFormat: Text.PlainText
                        color: option.ListView.isCurrentItem ? Theme.secondaryContainerText : Theme.surfaceText
                        font.pixelSize: 15
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                        transformOrigin: Item.Left
                        scale: optionTap.pressed ? 0.97 : 1

                        Behavior on scale {
                            NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
                        }
                    }

                    TapHandler {
                        id: optionTap
                        onTapped: root.submit(option.modelData)
                    }
                }
            }

            HoverHandler {
                id: selectionPointer
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                enabled: root.open && root.transitionProgress >= 0.995

                onPointChanged: {
                    if (!selectionPointer.hovered || choices.moving)
                        return
                    const index = choices.indexAt(selectionPointer.point.position.x + choices.contentX,
                        selectionPointer.point.position.y + choices.contentY)
                    if (index >= 0)
                        choices.currentIndex = index
                }
            }

            Text {
                anchors.fill: parent
                verticalAlignment: Text.AlignVCenter
                horizontalAlignment: Text.AlignHCenter
                visible: choices.count === 0
                text: "No matching options"
                color: Theme.surfaceVariantText
                font.pixelSize: 14
            }
        }
    }
}
