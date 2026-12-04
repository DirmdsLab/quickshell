pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.SystemTray
import "../../core"
import "../../ui"

PanelCard {
    id: root

    property SystemTrayItem selectedApp: null
    property var submenus: []
    readonly property bool showingMenu: !!selectedApp && selectedApp.hasMenu
    readonly property var currentMenu: submenus.length ? submenus[submenus.length - 1] : appMenu
    readonly property int appCount: SystemTray.items.values.length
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
            model: SystemTray.items

            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            delegate: RowLayout {
                id: appRow

                required property SystemTrayItem modelData
                readonly property string appName: modelData.title || modelData.tooltipTitle || modelData.id || "Background app"
                width: appList.width
                height: 48
                spacing: 5

                ActionButton {
                    id: appButton
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumWidth: 0
                    text: appRow.appName
                    onClicked: root.activateApp(appRow.modelData)

                    contentItem: RowLayout {
                        spacing: 10

                        Item {
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 28

                            Image {
                                id: appIcon
                                anchors.fill: parent
                                source: appRow.modelData.icon
                                sourceSize: Qt.size(28, 28)
                                fillMode: Image.PreserveAspectFit
                            }

                            PanelLabel {
                                anchors.centerIn: parent
                                visible: appIcon.status !== Image.Ready
                                text: appRow.appName.slice(0, 1).toUpperCase()
                                font.weight: Font.DemiBold
                            }
                        }

                        PanelLabel {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            text: appButton.text
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                    }

                    TapHandler {
                        acceptedButtons: Qt.RightButton | Qt.MiddleButton
                        onTapped: (eventPoint, button) => {
                            if (button === Qt.RightButton)
                                root.openAppMenu(appRow.modelData)
                            else
                                appRow.modelData.secondaryActivate()
                        }
                    }
                }

                ActionButton {
                    Layout.preferredWidth: 36
                    Layout.fillHeight: true
                    visible: appRow.modelData.hasMenu
                    text: "⋮"
                    leftPadding: 0
                    rightPadding: 0
                    Accessible.name: appRow.appName + " menu"
                    onClicked: root.openAppMenu(appRow.modelData)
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
