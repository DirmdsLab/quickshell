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

        // Tint the glass with the live shell palette; Hyprland blurs the
        // background through its dedicated layer rule, not a QML screenshot.
        function glassTint(base, alpha, accentMix) {
            const accent = Theme.primary
            return Qt.rgba(base.r + (accent.r - base.r) * accentMix,
                           base.g + (accent.g - base.g) * accentMix,
                           base.b + (accent.b - base.b) * accentMix, alpha)
        }

        x: Math.max(0, Math.min(root.cursorPosition.x, root.width - width))
        y: Math.max(0, Math.min(root.cursorPosition.y, root.height - height))
        width: Math.max(1, Math.min(root.settingsPage ? 356 : 198, root.width))
        height: Math.max(1, Math.min(menuScroll.contentHeight + 2 * inset, root.height))
        radius: 18
        antialiasing: true
        gradient: Gradient {
            GradientStop { position: 0.0; color: menuCard.glassTint(Theme.surfaceHigh, 0.83, 0.09) }
            GradientStop { position: 0.18; color: menuCard.glassTint(Theme.surfaceContainer, 0.77, 0.05) }
            GradientStop { position: 0.62; color: menuCard.glassTint(Theme.surfaceContainer, 0.73, 0.04) }
            GradientStop { position: 1.0; color: menuCard.glassTint(Theme.surfaceLow, 0.79, 0.06) }
        }
        border.width: 1
        border.color: menuCard.glassTint(Theme.outline, 0.48, 0.20)
        opacity: root.open ? 1 : 0
        visible: root.open || opacity > 0
        enabled: root.open

        Behavior on opacity {
            NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
        }

        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: Math.max(0, menuCard.radius - 1)
            antialiasing: true
            color: "transparent"
            border.width: 1
            border.color: Theme.modeColor(Qt.rgba(1, 1, 1, 0.50), Qt.rgba(1, 1, 1, 0.10))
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
                    text: Preferences.desktopWidgetsVisible ? "Hide widgets" : "Show widgets"
                    onClicked: {
                        root.close()
                        Preferences.setDesktopWidgetsVisible(!Preferences.desktopWidgetsVisible)
                    }
                }

                ContextAction {
                    text: Preferences.desktopAudioBars.enabled ? "Hide bars" : "Show bars"
                    onClicked: {
                        root.close()
                        Preferences.updateDesktopAudioBars({ enabled: !Preferences.desktopAudioBars.enabled })
                    }
                }

                ContextAction {
                    text: "Bar settings"
                    onClicked: root.showSettings("audio")
                }

                ContextAction {
                    text: "Selection settings"
                    onClicked: root.showSettings("selection")
                }

                ContextAction {
                    text: "Workspaces"
                    enabled: !Preferences.overlaysPaused
                    onClicked: {
                        root.close()
                        root.workspacesRequested()
                    }
                }

                ContextAction {
                    text: "Task manager"
                    onClicked: {
                        root.close()
                        Quickshell.execDetached(["bash", Quickshell.env("HOME")
                            + "/File/Script/hyprland/taskmanager/taskmanager.sh"])
                    }
                }

                ContextAction {
                    text: "All overlays"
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
        id: action
        width: menuCard.width - 2 * menuCard.inset
        height: 32
        flat: true
        font.pixelSize: 13
        font.weight: Font.Medium
        leftPadding: 12
        rightPadding: 12
        topPadding: 4
        bottomPadding: 4

        contentItem: Text {
            text: action.text
            textFormat: Text.PlainText
            font: action.font
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignLeft
            verticalAlignment: Text.AlignVCenter
            color: Theme.surfaceText
            opacity: action.enabled ? 1 : 0.48
        }

        background: Rectangle {
            radius: 10
            antialiasing: true
            color: menuCard.glassTint(Theme.primaryContainer,
                !action.enabled ? 0 : action.down ? 0.48 : action.hovered || action.visualFocus ? 0.30 : 0,
                0.05)
            border.width: action.enabled && action.visualFocus ? 1 : 0
            border.color: Theme.primary
            Behavior on color {
                ColorAnimation { duration: 130; easing.type: Easing.OutCubic }
            }
        }
    }
}
