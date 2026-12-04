pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../../core"
import "../../ui"

ColumnLayout {
    id: root

    signal launcherRequested()

    property string currentDefault: ""
    readonly property var associations: [
        { label: "Web browser", types: ["x-scheme-handler/http", "x-scheme-handler/https"], categories: ["WebBrowser"] },
        { label: "File manager", types: ["inode/directory"], categories: ["FileManager"] },
        { label: "Image viewer", types: ["image/png", "image/jpeg"], categories: ["Viewer", "Graphics"] },
        { label: "PDF reader", types: ["application/pdf"], categories: ["Viewer", "Office"] },
        { label: "Text editor", types: ["text/plain"], categories: ["TextEditor"] }
    ]
    readonly property var association: associations[associationType.currentIndex] || associations[0]
    readonly property var apps: DesktopEntries.applications.values.filter(entry =>
        !entry.noDisplay && (entry.categories.some(category => association.categories.includes(category))
            || desktopId(entry) === currentDefault))
        .sort((left, right) => left.name.localeCompare(right.name))

    spacing: 8

    function desktopId(entry) {
        return entry.id.endsWith(".desktop") ? entry.id : entry.id + ".desktop"
    }

    function readDefault() {
        query.exec([SystemState.helper, "run", "xdg-mime", "query", "default", association.types[0]])
    }

    Process {
        id: query
        stdout: StdioCollector { id: result }
        onExited: (code, status) => root.currentDefault = code === 0 && status === 0 ? result.text.trim() : ""
    }

    Connections {
        target: SystemState
        function onMessageChanged() {
            if (SystemState.message === "Default app updated.")
                root.readDefault()
        }
    }

    Component.onCompleted: readDefault()

    SettingRow {
        Layout.fillWidth: true
        label: "Installed apps"
        detail: "Browse and launch installed desktop applications."

        ActionButton {
            text: "Open Launcher"
            enabled: !Preferences.overlaysPaused
            onClicked: root.launcherRequested()
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Default apps"
        detail: root.apps.find(entry => root.desktopId(entry) === root.currentDefault)?.name
            || root.currentDefault || "No default selected"

        ChoiceBox {
            id: associationType
            Layout.preferredWidth: 132
            model: root.associations.map(item => item.label)
            onActivated: {
                appChoice.currentIndex = -1
                root.readDefault()
            }
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Choose application"
        detail: root.apps.length ? root.association.label : "No matching desktop applications"

        ChoiceBox {
            id: appChoice
            Layout.preferredWidth: 158
            model: root.apps.map(entry => entry.name)
            currentIndex: -1
            displayText: currentIndex >= 0 ? currentText : "Select an app"
        }

        ActionButton {
            text: "Apply"
            enabled: appChoice.currentIndex >= 0 && appChoice.currentIndex < root.apps.length
                && !SystemState.action
            onClicked: {
                const entry = root.apps[appChoice.currentIndex]
                SystemState.run("Default app", ["xdg-mime", "default", root.desktopId(entry)].concat(root.association.types))
            }
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Flatpak permissions"
        detail: SystemState.status.permissions === "yes" ? "Review application sandbox permissions."
            : "Install Flatseal to manage Flatpak permissions."

        ActionButton {
            text: "Open Flatseal"
            enabled: SystemState.status.permissions === "yes"
            onClicked: Quickshell.execDetached(["flatseal"])
        }
    }
}
