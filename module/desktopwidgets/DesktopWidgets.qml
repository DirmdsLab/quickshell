pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "../../core"

Scope {
    id: root

    signal settingsRequested()
    signal workspacesRequested(ShellScreen screen)
    signal allOverlaysRequested(ShellScreen screen)

    function dismissContextMenus() {
        for (const desktop of desktops.instances)
            desktop.dismissContextMenu()
    }

    Connections {
        target: Hyprland

        function onRawEvent(event) {
            // Special workspace changes and workspace moves can change what a monitor shows.
            if (event.name === "activespecial" || event.name === "moveworkspacev2")
                Hyprland.refreshMonitors()

            // Newer Hyprland versions can report a workspace address instead of its name.
            if (event.name === "openwindow") {
                const [, workspaceName] = event.parse(4)
                if (!Hyprland.workspaces.values.some(workspace => workspace.name === workspaceName))
                    Hyprland.refreshToplevels()
            }
        }
    }

    Variants {
        id: desktops
        model: Quickshell.screens

        PanelWindow {
            id: window

            required property ShellScreen modelData
            readonly property HyprlandMonitor monitor: Hyprland.monitorFor(modelData)
            readonly property HyprlandWorkspace workspace: monitor?.activeWorkspace ?? null
            readonly property string specialWorkspaceName: monitor?.lastIpcObject.specialWorkspace?.name ?? ""
            readonly property HyprlandWorkspace specialWorkspace: specialWorkspaceName
                ? Hyprland.workspaces.values.find(workspace => workspace.name === window.specialWorkspaceName) ?? null
                : null

            readonly property bool desktopEmpty: workspace?.toplevels.values.length === 0
                && (!specialWorkspaceName || specialWorkspace?.toplevels.values.length === 0)
            readonly property var settings: Preferences.desktopClock
            readonly property bool clockActive: Preferences.desktopWidgetsVisible && desktopEmpty
            readonly property bool clockInteractive: clockActive && !revealAnimation.running && reveal === 1
            readonly property var layout: previewLayout ?? settings.layouts?.[modelData.name] ?? {}
            property var previewLayout: null
            property string editMode: ""
            property point dragStart: Qt.point(0, 0)
            property point widgetStart: Qt.point(0, 0)
            property real startScale: 1
            property real reveal: 0
            property real slideX: 0
            property real slideY: 0
            property real zoom: 1
            property bool menuOpen: false
            property point menuPosition: Qt.point(0, 0)

            screen: modelData
            anchors { top: true; right: true; bottom: true; left: true }
            // Keep the layer mapped so workspace changes only animate the clock itself.
            visible: !!monitor
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "uwu-desktop-widgets"
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region {
                // The compositor sends input here only where no higher layer or application covers the desktop.
                width: window.width
                height: window.height
            }

            function dismissContextMenu() { desktopMenu.close() }

            function slideOffset(direction) {
                switch (direction) {
                case "left": return Qt.point(-40, 0)
                case "right": return Qt.point(40, 0)
                case "bottom": return Qt.point(0, 40)
                default: return Qt.point(0, -40)
                }
            }

            function updateVisibility() {
                if (!clockActive) {
                    menuOpen = false
                    editMode = ""
                    previewLayout = null
                }
                revealAnimation.stop()
                const style = clockActive ? settings.enterAnimation : settings.exitAnimation
                const direction = clockActive ? settings.enterDirection : settings.exitDirection
                const offset = style === "slide" ? slideOffset(direction) : Qt.point(0, 0)
                const hiddenZoom = style === "zoom" ? 0.85 : 1
                const target = clockActive ? 1 : 0
                if (style === "none" || (!clockActive && reveal === 0)) {
                    reveal = target
                    slideX = 0
                    slideY = 0
                    zoom = 1
                    return
                }
                if (clockActive) {
                    slideX = offset.x
                    slideY = offset.y
                    zoom = hiddenZoom
                }
                opacityAnimation.from = reveal
                opacityAnimation.to = target
                horizontalAnimation.from = slideX
                horizontalAnimation.to = clockActive ? 0 : offset.x
                verticalAnimation.from = slideY
                verticalAnimation.to = clockActive ? 0 : offset.y
                zoomAnimation.from = zoom
                zoomAnimation.to = clockActive ? 1 : hiddenZoom
                revealAnimation.start()
            }

            function finishEdit(save) {
                if (save && previewLayout) {
                    const layouts = Object.assign({}, settings.layouts)
                    layouts[modelData.name] = {
                        right: Math.max(0, Math.round(width - clockWidget.x - clockWidget.width)),
                        top: Math.round(clockWidget.y),
                        scale: clockWidget.sizeFactor
                    }
                    Preferences.updateDesktopClock({ layouts: layouts })
                }
                previewLayout = null
                editMode = ""
            }

            onClockActiveChanged: updateVisibility()
            onWorkspaceChanged: desktopMenu.close()
            onSpecialWorkspaceNameChanged: desktopMenu.close()
            Component.onCompleted: updateVisibility()

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.RightButton
                onClicked: mouse => {
                    window.menuOpen = false
                    window.finishEdit(false)
                    root.dismissContextMenus()
                    desktopMenu.showAt(Qt.point(mouse.x, mouse.y))
                }
            }

            DesktopContextMenu {
                id: desktopMenu

                screen: window.modelData
                onWorkspacesRequested: root.workspacesRequested(window.modelData)
                onAllOverlaysRequested: root.allOverlaysRequested(window.modelData)
            }

            ParallelAnimation {
                id: revealAnimation

                component ClockAnimation: NumberAnimation {
                    target: window
                    duration: 180
                    easing.type: Easing.InOutQuad
                }

                ClockAnimation { id: opacityAnimation; property: "reveal" }
                ClockAnimation { id: horizontalAnimation; property: "slideX" }
                ClockAnimation { id: verticalAnimation; property: "slideY" }
                ClockAnimation { id: zoomAnimation; property: "zoom" }
            }

            ClockWidget {
                id: clockWidget

                settings: window.settings
                maximumTextWidth: Math.max(1, window.width - 2 * padding)
                sizeFactor: Math.max(0.5, Math.min(2, window.layout.scale ?? 1))
                width: implicitWidth
                height: implicitHeight
                x: Math.max(0, window.width - width - Math.max(0, window.layout.right ?? 32))
                y: Math.max(0, Math.min(window.height - height, window.layout.top ?? 24))
                opacity: window.reveal
                visible: window.clockActive || window.reveal > 0
                transform: [
                    Translate { x: window.slideX; y: window.slideY },
                    Scale {
                        origin.x: clockWidget.width / 2
                        origin.y: clockWidget.height / 2
                        xScale: window.zoom
                        yScale: xScale
                    }
                ]

                MouseArea {
                    property bool editingPress: false

                    anchors.fill: parent
                    enabled: window.clockInteractive
                    acceptedButtons: Qt.RightButton
                    cursorShape: window.editMode === "move" ? Qt.SizeAllCursor
                        : window.editMode === "resize" ? Qt.SizeBDiagCursor : Qt.ArrowCursor

                    onPressed: mouse => {
                        editingPress = !!window.editMode
                        if (!editingPress)
                            return
                        window.dragStart = mapToItem(window.contentItem, mouse.x, mouse.y)
                        window.widgetStart = Qt.point(window.width - clockWidget.x - clockWidget.width, clockWidget.y)
                        window.startScale = clockWidget.sizeFactor
                    }

                    onPositionChanged: mouse => {
                        if (!pressed || !editingPress || !window.editMode)
                            return
                        const point = mapToItem(window.contentItem, mouse.x, mouse.y)
                        const dx = point.x - window.dragStart.x
                        const dy = point.y - window.dragStart.y
                        window.previewLayout = window.editMode === "move"
                            ? { right: Math.max(0, window.widgetStart.x - dx), top: window.widgetStart.y + dy,
                                scale: window.startScale }
                            : { right: window.widgetStart.x, top: window.widgetStart.y,
                                scale: Math.max(0.5, Math.min(2, window.startScale + (dy - dx) / 180)) }
                    }

                    onReleased: {
                        if (editingPress)
                            window.finishEdit(true)
                    }
                    onClicked: mouse => {
                        if (!editingPress) {
                            window.menuPosition = mapToItem(window.contentItem, mouse.x, mouse.y)
                            window.menuOpen = !window.menuOpen
                        }
                    }
                    onCanceled: window.finishEdit(false)
                }
            }

            ClockMenu {
                id: menu

                visible: window.clockInteractive && window.menuOpen
                settings: window.settings
                availableHeight: Math.max(1, window.height - 16)
                width: Math.min(implicitWidth, Math.max(1, window.width - 16))
                height: implicitHeight
                x: Math.max(8, Math.min(window.menuPosition.x, window.width - width - 8))
                y: Math.max(8, Math.min(window.menuPosition.y, window.height - height - 8))
                onAdjusted: changes => Preferences.updateDesktopClock(changes)
                onCloseRequested: window.menuOpen = false
                onSettingsRequested: {
                    window.menuOpen = false
                    root.settingsRequested()
                }
                onEditRequested: mode => {
                    window.editMode = mode
                    window.menuOpen = false
                }
            }

            Text {
                visible: window.clockInteractive && !!window.editMode
                x: Math.max(8, Math.min(clockWidget.x, window.width - width - 8))
                y: clockWidget.y + clockWidget.height + height + 8 <= window.height
                    ? clockWidget.y + clockWidget.height + 8 : Math.max(0, clockWidget.y - height - 8)
                text: window.editMode === "move" ? "Right-drag the clock to move it"
                    : "Right-drag left or down to enlarge"
                color: "white"
                style: Text.Outline
                styleColor: "black"
                font.pixelSize: 14
            }
        }
    }
}
