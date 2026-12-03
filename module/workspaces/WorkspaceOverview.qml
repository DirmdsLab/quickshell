pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import "../../core"
import "../../ui"

FocusScope {
    id: root

    property bool open: false
    property real progress: open ? 1 : 0
    property var selectedWorkspace: null
    readonly property real reveal: easeOut(phase(0, 0.83))
    readonly property real titleAnimation: easeOut(phase(0.17, 0.52))
    readonly property real pageMargin: Math.min(80, Math.max(18, width * 0.055))
    readonly property real topMargin: Math.min(73, Math.max(28, height * 0.075))

    readonly property var workspaces: Hyprland.workspaces.values.filter(workspace => workspace && workspace.name)
        .sort((left, right) => {
            const a = left.name
            const b = right.name
            const aGroup = /^\d+$/.test(a) ? 0 : isSpecial(a) ? 2 : 1
            const bGroup = /^\d+$/.test(b) ? 0 : isSpecial(b) ? 2 : 1
            return aGroup - bGroup || (aGroup === 0 ? Number(a) - Number(b) : a.localeCompare(b))
        })
    readonly property int columns: Math.max(1, Math.min(
        5, workspaces.length, Math.floor((width - 2 * pageMargin) / 285)))
    readonly property int cellWidth: Math.max(1, Math.floor(Math.min(510 * columns, width - 2 * pageMargin) / columns))
    readonly property int cellHeight: Math.max(124, Math.min(315, Math.round(cellWidth * 0.62 + 28)))
    readonly property int visibleRows: Math.max(1, Math.min(
        Math.ceil(workspaces.length / columns), Math.ceil(grid.height / cellHeight) + 1))
    readonly property int captureLimit: Math.max(1, Math.min(6, Math.floor(24 / (columns * visibleRows))))

    anchors.fill: parent
    visible: open || progress > 0
    z: 10

    function phase(start, end) {
        return Math.max(0, Math.min(1, (progress - start) / (end - start)))
    }

    function easeOut(value) {
        return 1 - Math.pow(1 - value, 3)
    }

    function show() {
        selectedWorkspace = null
        open = true
    }

    function hide() { open = false }

    function focusPanel() {
        if (open)
            grid.forceActiveFocus()
    }

    function isSpecial(name) {
        return name === "special" || name.startsWith("special:")
    }

    function selectWorkspace(workspace) {
        if (!workspace || !open)
            return
        selectedWorkspace = workspace
        switchDelay.destination = workspace
        hide()
        switchDelay.restart()
    }

    function activateWorkspace(workspace) {
        const name = workspace.name
        if (isSpecial(name)) {
            const specialName = name.startsWith("special:") ? name.slice(8) : ""
            if (Hyprland.usingLua) {
                const argument = specialName ? JSON.stringify(specialName) : ""
                Quickshell.execDetached(["hyprctl", "eval", "hl.dispatch(hl.dsp.workspace.toggle_special(" + argument + "))"])
            } else {
                Hyprland.dispatch(specialName ? "togglespecialworkspace " + specialName : "togglespecialworkspace")
            }
        } else if (!Hyprland.usingLua && !/^\d+$/.test(name) && !name.startsWith("name:")) {
            Hyprland.dispatch("workspace name:" + name)
        } else {
            workspace.activate()
        }
    }

    onOpenChanged: {
        if (!open)
            return
        Hyprland.refreshToplevels()
        Qt.callLater(() => {
            if (!root.open)
                return
            grid.currentIndex = Math.max(0, root.workspaces.findIndex(workspace => workspace.focused))
            if (grid.count > 0)
                grid.positionViewAtIndex(grid.currentIndex, GridView.Contain)
        })
    }

    Timer {
        id: switchDelay
        property var destination: null
        interval: 130
        onTriggered: {
            if (destination)
                root.activateWorkspace(destination)
            destination = null
        }
    }

    Behavior on progress {
        NumberAnimation {
            duration: root.open ? 560 : 360
            easing.type: root.open ? Easing.Linear : Easing.InOutCubic
        }
    }

    Shortcut {
        sequence: "Escape"
        context: Qt.WindowShortcut
        enabled: root.open
        onActivated: root.hide()
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.scrim
        opacity: root.phase(0, 0.64) * 0.66
    }

    Item {
        id: revealArea
        width: root.width * (0.025 + 0.975 * root.reveal)
        height: root.height * (0.025 + 0.975 * root.reveal)
        clip: true

        Rectangle {
            anchors.fill: parent
            radius: 38 * (1 - root.phase(0.42, 0.83))
            opacity: root.phase(0, 0.22)

            gradient: Gradient {
                GradientStop { position: 0; color: Theme.primaryContainer }
                GradientStop { position: 0.48; color: Theme.surfaceContainer }
                GradientStop { position: 1; color: Theme.surface }
            }
        }

        Rectangle {
            width: root.width * 0.36
            height: root.height * 1.8
            x: -width + (root.width + width) * root.phase(0.11, 0.88)
            y: -root.height * 0.4
            rotation: 14
            opacity: root.phase(0.07, 0.29) * (1 - root.phase(0.46, 0.87)) * 0.24

            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 0.52; color: Theme.primary }
                GradientStop { position: 1; color: "transparent" }
            }
        }

        Item {
            width: root.width
            height: root.height

            MouseArea {
                anchors.fill: parent
                enabled: root.open
                onClicked: root.hide()
            }

            RowLayout {
                id: header
                x: root.pageMargin - 24 * (1 - root.titleAnimation)
                y: root.topMargin
                width: root.width - 2 * root.pageMargin
                opacity: root.titleAnimation

                PanelLabel {
                    Layout.fillWidth: true
                    text: "Workspaces"
                    font.pixelSize: Math.min(58, Math.max(28, root.width * 0.035))
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                ActionButton {
                    text: root.width > 540 ? "Close  ·  Esc" : "×"
                    enabled: root.open && root.titleAnimation > 0.7
                    Accessible.name: "Close workspace overview"
                    onClicked: root.hide()
                }
            }

            Rectangle {
                x: root.pageMargin
                y: header.y + header.height + 14
                width: (root.width - 2 * root.pageMargin) * root.easeOut(root.phase(0.23, 0.78))
                height: 1
                color: Theme.outlineVariant
                opacity: root.titleAnimation
            }

            GridView {
                id: grid
                anchors.horizontalCenter: parent.horizontalCenter
                y: header.y + header.height + 31
                width: root.columns * root.cellWidth
                height: Math.max(0, root.height - y - root.topMargin * 0.55)
                visible: count > 0
                cellWidth: root.cellWidth
                cellHeight: root.cellHeight
                boundsBehavior: Flickable.StopAtBounds
                clip: true
                cacheBuffer: 0
                model: root.visible ? root.workspaces : []
                keyNavigationEnabled: true
                focus: true
                interactive: root.open && root.progress >= 0.68

                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                Keys.onReturnPressed: root.selectWorkspace(root.workspaces[currentIndex])
                Keys.onEnterPressed: root.selectWorkspace(root.workspaces[currentIndex])

                delegate: WorkspacePreview {
                    id: card
                    required property var modelData
                    required property int index

                    readonly property real stagger: 0.2 + Math.min(index, 9) * 0.032
                    readonly property real cardMotion: root.easeOut(root.phase(stagger, stagger + 0.4))
                    readonly property bool selectedForSwitch: root.selectedWorkspace === workspace

                    width: grid.cellWidth - 12
                    height: grid.cellHeight - 12
                    opacity: cardMotion
                    scale: 0.89 + 0.11 * cardMotion
                    transform: Translate {
                        x: -(1 - card.cardMotion) * 25
                        y: (1 - card.cardMotion) * 40
                    }
                    workspace: modelData
                    highlighted: selectedForSwitch || (GridView.isCurrentItem && grid.activeFocus)
                    enabled: root.open && cardMotion > 0.58
                    captureLimit: root.captureLimit
                    captureAllowed: root.visible && cardMotion > (root.open ? 0.66 : 0.23)
                        && card.y + card.height > grid.contentY && card.y < grid.contentY + grid.height
                    onClicked: root.selectWorkspace(workspace)
                }
            }

            PanelLabel {
                anchors.centerIn: parent
                visible: grid.count === 0
                opacity: root.titleAnimation
                text: "No workspaces available"
                muted: true
                font.pixelSize: 16
            }
        }
    }
}
