pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import "../../core"
import "../../ui"

PanelCard {
    id: root

    readonly property var workspaces: Hyprland.workspaces.values.filter(workspace => workspace && workspace.name)
        .sort((left, right) => {
            const a = left.name
            const b = right.name
            const aGroup = /^\d+$/.test(a) ? 0 : isSpecial(a) ? 2 : 1
            const bGroup = /^\d+$/.test(b) ? 0 : isSpecial(b) ? 2 : 1
            return aGroup - bGroup || (aGroup === 0 ? Number(a) - Number(b) : a.localeCompare(b))
        })
    readonly property int columns: Math.max(1, Math.min(width >= 570 ? 3 : width >= 380 ? 2 : 1, workspaces.length))
    readonly property int rowCount: Math.ceil(workspaces.length / columns)
    readonly property int cellHeight: width >= 380 ? 168 : 148

    attachToLeft: true
    width: parent ? Math.min(680, parent.width - 12) : 680
    height: Math.min(parent ? parent.height - 12 : 540, 540, 72 + Math.max(55, rowCount * cellHeight))
    anchors.top: parent.top
    anchors.left: parent.left
    anchors.topMargin: -(height + edgeCurve) * (1 - progress)

    function isSpecial(name) {
        return name === "special" || name.startsWith("special:")
    }

    function selectWorkspace(workspace) {
        if (!workspace || !open)
            return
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
        grid.currentIndex = Math.max(0, workspaces.findIndex(workspace => workspace.focused))
    }

    Timer {
        id: switchDelay
        property var destination: null
        interval: 80
        onTriggered: {
            if (destination)
                root.activateWorkspace(destination)
            destination = null
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 3

            PanelLabel {
                Layout.fillWidth: true
                text: "Workspaces"
                font.pixelSize: 23
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            ActionButton {
                text: "×"
                Accessible.name: "Close workspace overview"
                onClicked: root.hide()
            }
        }

        GridView {
            id: grid
            Layout.fillHeight: true
            Layout.fillWidth: true
            visible: count > 0
            cellWidth: Math.floor(width / root.columns)
            cellHeight: root.cellHeight
            clip: true
            cacheBuffer: 0
            model: root.visible ? root.workspaces : []
            keyNavigationEnabled: true
            focus: true

            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            Keys.onReturnPressed: root.selectWorkspace(root.workspaces[currentIndex])
            Keys.onEnterPressed: root.selectWorkspace(root.workspaces[currentIndex])

            delegate: WorkspacePreview {
                id: card
                required property var modelData

                width: grid.cellWidth - 8
                height: grid.cellHeight - 8
                workspace: modelData
                highlighted: GridView.isCurrentItem && grid.activeFocus
                captureAllowed: root.open && card.y + card.height > grid.contentY
                    && card.y < grid.contentY + grid.height
                onClicked: root.selectWorkspace(workspace)
            }
        }

        PanelLabel {
            Layout.fillHeight: true
            Layout.fillWidth: true
            visible: grid.count === 0
            text: "No workspaces available"
            muted: true
            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: Text.AlignHCenter
        }
    }
}
