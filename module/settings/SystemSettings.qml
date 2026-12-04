pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../../core"
import "../../core/GpuMetrics.js" as GpuMetrics
import "../../ui"

ColumnLayout {
    id: root

    spacing: 8

    readonly property bool cropOpen: profileCrop.visible

    function choosePhoto() { photoDialog.open() }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    property var specs: ({})
    property var gpuDevices: []
    readonly property var gpuChoices: [{ key: "", label: "Automatic" }].concat(gpuDevices.map((device, index) => ({
        key: device.key,
        label: device.id ? device.name + " · " + device.id
            : gpuDevices.some(other => other !== device && other.name === device.name)
                ? device.name + " · " + (index + 1) : device.name
    })))
    readonly property string loginName: specs.username || Quickshell.env("USER") || ""
    readonly property string displayName: specs.displayName || loginName || "Local user"

    Process {
        command: [SystemState.helper, "system-specs"]
        running: true

        stdout: StdioCollector { id: systemSpecs }

        onExited: (code, status) => {
            if (code !== 0 || status !== 0)
                return
            const info = {}
            for (const line of systemSpecs.text.split("\n")) {
                const separator = line.indexOf("=")
                if (separator > 0)
                    info[line.slice(0, separator)] = line.slice(separator + 1)
            }
            root.specs = info
        }
    }

    Process {
        id: gpuScan
        command: ["bash", Quickshell.shellPath("scripts/dashboard-metrics"), "gpu"]
        running: true
        stdout: StdioCollector { id: gpuReport }

        onExited: (code, status) => {
            if (code === 0 && status === 0)
                root.gpuDevices = GpuMetrics.read(gpuReport.text)
        }
    }

    FileDialog {
        id: photoDialog
        title: "Choose a profile photo"
        parentWindow: root.Window.window
        fileMode: FileDialog.OpenFile
        nameFilters: ["Images (*.jpg *.jpeg *.png *.webp *.bmp *.avif)", "All files (*)"]
        onAccepted: profileCrop.choose(selectedFile)
    }

    ProfileCropDialog { id: profileCrop }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: accountContent.implicitHeight + 30
        radius: 24
        color: Theme.primaryContainer

        RowLayout {
            id: accountContent
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 15
            anchors.rightMargin: 15
            y: 15
            spacing: 13

            ProfileAvatar {
                id: avatar
                Layout.preferredWidth: 72
                Layout.preferredHeight: 72
                initials: root.displayName.trim().split(/\s+/).slice(0, 2)
                    .map(part => part.charAt(0).toUpperCase()).join("") || "?"
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 4

                PanelLabel {
                    Layout.fillWidth: true
                    text: root.displayName
                    color: Theme.primaryContainerText
                    font.pixelSize: 21
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                PanelLabel {
                    Layout.fillWidth: true
                    text: [root.loginName ? "@" + root.loginName : "", SystemState.status.host].filter(Boolean).join(" · ")
                    color: Theme.primaryContainerText
                    opacity: 0.83
                    elide: Text.ElideRight
                    font.pixelSize: 12
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: 6

                    ActionButton {
                        text: Preferences.hasProfilePhoto ? "Change photo" : "Choose photo"
                        enabled: !Preferences.profilePhotoBusy
                        onClicked: root.choosePhoto()
                    }

                    ActionButton {
                        text: "Remove photo"
                        visible: Preferences.hasProfilePhoto
                        enabled: !Preferences.profilePhotoBusy
                        onClicked: Preferences.removeProfilePhoto()
                    }
                }

                PanelLabel {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: Preferences.profilePhotoError
                        || (avatar.photoFailed ? "The saved photo could not be opened." : "")
                    wrapMode: Text.Wrap
                    color: Theme.primaryContainerText
                    font.pixelSize: 12
                }
            }
        }
    }

    PanelLabel {
        Layout.topMargin: 6
        text: "Device specifications"
        font.weight: Font.DemiBold
    }

    SettingRow {
        Layout.fillWidth: true
        label: SystemState.status.system || "Operating system"
        detail: [root.specs.model, SystemState.status.kernel, SystemState.status.architecture]
            .filter(Boolean).join(" · ")
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Processor"
        detail: [root.specs.processor, root.specs.threads ? root.specs.threads + " logical processors" : ""]
            .filter(Boolean).join(" · ") || "Unavailable"
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Memory"
        detail: root.specs.memory || "Unavailable"
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Graphics"
        detail: root.specs.graphics || "Unavailable"
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Performance GPU"
        detail: gpuScan.running ? "Detecting graphics adapters…"
            : root.gpuDevices.length ? "Adapter shown in Dashboard → Performance." : "No GPU metrics detected."

        ChoiceBox {
            Layout.preferredWidth: 215
            Accessible.name: "Performance GPU"
            enabled: root.gpuDevices.length > 0
            textRole: "label"
            valueRole: "key"
            model: root.gpuChoices
            currentIndex: Math.max(0, root.gpuChoices.findIndex(choice => choice.key === Preferences.performanceGpu))
            onActivated: index => Preferences.apply("performanceGpu", root.gpuChoices[index].key)
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Performance update interval"
        detail: "Time between readings in Dashboard → Performance."

        SpinBox {
            implicitWidth: 150
            Accessible.name: "Performance update interval"
            from: Preferences.minimumPerformanceIntervalMs
            to: Preferences.maximumPerformanceIntervalMs
            stepSize: 250
            value: Preferences.performanceIntervalMs
            textFromValue: (amount, locale) => amount.toLocaleString(locale, "f", 0) + " ms"
            palette.base: Theme.surfaceHigh
            palette.text: Theme.surfaceText
            palette.button: Theme.surfaceHigh
            palette.buttonText: Theme.surfaceText
            onValueModified: Preferences.apply("performanceIntervalMs", value)
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Battery"
        detail: SystemState.battery ? Math.round(SystemState.battery.percentage * 100) + "%"
            + (SystemState.battery.healthSupported ? " · Health " + Math.round(SystemState.battery.healthPercentage * 100) + "%" : "")
            : "No laptop battery detected"
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Battery saver"
        detail: SystemState.status.profile ? "Power profile: " + SystemState.status.profile
            : "Power Profiles Daemon is unavailable."

        ActionButton {
            selected: SystemState.status.profile === "power-saver"
            text: selected ? "Turn off" : "Turn on"
            enabled: !!SystemState.status.profile && !SystemState.action
            onClicked: SystemState.control("Battery saver", ["profile", selected ? "balanced" : "power-saver"])
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Home storage"
        detail: SystemState.status.storage || "Reading storage…"

        ActionButton {
            text: "Open Home"
            onClicked: SystemState.openHome()
        }

        ActionButton {
            text: "Open Cache"
            onClicked: SystemState.openCache()
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Screen lock"
        detail: "Lock the current Hyprland session."

        ActionButton {
            text: "Lock now"
            enabled: SystemState.status.lock === "yes"
            onClicked: SystemState.lock()
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Date & time"
        detail: Qt.formatDateTime(clock.date, "dddd, d MMMM yyyy · hh:mm")
            + (SystemState.status.timezone ? " · " + SystemState.status.timezone : "")
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Session language"
        detail: SystemState.status.locale || "Reading system locale…"
    }

    SettingRow {
        Layout.fillWidth: true
        label: "System updates"
        detail: SystemState.status.updates ? "Open your software manager."
            : "Updates are managed by your distribution's package manager."

        ActionButton {
            text: "Open updates"
            enabled: !!SystemState.status.updates
            onClicked: SystemState.openUpdates()
        }
    }
}
