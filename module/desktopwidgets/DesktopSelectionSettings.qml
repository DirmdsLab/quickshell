pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../ui"

ColumnLayout {
    spacing: 4

    SettingRow {
        Layout.fillWidth: true
        label: "Desktop selection"

        ActionButton {
            text: Preferences.desktopSelectionEnabled ? "On" : "Off"
            selected: Preferences.desktopSelectionEnabled
            onClicked: Preferences.apply("desktopSelectionEnabled", !Preferences.desktopSelectionEnabled)
        }
    }

    ColorPicker {
        Layout.fillWidth: true
        label: "Selection color"
        value: Preferences.desktopSelectionColor
        onSelected: color => Preferences.apply("desktopSelectionColor", color)
    }
}
