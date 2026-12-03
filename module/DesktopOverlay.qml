pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../core"
import "../ui"
import "launcher"
import "clipboard"
import "quicksettings"
import "navbar"

PanelWindow {
    id: root

    required property var modelData
    required property bool settingsOpen
    signal activated()
    signal settingsRequested(string page)

    property string menu: ""
    property bool hoverOpened: false
    property bool grabReady: false
    readonly property bool edgesEnabled: Preferences.edgeHover && !settingsOpen && menu !== "clipboard"
    readonly property bool modalLauncher: menu === "launcher" && launcher.modalInteraction
    readonly property bool overMenu: {
        switch (menu) {
        case "launcher": return launcherPointer.hovered || launcherEdge.hovered || modalLauncher
        case "quicksettings": return quicksettings.hovered || quickEdge.hovered
        case "navbar": return navbar.hovered || navbarEdge.hovered
        default: return false
        }
    }
    readonly property alias launcherShortcut: launcherControl
    readonly property alias clipboardShortcut: clipboardControl
    readonly property alias quickSettingsShortcut: quickControl

    screen: modelData
    anchors { top: true; right: true; bottom: true; left: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "uwu-overlay"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: !menu ? WlrKeyboardFocus.None
        : (!hoverOpened || menu === "launcher") ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand
    color: "transparent"
    visible: Preferences.edgeHover || !!menu || launcher.visible || clipboard.visible
        || quicksettings.visible || navbar.visible

    function itemFor(name) {
        switch (name) {
        case "launcher": return launcher
        case "clipboard": return clipboard
        case "quicksettings": return quicksettings
        case "navbar": return navbar
        default: return null
        }
    }

    function openMenu(name, viaHover) {
        if (viaHover && (settingsOpen || modalLauncher || (menu && !hoverOpened)))
            return

        if (menu === name) {
            if (!viaHover) {
                hoverOpened = false
                focusMenu(name)
            }
            return
        }

        const previous = itemFor(menu)
        closeDelay.stop()
        grabReady = false
        activated()
        menu = name
        hoverOpened = viaHover
        if (previous)
            previous.hide()
        itemFor(name).show()
        Qt.callLater(() => {
            if (root.menu === name)
                root.focusMenu(name)
        })
    }

    function closeMenu(name) {
        if (menu === name)
            itemFor(name).hide()
    }

    function toggleMenu(name) {
        if (menu === name)
            closeMenu(name)
        else
            openMenu(name, false)
    }

    function focusMenu(name) {
        if (menu !== name)
            return
        if (name === "launcher" || name === "clipboard")
            itemFor(name).focusSearch()
        else
            itemFor(name).focusPanel()
    }

    function menuClosed(name) {
        if (menu !== name)
            return
        menu = ""
        hoverOpened = false
        grabReady = false
        closeDelay.stop()
    }

    function updateHoverClose() {
        if (!hoverOpened || !menu || overMenu)
            closeDelay.stop()
        else
            closeDelay.restart()
    }

    onOverMenuChanged: updateHoverClose()
    onHoverOpenedChanged: updateHoverClose()
    onSettingsOpenChanged: {
        if (settingsOpen && menu)
            closeMenu(menu)
    }

    Timer {
        id: closeDelay
        interval: 550
        onTriggered: {
            if (root.hoverOpened && root.menu && !root.overMenu)
                root.closeMenu(root.menu)
        }
    }

    Timer {
        interval: 140
        running: !!root.menu && !root.hoverOpened && !root.grabReady
        onTriggered: root.grabReady = true
    }

    HyprlandFocusGrab {
        windows: [root]
        active: !!Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") && root.grabReady
            && !!root.menu && !root.hoverOpened

        onCleared: {
            if (root.grabReady && root.menu && !root.hoverOpened)
                root.closeMenu(root.menu)
        }
    }

    mask: Region {
        Region {
            x: Math.round(launcherEdge.x)
            y: Math.round(launcherEdge.y)
            width: root.edgesEnabled ? Math.round(launcherEdge.width) : 0
            height: launcherEdge.height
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
            x: Math.round(launcher.x)
            y: Math.round(launcher.y)
            width: launcher.open ? Math.round(launcher.width) : 0
            height: launcher.open ? Math.round(launcher.height) : 0
        }
        Region {
            x: Math.round(clipboard.x)
            y: Math.round(clipboard.y)
            width: clipboard.open ? Math.round(clipboard.width) : 0
            height: clipboard.open ? Math.round(clipboard.height) : 0
        }
        Region {
            x: Math.round(quicksettings.x)
            y: Math.round(quicksettings.y)
            width: quicksettings.open ? Math.round(quicksettings.width) : 0
            height: quicksettings.open ? Math.round(quicksettings.height) : 0
            topLeftRadius: quicksettings.cornerRadius
        }
        Region {
            x: Math.round(navbar.x)
            y: Math.round(navbar.y)
            width: navbar.open ? Math.round(navbar.width) : 0
            height: navbar.open ? Math.round(navbar.height) : 0
            bottomLeftRadius: navbar.cornerRadius
        }
        Region {
            width: root.modalLauncher ? root.width : 0
            height: root.modalLauncher ? root.height : 0
        }
    }

    Launcher {
        id: launcher
        onOpenChanged: if (!open) root.menuClosed("launcher")
        onSettingsRequested: root.settingsRequested("")

        HoverHandler {
            id: launcherPointer
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        }
    }

    Clipboard {
        id: clipboard
        onOpenChanged: if (!open) root.menuClosed("clipboard")
    }

    QuickSettings {
        id: quicksettings
        onOpenChanged: if (!open) root.menuClosed("quicksettings")
        onSettingsRequested: root.settingsRequested("")
    }

    Navbar {
        id: navbar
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

    EdgeTrigger {
        id: launcherEdge
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(220, parent.width / 2)
        height: 4
        available: root.edgesEnabled
        onEntered: root.openMenu("launcher", true)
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
