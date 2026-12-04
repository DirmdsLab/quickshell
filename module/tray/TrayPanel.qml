pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import "../../core"
import "../../ui"

PanelCard {
    id: root

    signal windowRequested(string workspace, string address)
    property SystemTrayItem menuApp: null
    readonly property bool showingMenu: !!menuApp && menuApp.hasMenu
    readonly property int columns: Math.max(1, Math.floor((width - 28) / 48))
    readonly property int bodyHeight: showingMenu ? menuView.bodyHeight
        : Math.max(1, Math.min(3, Math.ceil(appList.count / columns))) * 48

    anchors.left: parent.left
    anchors.bottom: parent.bottom
    attachToLeft: true
    attachToBottom: true
    outlineFrame: false
    width: Math.max(1, Math.min(parent.width - 20,
        showingMenu ? 354 : 28 + 48 * Math.max(4, Math.min(appList.count, 7))))
    height: Math.max(1, Math.min(parent.height - 12, 76 + bodyHeight))

    onOpenChanged: {
        if (open) {
            menuApp = null
            if (Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE"))
                Hyprland.refreshToplevels()
        }
    }
    onVisibleChanged: if (!visible) menuApp = null

    function iconSource(source) {
        const prefix = "image://icon/"
        if (!source.startsWith(prefix))
            return source

        const [name, path] = source.slice(prefix.length).split("?path=", 2)
        if (name.startsWith("/"))
            return "file://" + name
        if (Quickshell.hasThemeIcon(name))
            return source
        if (path)
            return "file:///" + path.replace(/^\/+|\/+$/g, "") + "/" + name.split("/").pop()
        return ""
    }

    function identityKeys(values) {
        const keys = []
        for (const value of values) {
            if (!value)
                continue
            const name = String(value).trim().toLowerCase()
                .replace(/^(?:appindicator|statusnotifieritem)[-_. ]+/, "")
            const base = name.replace(/\.desktop$/, "")
            const tail = (base.match(/^(?:org|com|net|io|dev)\..+\.([^.]+)$/) || [])[1]
            for (const part of [name, base, tail]) {
                if (!part)
                    continue
                const key = part.replace(/(?:[-_. ]+(?:status[-_. ]*icon|tray(?:[-_. ]*icon)?|indicator|symbolic)(?:[-_. ]+\d+)?)+$/, "")
                    .replace(/[^a-z0-9]/g, "")
                if (key && !/^(app|application|desktop|tray|indicator|status|service)$/.test(key) && !keys.includes(key))
                    keys.push(key)
            }
        }
        return keys
    }

    function desktopEntry(app) {
        const direct = app.id ? DesktopEntries.byId(app.id) : null
        if (direct)
            return direct

        const entries = DesktopEntries.applications.values
        const keys = identityKeys([app.id, app.title, app.tooltipTitle])
        return entries.find(entry => identityKeys([entry.id, entry.startupClass, entry.name])
            .some(key => keys.includes(key))) || null
    }

    function desktopIcon(entry) {
        const icon = entry?.icon || ""
        if (!icon)
            return ""
        return icon.startsWith("/") ? "file://" + icon : Quickshell.iconPath(icon, true)
    }

    function openMenu(app) {
        if (open && app.hasMenu)
            menuApp = app
    }

    function activateApp(app, desktop) {
        const keys = identityKeys([app.id, desktop?.id, desktop?.startupClass, desktop?.name,
            app.title, app.tooltipTitle])
        const windows = Hyprland.toplevels.values.filter(window => window.workspace?.name && window.address
            && window.lastIpcObject?.mapped !== false
            && identityKeys([window.wayland?.appId, window.lastIpcObject?.initialClass,
                window.lastIpcObject?.class]).some(key => keys.includes(key)))
        const window = windows.find(candidate => candidate.activated)
            || windows.reduce((recent, candidate) => {
                const order = candidate.lastIpcObject?.focusHistoryID
                const best = recent?.lastIpcObject?.focusHistoryID
                return !recent || (order >= 0 && (!(best >= 0) || order < best)) ? candidate : recent
            }, null)
        if (window) {
            hide()
            windowRequested(window.workspace.name, window.address)
        } else if (app.hasMenu && (app.onlyMenu || keys.includes("sunshine"))) {
            openMenu(app)
        } else if (!app.onlyMenu) {
            hide()
            app.activate()
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 8

        RowLayout {
            Layout.fillWidth: true

            MaterialIconButton {
                visible: root.showingMenu
                glyph: "back"
                label: "Back"
                onClicked: menuView.back()
            }

            PanelLabel {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: root.showingMenu ? menuView.heading : "System tray"
                font.pixelSize: 23
                font.weight: Font.Medium
                elide: Text.ElideRight
            }

            MaterialIconButton {
                glyph: "close"
                label: "Close tray"
                onClicked: root.hide()
            }
        }

        PanelLabel {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: !root.showingMenu && appList.count === 0
            text: "No tray apps."
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            muted: true
        }

        GridView {
            id: appList

            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 0
            visible: !root.showingMenu && count > 0
            clip: true
            cellWidth: width / root.columns
            cellHeight: 48
            boundsBehavior: Flickable.StopAtBounds
            model: SystemTray.items
            keyNavigationEnabled: false

            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            delegate: Item {
                id: trayItem

                required property SystemTrayItem modelData
                readonly property var desktop: root.desktopEntry(modelData)
                readonly property string appName: modelData.title || modelData.tooltipTitle || modelData.id || "Tray app"
                readonly property string packagedIcon: root.desktopIcon(desktop)
                readonly property string originalIcon: root.iconSource(modelData.icon)
                property string failedPackagedIcon: ""
                width: appList.cellWidth
                height: appList.cellHeight
                activeFocusOnTab: true

                Keys.onReturnPressed: root.activateApp(modelData, desktop)
                Keys.onEnterPressed: root.activateApp(modelData, desktop)
                Keys.onSpacePressed: root.activateApp(modelData, desktop)
                Keys.onMenuPressed: root.openMenu(modelData)

                Accessible.role: Accessible.Button
                Accessible.name: appName
                Accessible.onPressAction: root.activateApp(modelData, desktop)

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 3
                    radius: 14
                    color: iconPointer.pressed ? Theme.surfaceHighest
                        : iconPointer.containsMouse ? Theme.surfaceHigh : "transparent"
                    border.width: trayItem.activeFocus ? 2 : 0
                    border.color: Theme.primary
                }

                Image {
                    id: appIcon
                    anchors.centerIn: parent
                    width: 28
                    height: 28
                    fillMode: Image.PreserveAspectFit
                    asynchronous: false
                    sourceSize: Qt.size(width, height)
                    source: trayItem.packagedIcon && trayItem.packagedIcon !== trayItem.failedPackagedIcon
                        ? trayItem.packagedIcon : trayItem.originalIcon
                    onStatusChanged: {
                        if (status === Image.Error && trayItem.packagedIcon !== trayItem.failedPackagedIcon)
                            trayItem.failedPackagedIcon = trayItem.packagedIcon
                    }
                }

                MaterialIcon {
                    anchors.centerIn: parent
                    visible: appIcon.status === Image.Null || appIcon.status === Image.Error
                    glyph: "apps"
                }

                MouseArea {
                    id: iconPointer
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton

                    onClicked: mouse => {
                        const app = trayItem.modelData
                        if (mouse.button === Qt.RightButton)
                            root.openMenu(app)
                        else if (mouse.button === Qt.MiddleButton)
                            app.secondaryActivate()
                        else
                            root.activateApp(app, trayItem.desktop)
                    }

                    onWheel: wheel => {
                        const delta = wheel.angleDelta.x || wheel.angleDelta.y ? wheel.angleDelta : wheel.pixelDelta
                        const horizontal = Math.abs(delta.x) > Math.abs(delta.y)
                        const amount = horizontal ? delta.x : delta.y
                        if (amount)
                            trayItem.modelData.scroll(amount, horizontal)
                    }
                }

                ToolTip.visible: iconPointer.containsMouse && !root.showingMenu
                ToolTip.delay: 500
                ToolTip.text: modelData.tooltipTitle || appName
            }
        }

        TrayMenu {
            id: menuView
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 0
            visible: root.showingMenu
            app: root.showingMenu ? root.menuApp : null
            onBackRequested: root.menuApp = null
            onActionTaken: root.hide()
        }
    }
}
