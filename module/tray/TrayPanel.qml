pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.SystemTray
import "../../core"
import "../../ui"

PanelCard {
    id: root

    signal windowRequested(string workspace, string address)
    property SystemTrayItem selectedApp: null
    property var submenus: []
    property string discordProcess: ""
    property bool sunshineRunning: false
    readonly property var nativeApps: SystemTray.items.values
    readonly property var discordWindow: {
        const windows = Hyprland.toplevels.values.filter(window => window.workspace?.name && window.address
            && root.appKind([window.lastIpcObject?.class, window.lastIpcObject?.initialClass,
                window.wayland?.appId].filter(Boolean).join(" ")) === "discord")
        return windows.find(window => window.activated) || windows[0] || null
    }
    readonly property var apps: {
        const detected = nativeApps.filter(Boolean).map(item => ({
            item: item,
            kind: appKind([item.title, item.tooltipTitle, item.id].join(" ")),
            name: item.title || item.tooltipTitle || item.id || "Background app",
            subtitle: "",
            icon: item.icon
        }))
        if ((discordWindow || discordProcess) && !detected.some(entry => entry.kind === "discord")) {
            const desktop = desktopEntry(discordProcess || "discord")
            detected.push({
                kind: "discord",
                name: desktop?.name || "Discord",
                subtitle: discordWindow ? "Focus window" : "Open app",
                icon: iconFor(desktop, "discord")
            })
        }
        if (sunshineRunning && !detected.some(entry => entry.kind === "sunshine")) {
            detected.push({
                kind: "sunshine",
                name: "Sunshine",
                subtitle: "Open web interface",
                icon: iconFor(desktopEntry("sunshine"), "sunshine")
            })
        }
        return detected
    }
    readonly property bool showingMenu: !!selectedApp && selectedApp.hasMenu
    readonly property var currentMenu: submenus.length ? submenus[submenus.length - 1] : appMenu
    readonly property int appCount: apps.length
    readonly property int rowCount: showingMenu ? currentMenu.children.values.length : appCount

    anchors.left: parent.left
    anchors.bottom: parent.bottom
    attachToLeft: true
    attachToBottom: true
    width: parent ? Math.max(1, Math.min(340, parent.width - 20)) : 340
    height: Math.min(parent ? Math.max(1, parent.height - 12) : 350,
        68 + Math.max(54, Math.min(5, Math.max(appCount, rowCount)) * 53))

    onVisibleChanged: {
        if (!visible)
            selectedApp = null
    }

    onOpenChanged: {
        if (open && Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE"))
            Hyprland.refreshToplevels()
    }

    onShowingMenuChanged: {
        if (menuList)
            menuList.positionViewAtBeginning()
        if (!showingMenu) {
            const oldMenus = submenus
            submenus = []
            for (const submenu of oldMenus.reverse())
                submenu.destroy()
        }
    }

    function appKind(identity) {
        if (/(^|[^a-z])discord(?:canary|ptb)?([^a-z]|$)/i.test(identity))
            return "discord"
        if (/(^|[^a-z])sunshine([^a-z]|$)/i.test(identity))
            return "sunshine"
        return ""
    }

    function desktopEntry(name) {
        const entries = DesktopEntries.applications.values
        return entries.find(entry => entry.id.toLowerCase().replace(/\.desktop$/, "") === name)
            || entries.find(entry => entry.id.toLowerCase().replace(/\.desktop$/, "").endsWith("." + name))
            || null
    }

    function iconFor(entry, fallback) {
        const icon = entry?.icon || fallback
        return icon.startsWith("/") ? "file://" + icon : Quickshell.iconPath(icon, true)
    }

    function activateRow(entry) {
        if (entry.item) {
            activateApp(entry.item)
            return
        }

        root.hide()
        if (entry.kind === "sunshine") {
            Quickshell.execDetached(["xdg-open", "https://localhost:47990"])
        } else if (discordWindow) {
            root.windowRequested(discordWindow.workspace.name, discordWindow.address)
        } else if (entry.kind === "discord") {
            const name = discordProcess || "discord"
            const desktop = desktopEntry(name)
            if (desktop)
                desktop.execute()
            else
                Quickshell.execDetached([name])
        }
    }

    Timer {
        interval: 3000
        running: root.open
        triggeredOnStart: true
        repeat: true
        onTriggered: if (!appScan.running) appScan.running = true
    }

    Process {
        id: appScan
        command: ["bash", Quickshell.shellPath("scripts/tray-apps")]
        stdout: SplitParser {
            onRead: line => {
                if (line.startsWith("discord="))
                    root.discordProcess = line.slice(8).trim()
                else if (line.startsWith("sunshine="))
                    root.sunshineRunning = line.trim() === "sunshine=sunshine"
            }
        }
    }

    function activateApp(app) {
        if (app.onlyMenu)
            openAppMenu(app)
        else
            app.activate()
    }

    function openAppMenu(app) {
        if (app.hasMenu)
            selectedApp = app
    }

    function enterSubmenu(entry) {
        const submenu = submenuComponent.createObject(root, { menu: entry, title: entry.text })
        if (submenu) {
            submenus = submenus.concat([submenu])
            menuList.positionViewAtBeginning()
        }
    }

    function back() {
        if (!submenus.length) {
            selectedApp = null
            return
        }
        const submenu = currentMenu
        submenus = submenus.slice(0, -1)
        submenu.destroy()
        menuList.positionViewAtBeginning()
    }

    QsMenuOpener {
        id: appMenu
        menu: root.showingMenu ? root.selectedApp.menu : null
    }

    Component {
        id: submenuComponent
        QsMenuOpener { property string title: "" }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 7

        RowLayout {
            Layout.fillWidth: true

            ActionButton {
                visible: root.showingMenu
                text: "‹"
                Accessible.name: "Back"
                onClicked: root.back()
            }

            PanelLabel {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: root.showingMenu
                    ? (root.submenus.length ? root.currentMenu.title
                        : root.selectedApp.title || root.selectedApp.id || "App menu")
                    : "System tray"
                font.pixelSize: 17
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
        }

        PanelLabel {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: root.rowCount === 0
            text: root.showingMenu ? "No actions available." : "No tray apps."
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            wrapMode: Text.Wrap
            muted: true
        }

        ListView {
            id: appList

            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 0
            visible: !root.showingMenu && root.rowCount > 0
            clip: true
            spacing: 5
            boundsBehavior: Flickable.StopAtBounds
            model: root.apps

            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            delegate: RowLayout {
                id: appRow

                required property var modelData
                width: appList.width
                height: 48
                spacing: 5

                ActionButton {
                    id: appButton
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumWidth: 0
                    text: appRow.modelData.name
                    onClicked: root.activateRow(appRow.modelData)

                    contentItem: RowLayout {
                        spacing: 10

                        Item {
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 28

                            Image {
                                id: appIcon
                                anchors.fill: parent
                                source: appRow.modelData.icon || ""
                                sourceSize: Qt.size(28, 28)
                                fillMode: Image.PreserveAspectFit
                            }

                            PanelLabel {
                                anchors.centerIn: parent
                                visible: appIcon.status !== Image.Ready
                                text: appRow.modelData.name.slice(0, 1).toUpperCase()
                                font.weight: Font.DemiBold
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            spacing: 0

                            PanelLabel {
                                Layout.fillWidth: true
                                text: appButton.text
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }

                            PanelLabel {
                                Layout.fillWidth: true
                                text: appRow.modelData.subtitle
                                visible: !!text
                                muted: true
                                elide: Text.ElideRight
                            }
                        }
                    }

                    TapHandler {
                        enabled: !!appRow.modelData.item
                        acceptedButtons: Qt.RightButton | Qt.MiddleButton
                        onTapped: (eventPoint, button) => {
                            if (button === Qt.RightButton)
                                root.openAppMenu(appRow.modelData.item)
                            else
                                appRow.modelData.item.secondaryActivate()
                        }
                    }
                }

                ActionButton {
                    Layout.preferredWidth: 36
                    Layout.fillHeight: true
                    visible: !!appRow.modelData.item && appRow.modelData.item.hasMenu
                    text: "⋮"
                    leftPadding: 0
                    rightPadding: 0
                    Accessible.name: appRow.modelData.name + " menu"
                    onClicked: root.openAppMenu(appRow.modelData.item)
                }
            }
        }

        ListView {
            id: menuList

            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 0
            visible: root.showingMenu && root.rowCount > 0
            clip: true
            spacing: 5
            boundsBehavior: Flickable.StopAtBounds
            model: root.showingMenu ? root.currentMenu.children : null

            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            delegate: Item {
                id: menuRow

                required property QsMenuEntry modelData
                width: menuList.width
                height: modelData.isSeparator ? 9 : 40

                Rectangle {
                    visible: menuRow.modelData.isSeparator
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: 1
                    color: Theme.outlineVariant
                }

                ActionButton {
                    anchors.fill: parent
                    visible: !menuRow.modelData.isSeparator
                    enabled: menuRow.modelData.enabled
                    text: {
                        const entry = menuRow.modelData
                        const check = entry.buttonType === QsMenuButtonType.None ? ""
                            : entry.checkState === Qt.Checked ? "✓  "
                            : entry.checkState === Qt.PartiallyChecked ? "−  " : "○  "
                        return check + entry.text + (entry.hasChildren ? "  ›" : "")
                    }
                    onClicked: {
                        if (menuRow.modelData.hasChildren) {
                            root.enterSubmenu(menuRow.modelData)
                        } else {
                            menuRow.modelData.triggered()
                            root.selectedApp = null
                        }
                    }
                }
            }
        }
    }
}
