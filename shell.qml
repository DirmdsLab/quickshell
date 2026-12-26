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
import "ipc"

ShellRoot {
    id: root

    property var activeOverlay: null
    property var toastScreen: null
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
        onSettingsRequested: root.openSettings("desktopwidgets")
        onWorkspacesRequested: screen => root.overlayForScreen(screen)?.openMenu("workspaces", false)
        onAllOverlaysRequested: screen => root.overlayForScreen(screen)?.showAllOverlays()
    }

    IpcHandler {
        target: "widgets"
        function toggle(): void { Preferences.apply("desktopWidgetsVisible", !Preferences.desktopWidgetsVisible) }
        function show(): void { Preferences.apply("desktopWidgetsVisible", true) }
        function hide(): void { Preferences.apply("desktopWidgetsVisible", false) }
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

    DmenuIpc {
        id: dmenuRequests
        overlay: root.preferredOverlay || null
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
        function toggle(): void { if (root.commandOverlay) root.commandOverlay.toggleMenu("workspaces") }
        function open(): void { if (root.commandOverlay) root.commandOverlay.openMenu("workspaces", false) }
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
