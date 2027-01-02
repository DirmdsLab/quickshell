pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "../core"
import "../ui"
import "launcher"
import "clipboard"
import "dmenu"
import "quicksettings"
import "navbar"
import "workspaces"
import "dashboard"
import "wallpaper"

PanelWindow {
    id: root

    required property ShellScreen modelData
    required property var notificationCenter
    required property WallpaperController wallpaperController
    property bool notificationHovered: false
    property bool virtualKeyboardOpen: false
    // Geometry of the keyboard's actual input region, in this screen's
    // local coordinates. An empty rect means the keyboard is on another screen.
    property rect virtualKeyboardRect: Qt.rect(0, 0, 0, 0)
    property bool virtualKeyboardInteracting: false
    property bool remoteKeyboardDismiss: false
    signal keyboardOutsideClicked()
    // Transient only; do not alter the saved/user-controlled pause preference.
    property bool screenshotSuspended: false
    readonly property bool interactionPaused: Preferences.overlaysPaused || screenshotSuspended
    onScreenshotSuspendedChanged: {
        if (screenshotSuspended) {
            launcher.cancelConfirmation()
            dismissPanels()
            closeDelay.stop()
            grabReady = false
        }
    }
    signal activated(string panelName)
    signal settingsRequested(string page)
    signal virtualKeyboardRequested()
    signal themeRequested(point origin)
    signal lyricsRequested(string selectedSource, string currentSource)
    signal dmenuFinished(bool accepted, string value)

    property string menu: ""
    property string pendingBottomMenu: ""
    property bool pendingBottomHover: false
    property bool hoverOpened: false
    property bool grabReady: false
    property bool workspaceHoverArmed: true
    property bool allOverlaysOpen: false
    readonly property int rightPanelGap: 10
    readonly property var groupedMenus: ["dashboard", "navbar", "quicksettings", "edgelevels", "launcher"]
    readonly property bool hasActiveInteraction: !!menu || !!pendingBottomMenu || allOverlaysOpen
    readonly property bool launcherAuthorizing: (menu === "launcher" || (allOverlaysOpen && launcher.open))
        && launcher.bootNextAuthorizing
    readonly property bool dmenuRequested: menu === "dmenu" || pendingBottomMenu === "dmenu"
    // A non-focusable keyboard must not join the compositor's focus grab.
    // That grab may refocus a different surface or clear while a panel maps.
    // Keep ordinary exclusive keyboard focus and handle outside clicks locally.
    readonly property bool keyboardTypingMode: virtualKeyboardOpen
    readonly property bool keyboardOutsideDismiss: keyboardTypingMode && !root.interactionPaused
        && (!!menu || allOverlaysOpen) && !launcherAuthorizing && !workspaces.dragging
    readonly property bool keyboardDismissMask: keyboardTypingMode && !root.interactionPaused
        && (keyboardOutsideDismiss || remoteKeyboardDismiss)
    readonly property bool edgesEnabled: !root.interactionPaused && Preferences.edgeHover
        && !workspaces.visible && !launcherAuthorizing && !allOverlaysOpen
    readonly property bool wantsGrab: !keyboardTypingMode && !root.interactionPaused && (!!menu || allOverlaysOpen)
        && (!hoverOpened || !overMenu) && !launcherAuthorizing && !workspaces.dragging
    // Original compositor-grab policy is unchanged when the keyboard is off.
    readonly property bool grabRequested: wantsGrab && (hoverOpened || grabReady)
    readonly property bool modalLauncher: (menu === "launcher" || (allOverlaysOpen && launcher.open))
        && launcher.modalInteraction
    readonly property int dashboardInset: dashboard.visible ? Math.ceil(dashboard.height + 4) : 0
    readonly property bool overMenu: {
        switch (menu) {
        case "launcher": return launcherPointer.hovered || launcherEdge.hovered || modalLauncher
        case "clipboard": return clipboardPointer.hovered || clipboardEdge.hovered
        case "workspaces": return true
        case "quicksettings": return quicksettings.hovered || quickEdge.hovered
        case "navbar": return navbar.hovered || navbarEdge.hovered
        case "dashboard": return dashboard.hovered || dashboardEdge.hovered || notificationHovered
        case "edgelevels": return edgeLevels.hovered || edgeLevels.adjusting || levelsEdge.hovered
        default: return false
        }
    }
    // Keyboard mode stops the hover timeout; an outside click closes the panel.
    readonly property bool overInteraction: overMenu || (keyboardTypingMode && virtualKeyboardInteracting)
    readonly property alias launcherShortcut: launcherControl
    readonly property alias clipboardShortcut: clipboardControl
    readonly property alias quickSettingsShortcut: quickControl

    screen: modelData
    anchors { top: true; right: true; bottom: true; left: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "uwu-overlay"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.interactionPaused || (!menu && !allOverlaysOpen) || launcherAuthorizing
        || workspaces.dragging ? WlrKeyboardFocus.None
        : (keyboardTypingMode || !hoverOpened || menu === "launcher" || menu === "clipboard" || menu === "workspaces")
            ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand
    color: "transparent"
    // Keep the layer's screen geometry stable for shortcut openings.
    visible: !Preferences.overlaysPaused

    readonly property alias themeRevealController: themeReveal

    // Publish the actual local input geometry for the native scrolling-edge
    // controller. One small atomic runtime file per output; no cursor polling,
    // shell commands, or changes to the existing overlay input mask.
    readonly property string edgeScrollRegionPath: {
        const runtime = Quickshell.env("XDG_RUNTIME_DIR") || ""
        const instance = Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || ""
        const output = root.modelData?.name || ""
        if (!runtime || !instance || !output)
            return ""
        const safe = value => value.replace(/[^A-Za-z0-9_.-]/g, "_")
        return runtime + "/uwu-scroll-edges-" + safe(instance) + "-" + safe(output)
    }
    readonly property string edgeScrollRegionData: {
        const w = Math.round(root.width)
        const h = Math.round(root.height)
        if (w <= 0 || h <= 0)
            return ""
        const rows = ["v1 " + w + " " + h]
        if (root.interactionPaused)
            return rows.join("\n") + "\n"
        const items = []
        // Reserve all hover launch areas, including while a menu is open.
        if (Preferences.edgeHover)
            items.push(workspacesEdge, dashboardEdge, navbarEdge, levelsEdge,
                quickEdge, launcherEdge, clipboardEdge)
        // Also protect the actual footprint of an open/closing edge panel.
        // The Lua controller only tests these when an edge step is possible.
        for (const panel of [launcher, clipboard, dmenu, wallpaperPicker,
                quicksettings, navbar, dashboard, edgeLevels, workspaces]) {
            if (panel && panel.visible)
                items.push(panel)
        }
        for (const item of items) {
            if (!item || item.width <= 0 || item.height <= 0)
                continue
            const x0 = Math.max(0, Math.round(item.x))
            const y0 = Math.max(0, Math.round(item.y))
            const x1 = Math.min(w, Math.round(item.x) + Math.round(item.width))
            const y1 = Math.min(h, Math.round(item.y) + Math.round(item.height))
            if (x1 > x0 && y1 > y0)
                rows.push([x0, y0, x1, y1].join(" "))
        }
        return rows.join("\n") + "\n"
    }
    property bool edgeScrollReady: false
    onEdgeScrollRegionDataChanged: if (edgeScrollReady) Qt.callLater(root.publishEdgeScrollRegions)
    onEdgeScrollRegionPathChanged: if (edgeScrollReady) Qt.callLater(root.publishEdgeScrollRegions)
    Component.onCompleted: {
        edgeScrollReady = true
        Qt.callLater(root.publishEdgeScrollRegions)
    }

    function publishEdgeScrollRegions() {
        if (!edgeScrollReady || edgeRegionWriter.saving || !edgeScrollRegionPath
                || !edgeScrollRegionData)
            return
        if (edgeRegionWriter.path === edgeScrollRegionPath
                && edgeRegionWriter.submitted === edgeScrollRegionData)
            return
        edgeRegionWriter.path = edgeScrollRegionPath
        edgeRegionWriter.submitted = edgeScrollRegionData
        edgeRegionWriter.saving = true
        edgeRegionWriter.setText(edgeRegionWriter.submitted)
    }

    FileView {
        id: edgeRegionWriter
        property bool saving: false
        property string submitted: ""
        preload: false
        atomicWrites: true
        printErrors: false
        onSaved: {
            saving = false
            Qt.callLater(root.publishEdgeScrollRegions)
        }
        onSaveFailed: {
            saving = false
            // Do not spin on an unavailable runtime directory. A subsequent
            // geometry change or shell reload can publish a fresh snapshot.
            Qt.callLater(root.publishEdgeScrollRegions)
        }
    }

    function themeRevealBounds() {
        const panels = [launcher, clipboard, dmenu, wallpaperPicker,
            quicksettings, navbar, dashboard, edgeLevels, workspaces]
        return panels.filter(panel => panel.visible && panel.width > 0 && panel.height > 0)
            .map(panel => {
                const start = panel.mapToItem(null, 0, 0)
                const end = panel.mapToItem(null, panel.width, panel.height)
                // Include curved edge extensions used by PanelCard / MagicLamp.
                const pad = panel === workspaces ? 0 : 30
                return Qt.rect(Math.max(0, start.x - pad), Math.max(0, start.y - pad),
                    Math.min(root.width, end.x + pad) - Math.max(0, start.x - pad),
                    Math.min(root.height, end.y + pad) - Math.max(0, start.y - pad))
            })
    }

    function itemFor(name) {
        switch (name) {
        case "launcher": return launcher
        case "clipboard": return clipboard
        case "wallpaper": return wallpaperPicker
        case "dmenu": return dmenu
        case "quicksettings": return quicksettings
        case "navbar": return navbar
        case "workspaces": return workspaces
        case "dashboard": return dashboard
        case "edgelevels": return edgeLevels
        default: return null
        }
    }

    function isBottomMenu(name) {
        return name === "launcher" || name === "clipboard" || name === "dmenu" || name === "wallpaper"
    }

    function hasOtherBottomPanel(name) {
        const incoming = itemFor(name)
        return [launcher, clipboard, dmenu, wallpaperPicker].some(panel => panel !== incoming
            && (panel.open || panel.transitionProgress > 0))
    }

    function openDmenu(request) {
        if (root.interactionPaused || launcherAuthorizing || dmenuRequested)
            return false
        dmenu.prepare(request)
        openMenu("dmenu", false)
        return dmenuRequested
    }

    function clearBottomRequest() {
        pendingBottomMenu = ""
        pendingBottomHover = false
    }

    function finishBottomHandoff() {
        if (root.interactionPaused || !pendingBottomMenu || isBottomMenu(menu))
            return

        if (hasOtherBottomPanel(pendingBottomMenu))
            return

        const name = pendingBottomMenu
        const viaHover = pendingBottomHover
        clearBottomRequest()
        if (!viaHover || Preferences.edgeHover)
            openMenu(name, viaHover)
    }

    function openMenu(name, viaHover) {
        if (root.interactionPaused || launcherAuthorizing)
            return

        if (allOverlaysOpen) {
            if (viaHover)
                return
            if (groupedMenus.includes(name)) {
                if (!itemFor(name).open)
                    themeReveal?.cancel()
                itemFor(name).show()
                focusMenu(name)
                return
            }
            dismissPanels()
        }

        const bottomMenu = isBottomMenu(name)
        const switchingBottomMenus = bottomMenu && isBottomMenu(menu)
        const interruptingDmenu = name !== "dmenu" && dmenuRequested
        // Opening the keyboard from Quick Settings must not trap that panel.
        // Intentional edge-hover requests can still open/switch panels.
        if (viaHover && (modalLauncher
            || (!keyboardTypingMode && menu && !hoverOpened && !switchingBottomMenus && !interruptingDmenu)))
            return

        if (interruptingDmenu)
            closeMenu("dmenu")

        if (menu === name) {
            if (!viaHover) {
                hoverOpened = false
                focusMenu(name)
            }
            return
        }

        themeReveal?.cancel()
        if (bottomMenu && hasOtherBottomPanel(name)) {
            if (pendingBottomMenu !== name || !viaHover) {
                pendingBottomMenu = name
                pendingBottomHover = viaHover
            }
            if (isBottomMenu(menu))
                itemFor(menu).hide()
            // The outgoing panel may have closed before its first frame.
            Qt.callLater(root.finishBottomHandoff)
            return
        }

        const previous = itemFor(menu)
        clearBottomRequest()
        closeDelay.stop()
        grabReady = false
        activated(name)
        menu = name
        hoverOpened = viaHover
        if (previous)
            previous.hide()
        itemFor(name).show()
        updateHoverClose()
        Qt.callLater(() => {
            if (root.menu === name)
                root.focusMenu(name)
        })
    }

    function closeMenu(name) {
        if (allOverlaysOpen && groupedMenus.includes(name)) {
            itemFor(name).hide()
            return
        }
        if (pendingBottomMenu === name) {
            clearBottomRequest()
            if (name === "dmenu")
                dmenuFinished(false, "")
        }
        if (menu === name)
            itemFor(name).hide()
    }

    function dismissPanels() {
        themeReveal?.cancel()
        if (allOverlaysOpen) {
            for (const name of groupedMenus)
                itemFor(name).hide()
            endOverlayGroup()
        }
        if (pendingBottomMenu)
            closeMenu(pendingBottomMenu)
        if (menu)
            closeMenu(menu)
    }

    function showAllOverlays() {
        if (root.interactionPaused || launcherAuthorizing || allOverlaysOpen)
            return
        themeReveal?.cancel()
        dismissPanels()
        closeDelay.stop()
        grabReady = false
        hoverOpened = false
        allOverlaysOpen = true
        activated("all")
        for (const name of groupedMenus)
            itemFor(name).show()
    }

    function endOverlayGroup() {
        allOverlaysOpen = false
        grabReady = false
    }

    function switchWorkspace(name) {
        if (menu !== "workspaces")
            dismissPanels()
        workspaces.switchTo(name)
    }

    function workspaceCornerContains(position) {
        const x = position.x - modelData.x
        const y = position.y - modelData.y
        return edgesEnabled && workspaceHoverArmed && !modalLauncher
            && (!menu || hoverOpened || dmenuRequested)
            && x >= workspacesEdge.x && x < workspacesEdge.x + workspacesEdge.width
            && y >= workspacesEdge.y && y < workspacesEdge.y + workspacesEdge.height
    }

    function showWorkspaceDrag(position, viaCorner) {
        if (!modelData || root.interactionPaused || launcherAuthorizing)
            return false
        workspaces.dragging = true
        updateWorkspaceDrag(position)
        if (!workspaces.open)
            openMenu("workspaces", viaCorner)
        if (!workspaces.open)
            workspaces.dragging = false
        return workspaces.open
    }

    function updateWorkspaceDrag(position) {
        if (modelData && workspaces.dragging)
            workspaces.dragPosition = Qt.point(position.x - modelData.x, position.y - modelData.y)
    }

    function finishWorkspaceDrag(windowAddress, position) {
        if (!workspaces.dragging)
            return
        updateWorkspaceDrag(position)
        workspaces.finishDrag(windowAddress)
    }

    function showDashboardPage(page) {
        dashboard.setPage(page)
        openMenu("dashboard", false)
    }

    function toggleMenu(name) {
        if (menu === name || pendingBottomMenu === name
            || (allOverlaysOpen && groupedMenus.includes(name) && itemFor(name).open))
            closeMenu(name)
        else
            openMenu(name, false)
    }

    function focusMenu(name) {
        if (menu !== name && !(allOverlaysOpen && groupedMenus.includes(name) && itemFor(name).open))
            return
        if (name === "launcher" || name === "clipboard")
            itemFor(name).focusSearch()
        else
            itemFor(name).focusPanel()
    }

    function menuClosed(name) {
        themeReveal?.cancel()
        if (allOverlaysOpen && groupedMenus.includes(name)
            && !groupedMenus.some(entry => itemFor(entry).open))
            endOverlayGroup()
        if (menu !== name)
            return
        menu = ""
        hoverOpened = false
        grabReady = false
        closeDelay.stop()
    }

    function updateHoverClose() {
        if (keyboardTypingMode || !hoverOpened || !menu || overInteraction)
            closeDelay.stop()
        else
            closeDelay.restart()
    }

    onKeyboardTypingModeChanged: {
        grabReady = false
        updateHoverClose()
        // An already-open panel becomes keyboard-interactive without losing
        // its current search. Don't steal focus from a launcher confirmation.
        if (keyboardTypingMode && menu && !interactionPaused && !modalLauncher
            && !launcherAuthorizing && !workspaces.dragging) {
            const name = menu
            Qt.callLater(() => {
                if (root.keyboardTypingMode && root.menu === name && !root.interactionPaused
                    && !root.modalLauncher && !root.launcherAuthorizing && !workspaces.dragging)
                    root.focusMenu(name)
            })
        }
    }
    onOverInteractionChanged: updateHoverClose()
    onHoverOpenedChanged: updateHoverClose()
    onLauncherAuthorizingChanged: if (launcherAuthorizing) grabReady = false

    Connections {
        target: Preferences
        function onOverlaysPausedChanged() {
            if (Preferences.overlaysPaused) {
                launcher.cancelConfirmation()
                root.dismissPanels()
            }
        }

        function onEdgeHoverChanged() {
            if (Preferences.edgeHover)
                return
            if (root.pendingBottomHover)
                root.clearBottomRequest()
            if (!root.keyboardTypingMode && root.hoverOpened && root.menu && !root.modalLauncher)
                root.closeMenu(root.menu)
        }
    }

    Timer {
        id: closeDelay
        interval: 550
        onTriggered: {
            if (!root.keyboardTypingMode && root.hoverOpened && root.menu && !root.overInteraction)
                root.closeMenu(root.menu)
        }
    }

    Timer {
        interval: 140
        running: root.wantsGrab && !root.hoverOpened && !root.grabReady
        onTriggered: root.grabReady = true
    }

    HyprlandFocusGrab {
        // Only used with the virtual keyboard off. In typing mode the
        // compositor never sees a grab containing the non-focusable keyboard.
        windows: [root]
        active: !!Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") && root.grabRequested

        onCleared: {
            if (root.grabRequested) {
                if (root.allOverlaysOpen)
                    root.dismissPanels()
                else
                    root.closeMenu(root.menu)
            }
        }
    }

    Shortcut {
        sequence: "Escape"
        context: Qt.WindowShortcut
        enabled: root.allOverlaysOpen && !launcher.open
        onActivated: root.dismissPanels()
    }

    function clickInsideKeyboardOrPanel(x, y) {
        const rect = virtualKeyboardRect
        if (rect.width > 0 && rect.height > 0 && x >= rect.x && x < rect.x + rect.width
                && y >= rect.y && y < rect.y + rect.height)
            return true
        // These two full-screen modes already handle their own background clicks.
        if (modalLauncher || workspaces.visible)
            return true
        const names = allOverlaysOpen ? groupedMenus : (menu ? [menu] : [])
        for (const name of names) {
            const panel = itemFor(name)
            if (!panel || !panel.open)
                continue
            if (x >= panel.x && x < panel.x + panel.width
                    && y >= panel.y && y < panel.y + panel.height)
                return true
        }
        return false
    }

    // This sits behind the normal panels and is enabled only while a keyboard
    // session has an open overlay. It consumes the dismissal click, not key input.
    // The matching input mask below passes all keyboard/bubble clicks through.
    MouseArea {
        anchors.fill: parent
        z: -1
        enabled: root.keyboardDismissMask
        acceptedButtons: Qt.AllButtons
        onClicked: mouse => {
            if (!root.keyboardDismissMask || root.clickInsideKeyboardOrPanel(mouse.x, mouse.y))
                return
            if (root.keyboardOutsideDismiss)
                root.dismissPanels()
            else
                root.keyboardOutsideClicked()
        }
    }

    mask: Region {
        // An off-surface pixel keeps the input mask nonempty when it has no targets.
        x: -1
        y: -1
        width: 1
        height: 1

        Region {
            width: root.keyboardDismissMask ? root.width : 0
            height: root.keyboardDismissMask ? root.height : 0
        }
        Region {
            x: Math.round(launcherEdge.x)
            y: Math.round(launcherEdge.y)
            width: root.edgesEnabled ? Math.round(launcherEdge.width) : 0
            height: launcherEdge.height
        }
        Region {
            x: Math.round(clipboardEdge.x)
            y: Math.round(clipboardEdge.y)
            width: root.edgesEnabled ? Math.round(clipboardEdge.width) : 0
            height: clipboardEdge.height
        }
        Region {
            x: Math.round(workspacesEdge.x)
            y: Math.round(workspacesEdge.y)
            width: root.edgesEnabled ? Math.round(workspacesEdge.width) : 0
            height: workspacesEdge.height
        }
        Region {
            x: Math.round(quickEdge.x)
            y: Math.round(quickEdge.y)
            width: root.edgesEnabled ? Math.round(quickEdge.width) : 0
            height: quickEdge.height
        }
        Region {
            x: Math.round(navbarEdge.x)
            y: Math.round(navbarEdge.y)
            width: root.edgesEnabled ? Math.round(navbarEdge.width) : 0
            height: navbarEdge.height
        }
        Region {
            x: Math.round(dashboardEdge.x)
            y: Math.round(dashboardEdge.y)
            width: root.edgesEnabled ? Math.round(dashboardEdge.width) : 0
            height: dashboardEdge.height
        }
        Region {
            x: Math.round(levelsEdge.x)
            y: Math.round(levelsEdge.y)
            width: root.edgesEnabled ? levelsEdge.width : 0
            height: Math.round(levelsEdge.height)
        }
        Region {
            x: Math.round(launcher.x)
            y: Math.round(launcher.y)
            width: !root.screenshotSuspended && launcher.open && !root.launcherAuthorizing ? Math.round(launcher.width) : 0
            height: !root.screenshotSuspended && launcher.open && !root.launcherAuthorizing ? Math.round(launcher.height) : 0
        }
        Region {
            x: Math.round(clipboard.x)
            y: Math.round(clipboard.y)
            width: !root.screenshotSuspended && clipboard.open ? Math.round(clipboard.width) : 0
            height: !root.screenshotSuspended && clipboard.open ? Math.round(clipboard.height) : 0
        }
        Region {
            x: Math.round(dmenu.x)
            y: Math.round(dmenu.y)
            width: !root.screenshotSuspended && dmenu.open ? Math.round(dmenu.width) : 0
            height: !root.screenshotSuspended && dmenu.open ? Math.round(dmenu.height) : 0
        }
        Region {
            x: Math.round(wallpaperPicker.x)
            y: Math.round(wallpaperPicker.y)
            width: !root.screenshotSuspended && wallpaperPicker.open ? Math.round(wallpaperPicker.width) : 0
            height: !root.screenshotSuspended && wallpaperPicker.open ? Math.round(wallpaperPicker.height) : 0
        }
        Region {
            x: Math.round(quicksettings.x)
            y: Math.round(quicksettings.y)
            width: !root.screenshotSuspended && quicksettings.open ? Math.round(quicksettings.width) : 0
            height: !root.screenshotSuspended && quicksettings.open ? Math.round(quicksettings.height) : 0
            topLeftRadius: quicksettings.cornerRadius
        }
        Region {
            x: Math.round(navbar.x)
            y: Math.round(navbar.y)
            width: !root.screenshotSuspended && navbar.open ? Math.round(navbar.width) : 0
            height: !root.screenshotSuspended && navbar.open ? Math.round(navbar.height) : 0
            bottomLeftRadius: navbar.cornerRadius
        }
        Region {
            x: Math.round(dashboard.x)
            y: Math.round(dashboard.y)
            width: !root.screenshotSuspended && dashboard.open ? Math.round(dashboard.width) : 0
            height: !root.screenshotSuspended && dashboard.open ? Math.round(dashboard.height) : 0
            bottomLeftRadius: dashboard.cornerRadius
            bottomRightRadius: dashboard.cornerRadius
        }
        Region {
            x: Math.round(edgeLevels.x)
            y: Math.round(edgeLevels.y)
            width: !root.screenshotSuspended && edgeLevels.open ? Math.round(edgeLevels.width) : 0
            height: !root.screenshotSuspended && edgeLevels.open ? Math.round(edgeLevels.height) : 0
            topLeftRadius: edgeLevels.cornerRadius
            bottomLeftRadius: edgeLevels.cornerRadius
        }
        Region {
            width: !root.screenshotSuspended && workspaces.visible ? root.width : 0
            height: !root.screenshotSuspended && workspaces.visible ? root.height : 0
        }
        Region {
            width: !root.screenshotSuspended && root.modalLauncher && !root.launcherAuthorizing ? root.width : 0
            height: !root.screenshotSuspended && root.modalLauncher && !root.launcherAuthorizing ? root.height : 0
        }
        // Subtract LAST, after all panel/edge/full-screen unions. The keyboard
        // keeps receiving pointer input even if its surface is below this one.
        Region {
            intersection: Intersection.Subtract
            x: Math.round(root.virtualKeyboardRect.x)
            y: Math.round(root.virtualKeyboardRect.y)
            width: root.keyboardTypingMode ? Math.round(root.virtualKeyboardRect.width) : 0
            height: root.keyboardTypingMode ? Math.round(root.virtualKeyboardRect.height) : 0
        }
    }

    ThemeReveal {
        id: themeReveal
        anchors.fill: parent
        visible: !root.screenshotSuspended
        enabled: !root.screenshotSuspended

        Launcher {
            id: launcher
            originX: launcherEdge.x + launcherEdge.width / 2 - launcher.x
            onOpenChanged: if (!open) root.menuClosed("launcher")
            onTransitionProgressChanged: {
                if (!open && transitionProgress <= 0)
                    Qt.callLater(root.finishBottomHandoff)
            }
            onSettingsRequested: root.settingsRequested("")
            onWindowRequested: (workspace, address) => workspaces.switchTo(workspace, address)

            HoverHandler {
                id: launcherPointer
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            }
        }

        Clipboard {
            id: clipboard
            originX: clipboardEdge.x + clipboardEdge.width / 2 - clipboard.x
            onOpenChanged: if (!open) root.menuClosed("clipboard")
            onTransitionProgressChanged: {
                if (!open && transitionProgress <= 0)
                    Qt.callLater(root.finishBottomHandoff)
            }

            HoverHandler {
                id: clipboardPointer
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            }
        }

        WallpaperPicker {
            id: wallpaperPicker
            controller: root.wallpaperController
            outputName: root.modelData.name
            onOpenChanged: if (!open) root.menuClosed("wallpaper")
            onTransitionProgressChanged: {
                if (!open && transitionProgress <= 0)
                    Qt.callLater(root.finishBottomHandoff)
            }
        }

        Dmenu {
            id: dmenu
            onFinished: (accepted, value) => {
                root.menuClosed("dmenu")
                root.dmenuFinished(accepted, value)
            }
            onTransitionProgressChanged: {
                if (!open && transitionProgress <= 0)
                    Qt.callLater(root.finishBottomHandoff)
            }
        }

        WorkspaceOverview {
            id: workspaces
            outputScreen: root.screen
            sourceMonitor: root.modelData?.name || ""
            onOpenChanged: if (!open) root.menuClosed("workspaces")
        }

        QuickSettings {
            id: quicksettings
            escapeEnabled: !root.allOverlaysOpen
            height: Math.min(implicitHeight, Math.max(1, root.height - edgeLevels.height - root.rightPanelGap))
            originX: quickEdge.x + quickEdge.width / 2 - quicksettings.x
            onOpenChanged: if (!open) root.menuClosed("quicksettings")
            onSettingsRequested: root.settingsRequested("")
            onThemeRequested: origin => root.themeRequested(origin)
            keyboardOpen: root.virtualKeyboardOpen
            onKeyboardRequested: root.virtualKeyboardRequested()
        }

        Navbar {
            id: navbar
            escapeEnabled: !root.allOverlaysOpen
            originX: navbarEdge.x + navbarEdge.width / 2 - navbar.x
            onOpenChanged: if (!open) root.menuClosed("navbar")
            onNavigate: destination => {
                if (destination === "settings")
                    root.settingsRequested("")
                else if (destination === "notifications")
                    root.settingsRequested("notifications")
                else
                    root.openMenu(destination, false)
            }
        }

        DashboardPanel {
            id: dashboard
            escapeEnabled: !root.allOverlaysOpen
            notificationCenter: root.notificationCenter
            onOpenChanged: if (!open) root.menuClosed("dashboard")
            onLyricsRequested: (selectedSource, currentSource) => {
                dashboard.hide()
                root.lyricsRequested(selectedSource, currentSource)
            }
        }

        EdgeLevels {
            id: edgeLevels
            escapeEnabled: !root.allOverlaysOpen
            // Reserve the same space for Quick Settings whether it is open or closed.
            anchors.verticalCenterOffset: Math.min(0, Math.floor(quicksettings.y - root.rightPanelGap)
                - Math.ceil((root.height + height) / 2))
            onOpenChanged: if (!open) root.menuClosed("edgelevels")
        }

        EdgeTrigger {
            id: launcherEdge
            anchors.bottom: parent.bottom
            anchors.right: parent.horizontalCenter
            width: Math.floor(Math.min(110, parent.width / 4))
            height: 4
            available: root.edgesEnabled
            onEntered: root.openMenu("launcher", true)
        }

        EdgeTrigger {
            id: clipboardEdge
            anchors.bottom: parent.bottom
            anchors.left: parent.horizontalCenter
            width: launcherEdge.width
            height: launcherEdge.height
            available: root.edgesEnabled
            onEntered: root.openMenu("clipboard", true)
        }

        EdgeTrigger {
            id: workspacesEdge
            anchors.top: parent.top
            anchors.left: parent.left
            z: 11
            width: navbarEdge.width
            height: navbarEdge.height
            available: !root.interactionPaused && Preferences.edgeHover
                && !root.launcherAuthorizing && root.workspaceHoverArmed && !workspaces.dragging
                && (root.edgesEnabled || workspaces.open)
            onHoveredChanged: if (!hovered) root.workspaceHoverArmed = true
            onEntered: {
                if (workspaces.open) {
                    root.workspaceHoverArmed = false
                    workspaces.hide()
                } else if (!root.modalLauncher && (root.keyboardTypingMode || !root.menu
                        || root.hoverOpened || root.dmenuRequested)) {
                    root.workspaceHoverArmed = false
                    root.openMenu("workspaces", true)
                }
            }
        }

        EdgeTrigger {
            id: quickEdge
            anchors.bottom: parent.bottom
            anchors.right: parent.right
            width: Math.min(152, parent.width / 4)
            height: 4
            available: root.edgesEnabled
            onEntered: root.openMenu("quicksettings", true)
        }

        EdgeTrigger {
            id: navbarEdge
            anchors.top: parent.top
            anchors.right: parent.right
            width: Math.min(96, parent.width / 5)
            height: 4
            available: root.edgesEnabled
            onEntered: root.openMenu("navbar", true)
        }

        EdgeTrigger {
            id: dashboardEdge
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(200, parent.width / 3)
            height: 4
            available: root.edgesEnabled
            onEntered: root.openMenu("dashboard", true)
        }

        EdgeTrigger {
            id: levelsEdge
            anchors.right: parent.right
            anchors.verticalCenter: edgeLevels.verticalCenter
            width: 4
            height: Math.min(172, parent.height / 3)
            available: root.edgesEnabled
            onEntered: root.openMenu("edgelevels", true)
        }
    }

    QtObject {
        id: launcherControl
        function toggle() { root.toggleMenu("launcher") }
        function show() { root.openMenu("launcher", false) }
        function hide() { root.closeMenu("launcher") }
        function focusSearch() { root.focusMenu("launcher") }
    }

    QtObject {
        id: clipboardControl
        function toggle() { root.toggleMenu("clipboard") }
        function show() { root.openMenu("clipboard", false) }
        function hide() { root.closeMenu("clipboard") }
        function focusSearch() { root.focusMenu("clipboard") }
    }

    QtObject {
        id: quickControl
        function toggle() { root.toggleMenu("quicksettings") }
        function show() { root.openMenu("quicksettings", false) }
        function hide() { root.closeMenu("quicksettings") }
        function focusPanel() { root.focusMenu("quicksettings") }
    }
}
