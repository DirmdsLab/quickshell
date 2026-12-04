pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.SystemTray
import "../../core"
import "../../ui"

Item {
    id: root

    required property SystemTrayItem app
    property var submenus: []
    readonly property QsMenuOpener currentMenu: submenus.length ? submenus[submenus.length - 1] : appMenu
    readonly property string heading: submenus.length ? submenus[submenus.length - 1].heading
        : app?.title || app?.tooltipTitle || app?.id || "App menu"
    readonly property real bodyHeight: Math.max(46, Math.min(280, menuList.contentHeight))

    signal backRequested()
    signal actionTaken()

    onAppChanged: {
        const oldMenus = submenus
        submenus = []
        for (let index = oldMenus.length - 1; index >= 0; --index)
            oldMenus[index].destroy()
        if (menuList)
            menuList.positionViewAtBeginning()
    }

    function label(text) {
        return text.replace(/&&|&(?=.)/g, token => token === "&&" ? "&" : "")
    }

    function back() {
        if (!submenus.length) {
            backRequested()
            return
        }

        const closing = currentMenu
        submenus = submenus.slice(0, -1)
        closing.destroy()
        menuList.positionViewAtBeginning()
    }

    function choose(entry) {
        if (!app || !entry.enabled || entry.isSeparator)
            return

        if (entry.hasChildren) {
            const submenu = submenuFactory.createObject(root, { menu: entry, heading: label(entry.text) })
            if (submenu) {
                submenus = submenus.concat([submenu])
                menuList.positionViewAtBeginning()
            }
            return
        }

        const shouldClose = entry.buttonType === QsMenuButtonType.None
        const selectedApp = app
        entry.triggered()
        if (shouldClose)
            Qt.callLater(() => { if (root.app === selectedApp) root.actionTaken() })
    }

    QsMenuOpener {
        id: appMenu
        menu: root.app?.menu ?? null
    }

    Component {
        id: submenuFactory
        QsMenuOpener { property string heading: "" }
    }

    ListView {
        id: menuList

        anchors.fill: parent
        clip: true
        spacing: 4
        boundsBehavior: Flickable.StopAtBounds
        model: root.app ? root.currentMenu.children : null

        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        delegate: Item {
            id: row

            required property QsMenuEntry modelData
            readonly property bool radio: modelData.buttonType === QsMenuButtonType.RadioButton
            readonly property bool toggle: modelData.buttonType !== QsMenuButtonType.None
            readonly property bool checked: modelData.checkState === Qt.Checked
            readonly property bool partial: modelData.checkState === Qt.PartiallyChecked
            width: menuList.width
            height: modelData.isSeparator ? 9 : 42

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                height: 1
                visible: row.modelData.isSeparator
                color: Theme.outlineVariant
            }

            ActionButton {
                id: action

                anchors.fill: parent
                anchors.rightMargin: 5
                visible: !row.modelData.isSeparator
                enabled: row.modelData.enabled
                text: root.label(row.modelData.text)
                leftPadding: 12
                rightPadding: 10
                onClicked: root.choose(row.modelData)

                contentItem: RowLayout {
                    spacing: 10
                    opacity: action.enabled ? 1 : 0.52

                    Image {
                        source: row.modelData.icon
                        visible: status === Image.Ready && !row.toggle
                        Layout.preferredWidth: 18
                        Layout.preferredHeight: 18
                        sourceSize: Qt.size(18, 18)
                        fillMode: Image.PreserveAspectFit
                        asynchronous: false
                    }

                    Rectangle {
                        visible: row.toggle
                        Layout.preferredWidth: 18
                        Layout.preferredHeight: 18
                        radius: row.radio ? 9 : 5
                        color: !row.radio && (row.checked || row.partial) ? Theme.primary : "transparent"
                        border.width: 1
                        border.color: row.checked || row.partial ? Theme.primary : Theme.outline

                        MaterialIcon {
                            anchors.centerIn: parent
                            visible: !row.radio && row.checked
                            size: 14
                            glyph: "check"
                            tint: Theme.primaryText
                        }

                        Rectangle {
                            anchors.centerIn: parent
                            visible: (row.radio && row.checked) || row.partial
                            width: 8
                            height: row.partial ? 2 : 8
                            radius: height / 2
                            color: row.radio ? Theme.primary : Theme.primaryText
                        }
                    }

                    PanelLabel {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        text: action.text
                        elide: Text.ElideRight
                    }

                    MaterialIcon {
                        visible: row.modelData.hasChildren
                        glyph: "forward"
                        size: 17
                    }
                }
            }
        }
    }

    PanelLabel {
        anchors.fill: parent
        visible: menuList.count === 0
        text: "No actions available."
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        muted: true
    }
}
