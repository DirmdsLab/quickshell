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
        label: "Bar gap (px)"

        AudioNumber {
            from: 0
            to: 48
            value: Preferences.desktopAudioBars.barGap
            Accessible.name: "Audio bar spacing"
            onValueModified: Preferences.updateDesktopAudioBars({ barGap: value })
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

    SettingRow {
        Layout.fillWidth: true
        label: "Gradient"

        ActionButton {
            text: Preferences.desktopAudioBars.gradientEnabled ? "On" : "Off"
            selected: Preferences.desktopAudioBars.gradientEnabled
            onClicked: Preferences.updateDesktopAudioBars({ gradientEnabled: !Preferences.desktopAudioBars.gradientEnabled })
        }
    }

    SettingRow {
        Layout.fillWidth: true
        visible: Preferences.desktopAudioBars.gradientEnabled
        label: "Gradient start (%)"
        detail: "Percentage of the maximum bar height."

        AudioNumber {
            from: 0
            to: 100
            value: Preferences.desktopAudioBars.gradientStart
            Accessible.name: "Audio bar gradient start"
            onValueModified: Preferences.updateDesktopAudioBars({ gradientStart: value })
        }
    }

    AudioColorPicker {
        Layout.fillWidth: true
        visible: !Preferences.desktopAudioBars.gradientEnabled
        label: "Bar color"
        value: Preferences.desktopAudioBars.color
        onSelected: color => Preferences.updateDesktopAudioBars({ color: color })
    }

    AudioColorPicker {
        Layout.fillWidth: true
        visible: Preferences.desktopAudioBars.gradientEnabled
        label: "Top color"
        value: Preferences.desktopAudioBars.gradientTopColor
        onSelected: color => Preferences.updateDesktopAudioBars({ gradientTopColor: color })
    }

    AudioColorPicker {
        Layout.fillWidth: true
        visible: Preferences.desktopAudioBars.gradientEnabled
        label: "Bottom color"
        value: Preferences.desktopAudioBars.gradientBottomColor
        onSelected: color => Preferences.updateDesktopAudioBars({ gradientBottomColor: color })
    }

    component AudioNumber: SpinBox {
        Layout.preferredWidth: 120
        implicitHeight: 38
        palette.base: Theme.surfaceContainer
        palette.button: Theme.surfaceHigh
        palette.buttonText: Theme.surfaceText
        palette.text: Theme.surfaceText
    }

    component AudioColorPicker: ColumnLayout {
        id: picker

        required property string label
        required property string value
        signal selected(string color)

        spacing: 2

        SettingRow {
            Layout.fillWidth: true
            label: picker.label

            Rectangle {
                Layout.preferredWidth: 16
                Layout.preferredHeight: 16
                radius: 4
                color: picker.value
                border.color: Theme.outline
                border.width: 1
            }

            EntryField {
                id: hexField

                Layout.preferredWidth: 100
                maximumLength: 7
                text: picker.value
                validator: RegularExpressionValidator { regularExpression: /#[0-9a-fA-F]{6}/ }
                Accessible.name: picker.label + " (hex)"
                onAccepted: picker.selected(text.toLowerCase())
            }

            ActionButton {
                text: "Set"
                enabled: hexField.acceptableInput && hexField.text.toLowerCase() !== picker.value
                onClicked: picker.selected(hexField.text.toLowerCase())
            }
        }

        Flow {
            Layout.fillWidth: true
            Layout.leftMargin: 8
            Layout.rightMargin: 8
            spacing: 6

            Repeater {
                model: ["#ffffff", "#bfc8d6", "#545d70", "#16181d", "#ff6b6b", "#ffae57", "#ffe66d",
                    "#b4f06c", "#53d9a9", "#56d9e8", "#7aa2f7", "#a996ff", "#d896ff", "#ff93c9"]

                delegate: Button {
                    id: swatch

                    required property string modelData
                    readonly property bool selected: modelData === picker.value
                    width: 27
                    height: 27
                    padding: 0
                    hoverEnabled: true
                    Accessible.name: picker.label + " " + modelData
                    onClicked: picker.selected(modelData)

                    background: Rectangle {
                        radius: 8
                        color: Theme.surfaceContainer
                        border.width: swatch.selected || swatch.visualFocus ? 2 : 1
                        border.color: swatch.selected || swatch.visualFocus ? Theme.primary : Theme.outlineVariant

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: swatch.hovered ? 3 : 4
                            radius: 4
                            color: swatch.modelData
                        }
                    }
                }
            }
        }
    }
}
