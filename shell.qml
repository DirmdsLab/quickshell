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
    readonly property bool screenshotActive: screenshotEffects.item?.sessionActive === true
    readonly property bool virtualKeyboardOpen: keyboardLoader.item?.opened === true

    onScreenshotActiveChanged: {
        if (!screenshotActive)
            return
        root.finishWorkspaceDrag(false)
        desktopWidgets.dismissContextMenus()
        dmenuRequests.cancel()
    }
    property string themeRevealPhase: "idle"
    property string themePendingMode: ""
    property var themeRevealTargets: []
    property int themeCapturePending: 0
    property int themeCaptureSerial: 0
    property var queuedThemeRequest: null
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
            if (event.data.startsWith("uwu-fullscreen-enter,")
                    || event.data.startsWith("uwu-fullscreen-prepare,")
                    || event.data.startsWith("uwu-fullscreen-exit,")
                    || event.data.startsWith("uwu-fullscreen-prepare-exit,")) {
                root.requestFullscreenEffect(event.data)
                return
            }
            if (event.data.startsWith("uwu-fullscreen-cancel,")) {
                if (fullscreenEffects.pendingMessage.split(",")[1] === event.data.split(",")[1])
                    fullscreenEffects.pendingMessage = ""
                fullscreenEffects.item?.cancelAddress(event.data.split(",")[1])
                return
            }
            if (event.data === "uwu-wallpaper-next" || event.data === "uwu-wallpaper-previous") {
                wallpapers.move(event.data === "uwu-wallpaper-next" ? 1 : -1)
                return
            }
            if (event.data === "uwu-wallpaper-live" || event.data === "uwu-wallpaper-image") {
                wallpapers.switchMode(event.data === "uwu-wallpaper-live" ? "live" : "image", true)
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
    }

    Settings {
        id: settingsWindow
        notificationCenter: notifications
        onThemeRequested: (mode, origin) => root.requestTheme(mode, settingsWindow, origin, true)
        onLauncherRequested: {
            if (root.commandOverlay)
                root.commandOverlay.openMenu("launcher", false)
        }
    }

    LyricsWindow {
        id: lyricsWindow
    }

    DesktopWidgets {
        id: desktopWidgets
        screenshotSuspended: root.screenshotActive
        wallpaperPreview: wallpapers.activePreview
        wallpaperKind: wallpapers.activeKind
        wallpaperOutput: wallpapers.output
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
        onShortcutModeConfirmed: (mode, outputName) => desktopWidgets.showWallpaperModeHint(mode, outputName)
        shellInteracting: settingsWindow.open || desktopWidgets.contextMenuOpen
            || root.activeOverlay?.hasActiveInteraction === true
    }

    Binding {
        target: Preferences
        property: "wallpaperActivePath"
        value: wallpapers.activePath
    }

    // The on-demand iris renderer is reserved for lockscreen transitions.
    Loader {
        id: lockscreenTransition
        active: false
        asynchronous: false
        source: "module/wallpaper/LockscreenTransition.qml"
    }

    // Keep a new optional panel isolated from the shell's startup graph.
    Loader {
        id: keyboardLoader
        active: false
        asynchronous: false
        source: "module/keyboard/VirtualKeyboard.qml"
        onLoaded: {
            item.suspended = Qt.binding(() => root.screenshotActive || Preferences.overlaysPaused
                || lockscreenTransition.item?.transitioning === true)
        }
    }

    function openVirtualKeyboard(screen) {
        if (root.screenshotActive || Preferences.overlaysPaused)
            return
        const destination = screen || root.preferredOverlay?.screen || Quickshell.screens[0]
        if (!destination)
            return
        // Keep an existing panel and its focused input alive when opening the
        // non-focusable keyboard. DesktopOverlay owns dismissal/focus for the
        // keyboard session; with no panel open, normal clients receive keys.
        keyboardLoader.active = true
        if (keyboardLoader.item)
            keyboardLoader.item.openOn(destination)
        else
            console.warn("Virtual keyboard could not be loaded.")
    }

    function toggleVirtualKeyboard(screen) {
        if (root.virtualKeyboardOpen)
            keyboardLoader.item.close()
        else
            root.openVirtualKeyboard(screen)
    }

    IpcHandler {
        target: "keyboard"
        function toggle(): void { root.toggleVirtualKeyboard(null) }
        function open(): void { root.openVirtualKeyboard(null) }
        function close(): void { keyboardLoader.item?.close() }
    }

    // Keep the optional renderer warm, but its layer stays unmapped while idle.
    // An event received during loading is queued instead of silently dropped.
    function requestFullscreenEffect(message) {
        if (root.screenshotActive || !!screenshotEffects.item?.token || Preferences.overlaysPaused
            || wallpapers.busy || lockscreenTransition.item?.transitioning === true) {
            fullscreenEffects.item?.report("skipped: another transition is active")
            return false
        }
        if (fullscreenEffects.item) return fullscreenEffects.item.begin(message, "custom")
        fullscreenEffects.pendingMessage = message
        fullscreenEffects.pendingAt = Date.now()
        return false
    }
    Loader {
        id: fullscreenEffects
        active: true
        asynchronous: true
        source: "module/fullscreen/FullscreenEffects.qml"
        property string pendingMessage: ""
        property double pendingAt: 0
        onLoaded: {
            item.suspended = Qt.binding(() => root.screenshotActive
                || !!screenshotEffects.item?.token || Preferences.overlaysPaused
                || wallpapers.busy || lockscreenTransition.item?.transitioning === true)
            if (pendingMessage && Date.now() - pendingAt < 600)
                root.requestFullscreenEffect(pendingMessage)
            pendingMessage = ""
        }
        onStatusChanged: if (status === Loader.Error)
            console.warn("[Fullscreen] renderer failed to load")
    }
    IpcHandler {
        target: "fullscreen"
        function test(): string {
            return fullscreenEffects.item ? fullscreenEffects.item.test(false) : "renderer not ready; check qs log"
        }
        function testExit(): string {
            return fullscreenEffects.item ? fullscreenEffects.item.test(true) : "renderer not ready; check qs log"
        }
        function status(): string {
            return fullscreenEffects.item ? fullscreenEffects.item.statusText() : "renderer not ready; check qs log"
        }
    }

    // Load screenshot effects only on request. A selector failure must not
    // prevent the normal shell, wallpaper or its other overlays from loading.
    Loader {
        id: screenshotEffects
        active: false
        asynchronous: false
        source: "module/screenshot/ScreenshotEffects.qml"
    }

    IpcHandler {
        target: "screenshot"
        function prepare(token: string): string {
            if (!/^uwu-ss-[a-zA-Z0-9-]+$/.test(token))
                return "unavailable"
            screenshotEffects.active = true
            return screenshotEffects.item ? screenshotEffects.item.prepare(token) : "unavailable"
        }
        function beginFrozen(token: string, snapshot: string, blurred: string): string {
            return screenshotEffects.item ? screenshotEffects.item.beginFrozen(token, snapshot, blurred) : "unavailable"
        }
        function cancel(token: string): void {
            screenshotEffects.item?.abort(token)
        }
        function edgeSweep(): bool {
            screenshotEffects.active = true
            return screenshotEffects.item?.edgeSweep() === true
        }
    }

    function themeExtent(point, bounds) {
        let radius = 1
        for (const rect of bounds) {
            radius = Math.max(radius, Math.hypot(
                Math.max(Math.abs(point.x - rect.x), Math.abs(point.x - rect.x - rect.width)),
                Math.max(Math.abs(point.y - rect.y), Math.abs(point.y - rect.y - rect.height))))
        }
        return radius + 3
    }

    function toggleShellTheme(overlay, origin) {
        const mode = queuedThemeRequest?.mode || themePendingMode || Preferences.mode
        requestTheme(Theme.cycleMode(mode), overlay, origin, false)
    }

    function requestTheme(mode, source, origin, settingsOnly) {
        if (!["dark", "light", "glass"].includes(mode))
            return
        if (themeRevealPhase !== "idle") {
            // Serialize quick repeated clicks instead of stacking stale snapshots.
            queuedThemeRequest = { mode: mode, source: source, origin: origin, settingsOnly: settingsOnly }
            return
        }
        if (mode === Preferences.mode)
            return
        const targets = []
        if (source && settingsOnly && source.open && !source.minimized) {
            const view = source.themeRevealController
            targets.push({ view: view, origin: origin, bounds: [Qt.rect(0, 0, view.width, view.height)] })
        } else if (source && !settingsOnly && source.modelData) {
            // All currently visible panels share one physical circle. Transparent
            // space between the panels is never painted by the transition.
            const world = Qt.point(origin.x + source.modelData.x, origin.y + source.modelData.y)
            for (const overlay of overlays.instances) {
                const bounds = overlay.themeRevealBounds()
                if (!overlay.visible || bounds.length === 0)
                    continue
                targets.push({ view: overlay.themeRevealController, bounds: bounds,
                    origin: Qt.point(world.x - overlay.modelData.x, world.y - overlay.modelData.y) })
            }
        }
        if (targets.length === 0) {
            Preferences.apply("mode", mode)
            return
        }

        const serial = ++themeCaptureSerial
        const extent = Math.max(...targets.map(target => themeExtent(target.origin, target.bounds)))
        themePendingMode = mode
        themeRevealTargets = targets.map(target => target.view)
        themeCapturePending = targets.length
        themeRevealPhase = "capturing"
        themeCaptureTimeout.restart()
        for (const target of targets) {
            const complete = () => root.themeCaptureCompleted(serial)
            if (!target.view.prepare(target.origin, extent, complete))
                complete()
        }
    }

    function themeCaptureCompleted(serial) {
        if (themeRevealPhase !== "capturing" || themeCaptureSerial !== serial)
            return
        if (--themeCapturePending <= 0)
            finishThemeCapture()
    }

    function finishThemeCapture() {
        if (themeRevealPhase !== "capturing")
            return
        themeCaptureTimeout.stop()
        themeRevealPhase = "playing"
        const ready = themeRevealTargets.filter(view => view && view.prepared)
        Theme.revealActive = ready.length > 0
        for (const view of themeRevealTargets) {
            if (view?.prepared)
                view.start()
            else
                view?.cancel()
        }
        // Only the existing preference changes, never a wallpaper/lockscreen IPC.
        Preferences.apply("mode", themePendingMode)
        if (ready.length > 0)
            themeRevealTimeout.restart()
        else
            finishThemeReveal()
    }

    function finishThemeReveal() {
        themeRevealTimeout.stop()
        for (const view of themeRevealTargets)
            view?.cancel()
        themeRevealTargets = []
        Theme.revealActive = false
        themeRevealPhase = "idle"
        themePendingMode = ""
        const next = queuedThemeRequest
        queuedThemeRequest = null
        if (next)
            Qt.callLater(() => root.requestTheme(next.mode, next.source, next.origin, next.settingsOnly))
    }

    Timer {
        id: themeCaptureTimeout
        interval: 550
        onTriggered: root.finishThemeCapture()
    }

    Timer {
        id: themeRevealTimeout
        interval: 550
        onTriggered: root.finishThemeReveal()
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
        function live(): void { wallpapers.switchMode("live") }
        function image(): void { wallpapers.switchMode("image") }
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
        function toggle(): void { root.openSettings("") }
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
            screenshotSuspended: root.screenshotActive
            virtualKeyboardOpen: root.virtualKeyboardOpen && keyboardLoader.item?.suspended !== true
            virtualKeyboardRect: keyboardLoader.item?.targetScreen?.name === overlay.modelData.name
                ? keyboardLoader.item.inputRect : Qt.rect(0, 0, 0, 0)
            virtualKeyboardInteracting: keyboardLoader.item?.pointerInteracting === true
            remoteKeyboardDismiss: root.activeOverlay !== overlay
                && root.activeOverlay?.keyboardOutsideDismiss === true
            onKeyboardOutsideClicked: {
                if (root.activeOverlay?.keyboardOutsideDismiss)
                    root.activeOverlay.dismissPanels()
            }
            wallpaperController: wallpapers
            notificationCenter: notifications
            notificationHovered: toastIsland.toastHovered && toastIsland.notificationScreen?.name === overlay.screen?.name
            onActivated: panelName => root.activate(overlay, panelName)
            onSettingsRequested: page => root.openSettings(page)
            onThemeRequested: origin => root.toggleShellTheme(overlay, origin)
            onVirtualKeyboardRequested: root.toggleVirtualKeyboard(overlay.screen)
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
