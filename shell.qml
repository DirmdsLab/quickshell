pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

import "core"
import "module"
import "module/dashboard"
import "module/desktopwidgets"
import "module/settings"
import "module/notifications"
import "module/wallpaper"
import "ipc"

ShellRoot {
    id: root

    property var activeOverlay: null
    property var toastScreen: null
    property string draggedWindow: ""
    property point dragPosition
    property var dragOverlay: null
    readonly property var preferredOverlay: {
        const focused = Hyprland.focusedMonitor
        const windows = overlays.instances
        return focused ? windows.find(window => window.screen?.name === focused.name) || windows[0]
            : windows[0]
    }
    readonly property var commandOverlay: activeOverlay?.hasActiveInteraction ? activeOverlay : preferredOverlay

    function overlayForScreen(screen) {
        return overlays.instances.find(window => window.screen === screen)
    }

    function overlayAt(position) {
        return overlays.instances.find(window => {
            const screen = window.modelData
            return screen && position.x >= screen.x && position.x < screen.x + screen.width
                && position.y >= screen.y && position.y < screen.y + screen.height
        })
    }

    function openWorkspaceDrag(overlay, viaCorner) {
        if (overlay && overlay.showWorkspaceDrag(dragPosition, viaCorner))
            dragOverlay = overlay
    }

    function finishWorkspaceDrag(drop) {
        if (dragOverlay)
            dragOverlay.finishWorkspaceDrag(drop ? draggedWindow : "", dragPosition)
        dragOverlay = null
        draggedWindow = ""
    }

    function showWorkspaces(toggle) {
        if (draggedWindow) {
            openWorkspaceDrag(dragOverlay || overlayAt(dragPosition), false)
        } else if (commandOverlay) {
            if (toggle)
                commandOverlay.toggleMenu("workspaces")
            else
                commandOverlay.openMenu("workspaces", false)
        }
    }

    Connections {
        target: Hyprland

        function onRawEvent(event) {
            if (event.name === "configreloaded" || (event.name === "closewindow"
                    && event.data.toLowerCase().replace(/^0x/, "") === root.draggedWindow)) {
                root.finishWorkspaceDrag(false)
                return
            }
            if (event.name !== "custom")
                return
            if (event.data === "uwu-wallpaper-next" || event.data === "uwu-wallpaper-previous") {
                wallpapers.move(event.data === "uwu-wallpaper-next" ? 1 : -1)
                return
            }
            if (!event.data.startsWith("uwu-workspace-drag,"))
                return

            const [, phase, address, x, y] = event.data.split(",")
            const window = address?.toLowerCase().replace(/^0x/, "")
            if (!/^[a-f0-9]+$/.test(window || "") || !x || !y
                    || !Number.isFinite(Number(x)) || !Number.isFinite(Number(y)))
                return

            if (phase === "begin") {
                root.finishWorkspaceDrag(false)
                root.draggedWindow = window
            }
            if (window !== root.draggedWindow)
                return

            root.dragPosition = Qt.point(Number(x), Number(y))
            if (phase === "end" || phase === "cancel") {
                root.finishWorkspaceDrag(phase === "end")
            } else if (root.dragOverlay) {
                root.dragOverlay.updateWorkspaceDrag(root.dragPosition)
            } else {
                const overlay = root.overlayAt(root.dragPosition)
                if (overlay?.workspaceCornerContains(root.dragPosition))
                    root.openWorkspaceDrag(overlay, true)
            }
        }
    }

    function openSettings(page) {
        desktopWidgets.dismissContextMenus()
        dmenuRequests.cancel()
        if (root.activeOverlay?.hasActiveInteraction)
            root.activeOverlay.dismissPanels()
        settingsWindow.showSection(page)
    }

    function activate(window, panelName) {
        desktopWidgets.dismissContextMenus()
        if (panelName !== "dmenu")
            dmenuRequests.cancel()
        if (root.activeOverlay !== window && root.activeOverlay?.hasActiveInteraction)
            root.activeOverlay.dismissPanels()
        root.activeOverlay = window
        settingsWindow.hide()
    }

    Settings {
        id: settingsWindow
        notificationCenter: notifications
        onLauncherRequested: {
            hide()
            if (root.commandOverlay)
                root.commandOverlay.openMenu("launcher", false)
        }
    }

    LyricsWindow {
        id: lyricsWindow
    }

    DesktopWidgets {
        id: desktopWidgets
        wallpaperPreview: wallpapers.activePreview
        wallpaperChanging: wallpapers.busy || lockscreenTransition.item?.transitioning === true
        onSettingsRequested: root.openSettings("desktopwidgets")
        onWorkspacesRequested: screen => root.overlayForScreen(screen)?.openMenu("workspaces", false)
        onAllOverlaysRequested: screen => root.overlayForScreen(screen)?.showAllOverlays()
    }

    IpcHandler {
        target: "widgets"
        function toggle(): void { Preferences.setDesktopWidgetsVisible(!Preferences.desktopWidgetsVisible) }
        function show(): void { Preferences.setDesktopWidgetsVisible(true) }
        function hide(): void { Preferences.setDesktopWidgetsVisible(false) }
    }

    IpcHandler {
        target: "audiobars"
        function toggle(): void { Preferences.updateDesktopAudioBars({ enabled: !Preferences.desktopAudioBars.enabled }) }
        function show(): void { Preferences.updateDesktopAudioBars({ enabled: true }) }
        function hide(): void { Preferences.updateDesktopAudioBars({ enabled: false }) }
    }

    NotificationCenter {
        id: notifications
        onToastRequested: root.toastScreen = root.preferredOverlay?.screen || Quickshell.screens[0] || null
    }

    NotificationIsland {
        id: toastIsland
        center: notifications
        notificationScreen: Quickshell.screens.includes(root.toastScreen) ? root.toastScreen
            : root.preferredOverlay?.screen || Quickshell.screens[0] || null
        topInset: overlays.instances.find(window => window.screen === notificationScreen)?.dashboardInset || 0
    }

    Binding {
        target: SystemState
        property: "live"
        value: settingsWindow.open || root.activeOverlay?.allOverlaysOpen === true
            || ["quicksettings", "navbar", "edgelevels"].includes(root.activeOverlay?.menu)
    }

    LauncherIpc {
        launcher: root.commandOverlay?.launcherShortcut || null
    }

    ClipboardIpc {
        clipboard: root.commandOverlay?.clipboardShortcut || null
    }

    WallpaperController {
        id: wallpapers
        shellInteracting: settingsWindow.open || desktopWidgets.contextMenuOpen
            || root.activeOverlay?.hasActiveInteraction === true
    }

    Binding {
        target: Preferences
        property: "wallpaperActivePath"
        value: wallpapers.activePath
    }

    // Load the lock-only visual component on demand so normal shell startup
    // does not depend on it. The workspace wallpaper controller is untouched.
    Loader {
        id: lockscreenTransition
        active: false
        asynchronous: false
        source: "module/wallpaper/LockscreenTransition.qml"
    }

    IpcHandler {
        target: "wallpaper"
        function lockTransitionBegin(token: string): bool {
            if (!token || wallpapers.busy || Preferences.wallpaperTransitionMode === "off")
                return false
            lockscreenTransition.active = true
            if (!lockscreenTransition.item)
                return false
            desktopWidgets.dismissContextMenus()
            return lockscreenTransition.item.begin(token, wallpapers.transitionImage, wallpapers.accent)
        }
        function lockTransitionState(token: string): string {
            return lockscreenTransition.item ? lockscreenTransition.item.stateFor(token) : "idle"
        }
        function lockTransitionReveal(token: string): bool {
            return lockscreenTransition.item?.reveal(token) === true
        }
        function lockTransitionAbort(token: string): bool {
            return lockscreenTransition.item?.abort(token) === true
        }
        function toggle(): void { root.commandOverlay?.toggleMenu("wallpaper") }
        function open(): void { root.commandOverlay?.openMenu("wallpaper", false) }
        function close(): void { root.commandOverlay?.closeMenu("wallpaper") }
        function settings(): void {
            const overlay = root.commandOverlay
            if (overlay) {
                wallpapers.settingsRequested(overlay.screen.name)
                overlay.openMenu("wallpaper", false)
            }
        }
        function startup(): bool { return wallpapers.start(root.preferredOverlay?.screen?.name || "") }
        function sync(): void { wallpapers.refreshFocus() }
        function next(): void { wallpapers.move(1) }
        function previous(): void { wallpapers.move(-1) }
    }

    DmenuIpc {
        id: dmenuRequests
        overlay: root.preferredOverlay || null
        monitorOverlays: overlays.instances
    }

    QuickSettingsIpc {
        quicksettings: root.commandOverlay?.quickSettingsShortcut || null
    }

    ControlsIpc {
        notificationCenter: notifications
        notificationIsland: toastIsland
        onSettingsRequested: page => root.openSettings(page)
    }

    IpcHandler {
        target: "settings"
        function toggle(): void { settingsWindow.visible ? settingsWindow.hide() : root.openSettings("") }
        function open(): void { root.openSettings("") }
        function close(): void { settingsWindow.hide() }
        function focus(): void { settingsWindow.focusSearch() }
        function openPage(page: string): void { root.openSettings(page) }
        function chooseWallpaper(): void {
            root.openSettings("appearance")
            Qt.callLater(() => settingsWindow.chooseWallpaper())
        }
        function chooseProfilePhoto(): void {
            root.openSettings("system")
            settingsWindow.chooseProfilePhoto()
        }
        function removeProfilePhoto(): void { Preferences.removeProfilePhoto() }
    }

    IpcHandler {
        target: "navbar"
        function toggle(): void { if (root.commandOverlay) root.commandOverlay.toggleMenu("navbar") }
        function open(): void { if (root.commandOverlay) root.commandOverlay.openMenu("navbar", false) }
        function close(): void { if (root.commandOverlay) root.commandOverlay.closeMenu("navbar") }
        function focus(): void { if (root.commandOverlay) root.commandOverlay.focusMenu("navbar") }
    }

    IpcHandler {
        target: "workspaces"
        function toggle(): void { root.showWorkspaces(true) }
        function open(): void { root.showWorkspaces(false) }
        function close(): void { if (root.commandOverlay) root.commandOverlay.closeMenu("workspaces") }
        function focus(): void { if (root.commandOverlay) root.commandOverlay.focusMenu("workspaces") }
        function switchTo(name: string): void {
            if (root.commandOverlay)
                root.commandOverlay.switchWorkspace(name)
        }
    }

    IpcHandler {
        target: "dashboard"
        function toggle(): void { if (root.commandOverlay) root.commandOverlay.toggleMenu("dashboard") }
        function open(): void { if (root.commandOverlay) root.commandOverlay.openMenu("dashboard", false) }
        function close(): void { if (root.commandOverlay) root.commandOverlay.closeMenu("dashboard") }
        function openPage(page: string): void { if (root.commandOverlay) root.commandOverlay.showDashboardPage(page) }
    }

    IpcHandler {
        target: "edgelevels"
        function toggle(): void { if (root.commandOverlay) root.commandOverlay.toggleMenu("edgelevels") }
        function open(): void { if (root.commandOverlay) root.commandOverlay.openMenu("edgelevels", false) }
        function close(): void { if (root.commandOverlay) root.commandOverlay.closeMenu("edgelevels") }
    }

    Variants {
        id: overlays
        model: Quickshell.screens

        DesktopOverlay {
            id: overlay
            wallpaperController: wallpapers
            settingsOpen: settingsWindow.open
            notificationCenter: notifications
            notificationHovered: toastIsland.toastHovered && toastIsland.notificationScreen?.name === overlay.screen?.name
            onActivated: panelName => root.activate(overlay, panelName)
            onSettingsRequested: page => root.openSettings(page)
            onLyricsRequested: (selectedSource, currentSource) => lyricsWindow.openFor(selectedSource, currentSource)
        }
    }

    IdleMonitor {
        enabled: !!Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") && Preferences.screenTimeout > 0
        timeout: Math.max(1, Preferences.screenTimeout)
        respectInhibitors: true
        property bool turnedOff: false

        function setDisplay(enabled) {
            const state = enabled ? "on" : "off"
            if (Hyprland.usingLua)
                Quickshell.execDetached(["hyprctl", "eval", "hl.dispatch(hl.dsp.dpms({ action = '" + state + "' }))"])
            else
                Hyprland.dispatch("dpms " + state)
        }

        onIsIdleChanged: {
            if (isIdle && enabled) {
                setDisplay(false)
                turnedOff = true
            } else if (turnedOff) {
                setDisplay(true)
                turnedOff = false
            }
        }
        onEnabledChanged: {
            if (!enabled && turnedOff) {
                setDisplay(true)
                turnedOff = false
            }
        }
    }
}
