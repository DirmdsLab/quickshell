pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "../../core"
import "../../ui"

ColumnLayout {
    id: root

    property bool shared: false
    readonly property var settings: shared ? Preferences.sharedDesktopAudioBars : Preferences.desktopAudioBars

    function update(changes) {
        if (shared)
            Preferences.updateSharedDesktopAudioBars(changes)
        else
            Preferences.updateDesktopAudioBars(changes)
    }

    spacing: 4

    SettingRow {
        Layout.fillWidth: true
        label: "Desktop audio bars"

        ActionButton {
            text: root.settings.enabled ? "On" : "Off"
            selected: root.settings.enabled
            onClicked: root.update({ enabled: !root.settings.enabled })
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Opacity (%)"

        AudioNumber {
            from: 0
            to: 100
            value: root.settings.opacity
            Accessible.name: "Audio bar opacity"
            onValueModified: root.update({ opacity: value })
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Max height (%)"

        AudioNumber {
            from: 5
            to: 100
            value: root.settings.maximumHeight
            Accessible.name: "Maximum audio bar height"
            onValueModified: root.update({ maximumHeight: value })
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Bar count"

        AudioNumber {
            from: 4
            to: 64
            value: root.settings.barCount
            Accessible.name: "Audio bar count"
            onValueModified: root.update({ barCount: value })
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Bar gap (px)"

        AudioNumber {
            from: 0
            to: 48
            value: root.settings.barGap
            Accessible.name: "Audio bar spacing"
            onValueModified: root.update({ barGap: value })
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Bar style"

        Repeater {
            model: [
                { label: "Square", value: "square" },
                { label: "Rounded", value: "rounded" },
                { label: "Pill", value: "pill" }
            ]

            delegate: ActionButton {
                required property var modelData

                text: modelData.label
                leftPadding: 9
                rightPadding: 9
                selected: root.settings.style === modelData.value
                onClicked: root.update({ style: modelData.value })
            }
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Gradient"

        ActionButton {
            text: root.settings.gradientEnabled ? "On" : "Off"
            selected: root.settings.gradientEnabled
            onClicked: root.update({ gradientEnabled: !root.settings.gradientEnabled })
        }
    }

    SettingRow {
        Layout.fillWidth: true
        visible: root.settings.gradientEnabled
        label: "Gradient start (%)"
        detail: "Percentage of the maximum bar height."

        AudioNumber {
            from: 0
            to: 100
            value: root.settings.gradientStart
            Accessible.name: "Audio bar gradient start"
            onValueModified: root.update({ gradientStart: value })
        }
    }

    ColorPicker {
        Layout.fillWidth: true
        visible: !root.settings.gradientEnabled
        label: "Bar color"
        value: root.settings.color
        onSelected: color => root.update({ color: color })
    }

    ColorPicker {
        Layout.fillWidth: true
        visible: root.settings.gradientEnabled
        label: "Top color"
        value: root.settings.gradientTopColor
        onSelected: color => root.update({ gradientTopColor: color })
    }

    ColorPicker {
        Layout.fillWidth: true
        visible: root.settings.gradientEnabled
        label: "Bottom color"
        value: root.settings.gradientBottomColor
        onSelected: color => root.update({ gradientBottomColor: color })
    }

    component AudioNumber: SpinBox {
        Layout.preferredWidth: 120
        implicitHeight: 38
        palette.base: Theme.surfaceContainer
        palette.button: Theme.surfaceHigh
        palette.buttonText: Theme.surfaceText
        palette.text: Theme.surfaceText
    }
}
