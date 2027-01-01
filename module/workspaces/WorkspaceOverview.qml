pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "../../core"
import "../../ui"

FocusScope {
    id: root

    property bool open: false
    property bool presenting: false
    property bool dragging: false
    property point dragPosition
    property real progress: presenting ? 1 : 0
    property var outputScreen: null
    property var backdropScreen: null
    readonly property real blurAmount: Preferences.workspaceBlur / 100
    property var selectedWorkspace: null
    property int selectedIndex: 0
    property string sourceMonitor: ""
    readonly property real backdropOpacity: Preferences.workspaceOpacity / 100
    readonly property color backdropColor: {
        const index = Math.max(0, Preferences.workspaceBlues.indexOf(Preferences.workspaceBlue))
        const base = Theme.modeColor(["#86C9EF", "#7CAFFF", "#9FAEFB", "#78A6FF"][index],
            ["#165278", "#173C78", "#26377D", "#16439A"][index])
        return Theme.glassColor(base, 0.25, 1)
    }
    readonly property real contentFade: Math.max(0, Math.min(1, progress / 0.3))
    readonly property real pageMargin: Math.min(80, Math.max(18, width * 0.055))
    readonly property real topMargin: Math.min(52, Math.max(22, height * 0.06))

    readonly property var listedWorkspaces: Hyprland.workspaces.values.filter(workspace => workspace && workspace.name)
    readonly property var regularWorkspaces: listedWorkspaces.filter(workspace => !workspaceSwitch.isSpecial(workspace.name))
        .sort((left, right) => {
            const a = left.name
            const b = right.name
            const aNumeric = /^\d+$/.test(a)
            const bNumeric = /^\d+$/.test(b)
            if (aNumeric && bNumeric)
                return Number(a) - Number(b)
            if (aNumeric !== bNumeric)
                return aNumeric ? -1 : 1
            return a.localeCompare(b)
        })
    readonly property var specialWorkspaces: listedWorkspaces.filter(workspace => workspaceSwitch.isSpecial(workspace.name))
        .sort((left, right) => left.name.localeCompare(right.name))
    readonly property var workspaces: regularWorkspaces.concat(specialWorkspaces)
    readonly property var regularTiles: regularWorkspaces.concat([null])
    readonly property var tiles: regularTiles.concat(specialWorkspaces)
    readonly property int columns: Math.max(1, Math.min(5, Math.max(regularTiles.length, specialWorkspaces.length),
        Math.floor((width - 2 * pageMargin) / 285)))
    readonly property int cellWidth: Math.max(1, Math.floor(Math.min(510 * columns, width - 2 * pageMargin) / columns))
    readonly property int cellHeight: Math.max(124, Math.min(315, Math.round(cellWidth * 0.62 + 28)))
    readonly property var rows: {
        const result = []
        const groups = [regularTiles, specialWorkspaces]
        let firstIndex = 0
        for (const group of groups) {
            if (group.length === 0)
                continue
            if (result.length > 0)
                result.push({ divider: true, workspaces: [], firstIndex: firstIndex })
            for (let index = 0; index < group.length; index += columns)
                result.push({ divider: false, workspaces: group.slice(index, index + columns),
                    firstIndex: firstIndex + index })
            firstIndex += group.length
        }
        return result
    }
    readonly property int visibleRows: Math.max(1, Math.min(
        rows.filter(row => !row.divider).length, Math.ceil(board.height / cellHeight) + 1))
    readonly property int captureLimit: Math.max(1, Math.min(6, Math.floor(24 / (columns * visibleRows))))

    anchors.fill: parent
    visible: open || progress > 0
    z: 10

    function show() {
        selectedWorkspace = null
        open = true

        if (progress > 0 || blurAmount <= 0 || !outputScreen || GraphicsInfo.api === GraphicsInfo.Software) {
            presenting = true
            return
        }

        // Capture one clean frame before the overlay enters the output.
        backdropTimeout.restart()
        backdropScreen = outputScreen
    }

    function hide() {
        open = false
        dragging = false
        presenting = false
        backdropTimeout.stop()
        if (progress <= 0)
            backdropScreen = null
    }

    onProgressChanged: {
        if (!open && progress <= 0)
            backdropScreen = null
    }

    function focusPanel() {
        if (open && !windowPreview.open)
            board.forceActiveFocus()
    }

    function scrollToSelection() {
        const row = rows.findIndex(row => selectedIndex >= row.firstIndex
            && selectedIndex < row.firstIndex + row.workspaces.length)
        if (row >= 0)
            board.positionViewAtIndex(row, ListView.Contain)
    }

    function moveSelection(horizontal, vertical) {
        const relativeRows = rows.filter(row => !row.divider)
        const currentRow = relativeRows.findIndex(row => selectedIndex >= row.firstIndex
            && selectedIndex < row.firstIndex + row.workspaces.length)
        if (vertical !== 0 && currentRow >= 0) {
            const nextRow = relativeRows[currentRow + vertical]
            if (nextRow) {
                const column = selectedIndex - relativeRows[currentRow].firstIndex
                selectedIndex = nextRow.firstIndex + Math.min(column, nextRow.workspaces.length - 1)
            }
        } else {
            selectedIndex = Math.max(0, Math.min(tiles.length - 1, selectedIndex + horizontal))
        }
        scrollToSelection()
    }

    function windowsFor(workspace) {
        return workspace ? workspace.toplevels.values.filter(window =>
            window && window.lastIpcObject?.mapped !== false) : []
    }

    function openWindowPreview(card) {
        if (open && card.windows.length > 1) {
            selectedIndex = card.workspaceIndex
            const openingWidth = Math.min(210, card.width * 0.77)
            const corner = card.mapToItem(root, (card.width - openingWidth) / 2, card.height * 0.28)
            windowPreview.showFor(card.workspace,
                Qt.rect(corner.x, corner.y, openingWidth, Math.min(52, card.height * 0.26)))
        }
    }

    function selectWorkspace(workspace, window) {
        if (!workspace || !open)
            return
        selectedWorkspace = workspace
        switchDelay.name = workspace.name
        switchDelay.monitorName = workspace.monitor?.name || ""
        switchDelay.windowAddress = window?.address || window?.lastIpcObject?.address || ""
        hide()
        switchDelay.restart()
    }

    function switchTo(name, windowAddress) {
        const workspace = workspaces.find(entry => entry.name === name || "name:" + entry.name === name)
        if (open) {
            switchDelay.stop()
            hide()
        }
        workspaceSwitch.switchTo(name, workspace?.monitor?.name || "", sourceMonitor, windowAddress)
    }

    function focusEmptyWorkspace() {
        if (!open)
            return
        switchDelay.stop()
        hide()
        workspaceSwitch.switchTo("empty", sourceMonitor, sourceMonitor, "", true)
    }

    function activateTile(workspace) {
        if (workspace === null)
            focusEmptyWorkspace()
        else
            selectWorkspace(workspace)
    }

    function finishDrag(windowAddress) {
        const point = board.mapFromItem(root, dragPosition)
        if (open && progress >= 0.995 && windowAddress && point.x >= 0 && point.x < board.width
                && point.y >= 0 && point.y < board.height) {
            const contentPoint = board.mapToItem(board.contentItem, point)
            const row = board.itemAt(contentPoint.x, contentPoint.y)
            const card = row?.cardAt(contentPoint)
            if (card)
                workspaceSwitch.moveWindowTo(windowAddress, card.workspace)
        }
        hide()
    }

    onTilesChanged: selectedIndex = Math.max(0, Math.min(selectedIndex, tiles.length - 1))

    onOpenChanged: {
        if (!open)
            return
        windowPreview.dismiss()
        Hyprland.refreshToplevels()
        Qt.callLater(() => {
            if (!root.open)
                return
            root.selectedIndex = Math.max(0, root.tiles.findIndex(workspace => workspace?.focused))
            root.scrollToSelection()
        })
    }

    onVisibleChanged: {
        if (!visible)
            windowPreview.dismiss()
    }

    WorkspaceSwitch { id: workspaceSwitch }

    Timer {
        id: backdropTimeout
        interval: 220
        onTriggered: {
            // Let the overview open even when the compositor cannot capture the output.
            root.backdropScreen = null
            if (root.open)
                root.presenting = true
        }
    }

    ScreencopyView {
        id: desktopFrame
        anchors.fill: parent
        captureSource: root.backdropScreen
        live: false
        paintCursor: false
        visible: false
        layer.enabled: !!root.backdropScreen
        layer.smooth: true
        layer.textureSize: Qt.size(Math.max(1, Math.min(1920, Math.round(width))),
            Math.max(1, Math.min(1080, Math.round(height))))

        onHasContentChanged: {
            if (hasContent && root.open && backdropTimeout.running) {
                backdropTimeout.stop()
                root.presenting = true
            }
        }
    }

    Timer {
        id: switchDelay
        property string name: ""
        property string monitorName: ""
        property string windowAddress: ""
        interval: 130
        onTriggered: workspaceSwitch.switchTo(name, monitorName, root.sourceMonitor, windowAddress)
    }

    Timer {
        interval: 16
        repeat: true
        running: root.dragging && root.progress >= 0.995 && board.visible && board.contentHeight > board.height
        onTriggered: {
            const point = board.mapFromItem(root, root.dragPosition)
            if (point.x < 0 || point.x >= board.width || point.y < 0 || point.y >= board.height)
                return
            const direction = point.y < 36 ? -1 : point.y >= board.height - 36 ? 1 : 0
            if (direction)
                board.contentY = Math.max(board.originY,
                    Math.min(board.originY + board.contentHeight - board.height, board.contentY + direction * 12))
        }
    }

    Behavior on progress {
        NumberAnimation {
            duration: root.open ? 560 : 480
            easing.type: Easing.InOutSine
        }
    }

    Shortcut {
        sequence: "Escape"
        context: Qt.WindowShortcut
        enabled: root.open
        autoRepeat: false
        onActivated: {
            if (windowPreview.open)
                windowPreview.dismiss()
            else
                root.hide()
        }
    }

    MagicLamp {
        anchors.fill: parent
        progress: root.progress
        mouth: Qt.rect(0, 0, Math.min(122, root.width * 0.24), Math.min(24, root.height * 0.07))
        clip: true

        Loader {
            anchors.fill: parent
            active: desktopFrame.hasContent && root.blurAmount > 0

            sourceComponent: MultiEffect {
                source: desktopFrame
                blurEnabled: true
                blur: root.blurAmount
                blurMax: 48
                autoPaddingEnabled: false
            }
        }

        Rectangle {
            anchors.fill: parent
            opacity: root.backdropOpacity

            gradient: Gradient {
                GradientStop { position: 0; color: Qt.lighter(root.backdropColor, 1.18) }
                GradientStop { position: 0.52; color: root.backdropColor }
                GradientStop { position: 1; color: Qt.darker(root.backdropColor, 1.22) }
            }
        }

        Item {
            id: workspacePage
            width: root.width
            height: root.height
            enabled: root.open && !windowPreview.open
            visible: windowPreview.progress < 1
            opacity: 1 - windowPreview.progress

            MouseArea {
                anchors.fill: parent
                enabled: root.open && !root.dragging
                onClicked: root.hide()
            }

            ListView {
                id: board
                anchors.horizontalCenter: parent.horizontalCenter
                y: root.topMargin
                width: root.columns * root.cellWidth
                height: Math.max(0, root.height - y - root.topMargin * 0.55)
                visible: count > 0
                boundsBehavior: Flickable.StopAtBounds
                clip: true
                cacheBuffer: 0
                model: root.visible ? root.rows : []
                keyNavigationEnabled: false
                focus: true
                interactive: root.open && root.progress >= 0.995 && !windowPreview.open && !root.dragging

                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                Keys.onLeftPressed: root.moveSelection(-1, 0)
                Keys.onRightPressed: root.moveSelection(1, 0)
                Keys.onUpPressed: root.moveSelection(0, -1)
                Keys.onDownPressed: root.moveSelection(0, 1)
                Keys.onReturnPressed: root.activateTile(root.tiles[root.selectedIndex])
                Keys.onEnterPressed: root.activateTile(root.tiles[root.selectedIndex])

                delegate: Item {
                    id: boardRow
                    required property var modelData

                    width: board.width
                    height: modelData.divider ? 28 : root.cellHeight

                    function cardAt(point) {
                        const x = point.x - boardRow.x
                        const y = point.y - boardRow.y
                        const card = workspaceCards.itemAt(Math.floor(x / root.cellWidth))
                        return card && x >= card.x && x < card.x + card.width && y >= 0 && y < card.height
                            ? card : null
                    }

                    Rectangle {
                        visible: boardRow.modelData.divider
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        height: 1
                        color: Theme.surfaceText
                        opacity: root.contentFade * 0.4
                    }

                    Row {
                        spacing: 12
                        Repeater {
                            id: workspaceCards
                            model: boardRow.modelData.workspaces

                            delegate: WorkspacePreview {
                                id: card
                                required property var modelData
                                required property int index

                                readonly property int workspaceIndex: boardRow.modelData.firstIndex + index

                                width: root.cellWidth - 12
                                height: root.cellHeight - 12
                                workspace: modelData
                                addWorkspace: modelData === null
                                windows: root.windowsFor(workspace)
                                highlighted: (!!workspace && root.selectedWorkspace === workspace)
                                    || (!root.dragging && workspaceIndex === root.selectedIndex && board.activeFocus)
                                dropTarget: root.dragging && root.progress >= 0.995 && !!board && !!boardRow
                                    && root.dragPosition.x >= board.x + card.x
                                    && root.dragPosition.x < board.x + card.x + card.width
                                    && root.dragPosition.y >= board.y && root.dragPosition.y < board.y + board.height
                                    && root.dragPosition.y >= board.y + boardRow.y - board.contentY
                                    && root.dragPosition.y < board.y + boardRow.y - board.contentY + card.height
                                enabled: root.progress >= 0.995 && !root.dragging
                                captureLimit: root.captureLimit
                                captureAllowed: !!board && !!boardRow && workspacePage.visible && windowPreview.progress < 0.65
                                    && root.progress > 0.34
                                    && boardRow.y + card.height > board.contentY
                                    && boardRow.y < board.contentY + board.height
                                onClicked: root.activateTile(workspace)
                                onWindowMenuRequested: root.openWindowPreview(card)
                            }
                        }
                    }
                }
            }

        }

        Item {
            width: root.width
            height: root.height
            enabled: root.open

            WorkspaceWindowMenu {
                id: windowPreview
                entries: root.windowsFor(windowPreview.workspace)
                onWindowSelected: window => root.selectWorkspace(windowPreview.workspace, window)
                onOpenChanged: {
                    if (!open && root.open)
                        Qt.callLater(root.focusPanel)
                }
            }
        }
    }
}
