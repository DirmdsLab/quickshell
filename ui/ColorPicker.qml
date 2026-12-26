pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "../core"

ColumnLayout {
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
