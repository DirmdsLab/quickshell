pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "../../core"
import "../../ui"

Scope {
    id: root

    // Only the actual wallpaper and playlist video drive clock replays.
    property string wallpaperPreview: ""
    property string wallpaperKind: ""
    property string wallpaperOutput: ""
    property bool wallpaperChanging: false
    property bool screenshotSuspended: false
    property string wallpaperModeHint: ""
    property string wallpaperModeHintOutput: ""
    property bool wallpaperModeHintVisible: false

    function showWallpaperModeHint(mode, outputName) {
        wallpaperModeHint = mode
        wallpaperModeHintOutput = outputName
        wallpaperModeHintVisible = true
        modeHintTimeout.restart()
    }

    onWallpaperChangingChanged: {
        if (wallpaperChanging) {
            modeHintTimeout.stop()
            wallpaperModeHintVisible = false
        }
    }

    Timer {
        id: modeHintTimeout
        interval: 2000
        onTriggered: root.wallpaperModeHintVisible = false
    }
    readonly property string wallpaperKey: JSON.stringify([Preferences.wallpaperActivePath, wallpaperPreview])

    signal settingsRequested()
    signal workspacesRequested(ShellScreen screen)
    signal allOverlaysRequested(ShellScreen screen)
    readonly property bool contextMenuOpen: desktops.instances.some(desktop => desktop.contextMenuOpen)

    function dismissContextMenus() {
        for (const desktop of desktops.instances)
            desktop.dismissContextMenu()
    }

    DesktopAudioSpectrum {
        id: spectrum

        active: desktops.instances.some(desktop => desktop.audioBarsActive)
        barCount: Preferences.desktopAudioBars.barCount
    }

    Timer {
        id: clientRefresh

        interval: 40
        onTriggered: Hyprland.refreshToplevels()
    }

    Connections {
        target: Hyprland

        function onRawEvent(event) {
            if (event.name === "activewindowv2" && event.data && !/^(0x)?0+$/.test(event.data)) {
                for (const desktop of desktops.instances)
                    desktop.dismissClockMenu()
            }
            if (event.name === "activespecial" || event.name === "activespecialv2") {
                const separator = event.data.lastIndexOf(",")
                if (separator < 0)
                    return
                const desktop = desktops.instances.find(entry => entry.modelData.name === event.data.slice(separator + 1))
                if (desktop) {
                    const fields = event.data.slice(0, separator).split(",")
                    desktop.specialWorkspaceOpen = fields.some(value => value !== "" && value !== "0" && value !== "0x0")
                }
            } else if (event.name === "moveworkspacev2") {
                Hyprland.refreshMonitors()
            } else if (event.name === "configreloaded") {
                for (const desktop of desktops.instances)
                    desktop.specialWorkspaceOpen = undefined
            }

            // The native model needs a client snapshot for floating state.
            if (event.name === "openwindow" || event.name === "changefloatingmode")
                clientRefresh.restart()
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
            property var specialWorkspaceOpen: undefined
            readonly property var specialWorkspaceInfo: monitor?.lastIpcObject.specialWorkspace
                ?? monitor?.lastIpcObject.special_workspace
            readonly property bool hasSpecialWorkspace: specialWorkspaceOpen
                ?? (!!specialWorkspaceInfo?.name || !!specialWorkspaceInfo?.id)

            readonly property bool desktopVisible: !!workspace && !hasSpecialWorkspace
                && !workspace.toplevels.values.some(toplevel => toplevel.lastIpcObject?.floating === false)
            readonly property bool audioBarsActive: desktopVisible && Preferences.desktopAudioBars.enabled
                && !Preferences.overlaysPaused && !root.wallpaperChanging
            readonly property var settings: Preferences.desktopClock
            // Leave desktopVisible unchanged for audio bars and other desktop
            // behavior; the global condition only controls the clock widget.
            readonly property bool clockConditionVisible: {
                if (!workspace || hasSpecialWorkspace)
                    return false
                switch (Preferences.desktopClockVisibilityMode) {
                case "empty": return workspace.toplevels.values.length === 0
                case "always": return true
                default: return desktopVisible
                }
            }
            readonly property bool clockActive: Preferences.desktopWidgetsVisible && clockConditionVisible
                && !root.wallpaperChanging
            property string displayedWallpaperKey: ""
            readonly property bool clockInteractive: !root.screenshotSuspended && clockActive && !revealAnimation.running && reveal === 1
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
            readonly property bool contextMenuOpen: desktopMenu.open || (menuOpen && clockInteractive)
            property point menuPosition: Qt.point(0, 0)

            screen: modelData
            anchors { top: true; right: true; bottom: true; left: true }
            // Keep the layer mapped so workspace changes only animate the clock itself.
            visible: !!monitor
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "uwu-desktop-widgets"
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.keyboardFocus: menu.visible && menu.colorPage ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
            mask: Region {
                // The compositor sends input here only where no higher layer or application covers the desktop.
                width: window.width
                height: window.height
            }

            function dismissClockMenu() {
                menuOpen = false
            }

            function dismissContextMenu() {
                desktopMenu.close()
                dismissClockMenu()
            }

            function slideOffset(direction) {
                switch (direction) {
                case "left": return Qt.point(-40, 0)
                case "right": return Qt.point(40, 0)
                case "bottom": return Qt.point(0, 40)
                default: return Qt.point(0, -40)
                }
            }

            function syncClockVisibility() {
                // A wallpaper change hides the widgets until the controller has
                // finished loading and revealing the new background. Reset the
                // clock animation so it can enter with the new profile's style.
                if (root.wallpaperChanging) {
                    revealAnimation.stop()
                    menuOpen = false
                    editMode = ""
                    previewLayout = null
                    reveal = 0
                    slideX = 0
                    slideY = 0
                    zoom = 1
                    return
                }
                const wallpaperChanged = displayedWallpaperKey !== root.wallpaperKey
                displayedWallpaperKey = root.wallpaperKey

                // Start the existing enter animation from its initial state, even
                // when the desktop stayed visible or the previous exit was interrupted.
                if (clockActive && wallpaperChanged) {
                    revealAnimation.stop()
                    reveal = 0
                    slideX = 0
                    slideY = 0
                    zoom = 1
                }
                updateVisibility()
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
                if (clockActive && reveal === 0) {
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

            Connections {
                target: Preferences
                function onClockWallpaperKeyChanged() {
                    window.finishEdit(false)
                    window.menuOpen = false
                }
            }

            Connections {
                target: root
                function onScreenshotSuspendedChanged() {
                    if (root.screenshotSuspended) {
                        window.dismissContextMenu()
                        desktopSelection.reset()
                        window.finishEdit(false)
                    }
                }
                function onWallpaperKeyChanged() {
                    if (window.clockActive)
                        Qt.callLater(window.syncClockVisibility)
                }
                function onWallpaperChangingChanged() {
                    if (root.wallpaperChanging)
                        window.syncClockVisibility()
                    else
                        Qt.callLater(window.syncClockVisibility)
                }
            }

            // Coalesce path, preview, and per-wallpaper preference changes before
            // reading the new wallpaper's animation and visibility settings.
            onClockActiveChanged: Qt.callLater(syncClockVisibility)
            onWorkspaceChanged: {
                dismissContextMenu()
                desktopSelection.reset()
            }
            onHasSpecialWorkspaceChanged: {
                dismissContextMenu()
                desktopSelection.reset()
            }
            Component.onCompleted: Qt.callLater(syncClockVisibility)

            Item {
                anchors.fill: parent
                z: -1
                // Also hide any remaining audio-bar fade-out during the transition.
                visible: !root.wallpaperChanging

                DesktopAudioBars {
                    anchors.fill: parent
                    active: window.audioBarsActive
                    settings: Preferences.desktopAudioBars
                    levels: spectrum.levels
                }
            }

            Rectangle {
                id: wallpaperModeIndicator
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.margins: 12
                width: 32
                height: 32
                radius: 11
                z: 1
                readonly property bool isLive: root.wallpaperModeHint === "live"
                readonly property bool shown: root.wallpaperModeHintVisible
                    && window.desktopVisible && window.workspace?.id !== 21
                    && !root.wallpaperChanging && !Preferences.overlaysPaused
                    && root.wallpaperModeHintOutput === window.modelData.name
                    && (isLive ? (root.wallpaperKind === "video" || root.wallpaperKind === "playlist")
                        : root.wallpaperKind === "image")
                opacity: shown ? 0.85 : 0
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                color: "transparent"
                Accessible.name: isLive ? "Live wallpaper" : "Image wallpaper"
                MaterialIcon {
                    anchors.centerIn: parent
                    glyph: wallpaperModeIndicator.isLive ? "wallpaper-live" : "wallpaper-image"
                    tint: Theme.surfaceText
                    size: 18
                }
            }

            DesktopSelection {
                id: desktopSelection

                anchors.fill: parent
                enabled: !root.screenshotSuspended && Preferences.desktopSelectionEnabled && !desktopMenu.open && !window.menuOpen
                selectionColor: Preferences.desktopSelectionColor
            }

            MouseArea {
                id: desktopMouse
                anchors.fill: parent
                enabled: !root.screenshotSuspended
                acceptedButtons: window.menuOpen ? (Qt.LeftButton | Qt.RightButton) : Qt.RightButton
                onPressed: mouse => {
                    if (menu.visible && menu.contains(menu.mapFromItem(desktopMouse, mouse.x, mouse.y)))
                        mouse.accepted = false
                }
                onClicked: mouse => {
                    if (mouse.button === Qt.LeftButton) {
                        window.dismissClockMenu()
                        return
                    }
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
                    duration: 240
                    easing.type: Easing.InOutCubic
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
                x: Math.max(0, window.width - width - Math.max(0, window.layout.right
                    ?? (settings.background ? 32 : defaultEdgeInset)))
                y: Math.max(0, Math.min(window.height - height, window.layout.top
                    ?? (settings.background ? 24 : defaultEdgeInset)))
                opacity: window.reveal
                visible: !root.wallpaperChanging && (window.clockActive || window.reveal > 0)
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
