pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "../../core"
import "../../ui"

PanelWindow {
    id: root

    signal workspacesRequested()
    signal allOverlaysRequested()

    property bool open: false
    property string settingsPage: ""
    property point cursorPosition: Qt.point(0, 0)

    anchors { top: true; right: true; bottom: true; left: true }
    visible: true
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "uwu-desktop-context-menu"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    mask: Region {
        x: -1
        y: -1
        width: 1
        height: 1

        Region {
            x: Math.floor(menuCard.x)
            y: Math.floor(menuCard.y)
            width: root.open ? Math.ceil(menuCard.width) : 0
            height: Math.ceil(menuCard.height)
        }
    }

    function showAt(point) {
        cursorPosition = point
        showSettings("")
        grabDelay.restart()
        open = true
    }

    function showSettings(page) {
        settingsPage = page
        menuScroll.contentY = 0
    }

    function close() {
        open = false
        grabDelay.stop()
    }

    Connections {
        target: Hyprland
        enabled: root.open
        function onFocusedWorkspaceChanged() { root.close() }
    }

    HyprlandFocusGrab {
        windows: [root]
        active: root.open && !grabDelay.running
        onCleared: root.close()
    }

    Timer {
        id: grabDelay
        // Let the compositor apply the menu's input region before requesting the grab.
        interval: 50
    }

    Shortcut {
        sequence: "Escape"
        context: Qt.WindowShortcut
        enabled: root.open
        autoRepeat: false
        onActivated: root.close()
    }

    Rectangle {
        id: menuCard

        readonly property int inset: 7

        x: Math.max(0, Math.min(root.cursorPosition.x, root.width - width))
        y: Math.max(0, Math.min(root.cursorPosition.y, root.height - height))
        width: Math.max(1, Math.min(root.settingsPage ? 356 : 224, root.width))
        height: Math.max(1, Math.min(menuScroll.contentHeight + 2 * inset, root.height))
        radius: 16
        color: Theme.surfaceContainer
        border.width: 1
        border.color: Theme.outlineVariant
        opacity: root.open ? 1 : 0
        visible: root.open || opacity > 0
        enabled: root.open

        Behavior on opacity {
            NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
        }

        Flickable {
            id: menuScroll

            anchors.fill: parent
            anchors.margins: menuCard.inset
            contentWidth: width
            contentHeight: root.settingsPage ? settingsPanel.implicitHeight : actions.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height
            clip: true

            Column {
                id: actions
                width: menuCard.width - 2 * menuCard.inset
                spacing: 2
                visible: !root.settingsPage

                ContextAction {
                    text: Preferences.desktopWidgetsVisible ? "Hide Widgets" : "Show Widgets"
                    onClicked: {
                        root.close()
                        Preferences.apply("desktopWidgetsVisible", !Preferences.desktopWidgetsVisible)
                    }
                }

                ContextAction {
                    text: Preferences.desktopAudioBars.enabled ? "Hide Audio Bars" : "Show Audio Bars"
                    onClicked: {
                        root.close()
                        Preferences.updateDesktopAudioBars({ enabled: !Preferences.desktopAudioBars.enabled })
                    }
                }

                ContextAction {
                    text: "Audio Bar Settings"
                    onClicked: root.showSettings("audio")
                }

                ContextAction {
                    text: "Desktop Selection Settings"
                    onClicked: root.showSettings("selection")
                }

                ContextAction {
                    text: "Show Workspaces"
                    enabled: !Preferences.overlaysPaused
                    onClicked: {
                        root.close()
                        root.workspacesRequested()
                    }
                }

                ContextAction {
                    text: "Task Manager"
                    onClicked: {
                        root.close()
                        Quickshell.execDetached(["bash", Quickshell.env("HOME")
                            + "/File/Script/hyprland/taskmanager/taskmanager.sh"])
                    }
                }

                ContextAction {
                    text: "Show All Overlays"
                    enabled: !Preferences.overlaysPaused
                    onClicked: {
                        root.close()
                        root.allOverlaysRequested()
                    }
                }
            }

            Column {
                id: settingsPanel

                width: menuCard.width - 2 * menuCard.inset
                visible: !!root.settingsPage

                ContextAction {
                    text: "Back"
                    onClicked: root.showSettings("")
                }

                DesktopAudioSettings {
                    width: settingsPanel.width
                    visible: root.settingsPage === "audio"
                }

                DesktopSelectionSettings {
                    width: settingsPanel.width
                    visible: root.settingsPage === "selection"
                }
            }
        }
    }

    component ContextAction: ActionButton {
        width: actions.width
        height: 36
        flat: true
    }
}
