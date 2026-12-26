pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "../../core"
import "../../ui"

ColumnLayout {
    id: root

    spacing: 4

    SettingRow {
        Layout.fillWidth: true
        label: "Desktop audio bars"

        ActionButton {
            text: Preferences.desktopAudioBars.enabled ? "On" : "Off"
            selected: Preferences.desktopAudioBars.enabled
            onClicked: Preferences.updateDesktopAudioBars({ enabled: !Preferences.desktopAudioBars.enabled })
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Opacity (%)"

        AudioNumber {
            from: 0
            to: 100
            value: Preferences.desktopAudioBars.opacity
            Accessible.name: "Audio bar opacity"
            onValueModified: Preferences.updateDesktopAudioBars({ opacity: value })
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Max height (%)"

        AudioNumber {
            from: 5
            to: 100
            value: Preferences.desktopAudioBars.maximumHeight
            Accessible.name: "Maximum audio bar height"
            onValueModified: Preferences.updateDesktopAudioBars({ maximumHeight: value })
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Bar count"

        AudioNumber {
            from: 4
            to: 64
            value: Preferences.desktopAudioBars.barCount
            Accessible.name: "Audio bar count"
            onValueModified: Preferences.updateDesktopAudioBars({ barCount: value })
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Bar color"

        Rectangle {
            Layout.preferredWidth: 16
            Layout.preferredHeight: 16
            radius: 4
            color: Preferences.desktopAudioBars.color
            border.color: Theme.outline
            border.width: 1
        }

        EntryField {
            id: barColor

            Layout.preferredWidth: 100
            maximumLength: 7
            placeholderText: "#ffffff"
            text: Preferences.desktopAudioBars.color
            validator: RegularExpressionValidator { regularExpression: /#[0-9a-fA-F]{6}/ }
            Accessible.name: "Audio bar color (hex)"
            onAccepted: Preferences.updateDesktopAudioBars({ color: text.toLowerCase() })
        }

        ActionButton {
            text: "Set"
            enabled: barColor.acceptableInput && barColor.text.toLowerCase() !== Preferences.desktopAudioBars.color
            onClicked: Preferences.updateDesktopAudioBars({ color: barColor.text.toLowerCase() })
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
                selected: Preferences.desktopAudioBars.style === modelData.value
                onClicked: Preferences.updateDesktopAudioBars({ style: modelData.value })
            }
        }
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
