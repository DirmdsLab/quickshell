pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import "../../ui"

FocusScope {
    id: root

    property bool open: false
    property var workspace: null
    required property var entries
    property rect mouth: Qt.rect(0, 0, 118, 25)
    property real progress: open ? 1 : 0
    readonly property real sideMargin: Math.min(84, Math.max(18, width * 0.06))
    readonly property real topMargin: Math.min(56, Math.max(22, height * 0.065))
    readonly property int columns: Math.max(1, Math.min(4, entries.length,
        Math.floor((width - 2 * sideMargin) / 292)))
    readonly property int cellWidth: Math.max(1, Math.floor(
        Math.min(570 * columns, width - 2 * sideMargin) / columns))
    readonly property int cellHeight: Math.max(120, Math.min(338, Math.round(cellWidth * 0.65 + 24)))

    signal windowSelected(var window)

    anchors.fill: parent
    z: 2
    visible: open || progress > 0

    function showFor(workspace, mouth) {
        root.workspace = workspace
        root.mouth = mouth
        open = true
        Qt.callLater(() => {
            if (!root.open)
                return
            cards.currentIndex = 0
            cards.positionViewAtBeginning()
            cards.forceActiveFocus()
        })
    }

    function dismiss() { open = false }

    function selectCurrent() {
        const window = entries[cards.currentIndex]
        if (open && window)
            windowSelected(window)
    }

    onProgressChanged: {
        if (!open && progress <= 0)
            workspace = null
    }

    onEntriesChanged: {
        if (open && entries.length === 0)
            dismiss()
    }

    Behavior on progress {
        NumberAnimation {
            duration: root.open ? 400 : 330
            easing.type: Easing.InOutSine
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton
        onClicked: root.dismiss()
    }

    MagicLamp {
        anchors.fill: parent
        progress: root.progress
        mouth: root.mouth

        GridView {
            id: cards

            anchors.horizontalCenter: parent.horizontalCenter
            y: root.topMargin
            width: root.columns * root.cellWidth
            height: Math.max(0, root.height - y - root.topMargin * 0.55)
            cellWidth: root.cellWidth
            cellHeight: root.cellHeight
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            cacheBuffer: 0
            model: root.visible ? root.entries : []
            keyNavigationEnabled: true
            interactive: root.open && root.progress >= 0.995

            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            Keys.onReturnPressed: root.selectCurrent()
            Keys.onEnterPressed: root.selectCurrent()

            delegate: WindowPreview {
                id: card
                required property var modelData
                required property int index

                windowEntry: modelData
                width: cards.cellWidth - 12
                height: cards.cellHeight - 12
                enabled: root.open && root.progress >= 0.995
                selected: GridView.isCurrentItem && cards.activeFocus
                captureAllowed: root.visible && root.progress > 0.34
                    && card.y + card.height > cards.contentY && card.y < cards.contentY + cards.height

                onHoveredChanged: if (hovered) cards.currentIndex = index
                onClicked: root.windowSelected(windowEntry)
            }
        }
    }
}
