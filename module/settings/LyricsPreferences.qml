pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "../../core"
import "../../ui"

ColumnLayout {
    spacing: 6

    SettingRow {
        Layout.fillWidth: true
        label: "Lyrics overlay"
        detail: "Show the Lyrics button in the Media hover panel."

        Switch {
            Accessible.name: "Lyrics overlay"
            checked: Preferences.lyricsOverlayEnabled
            palette.highlight: Theme.primary
            onToggled: Preferences.apply("lyricsOverlayEnabled", checked)
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Lyrics delay (ms)"
        detail: "Positive shows the line later. Negative shows it earlier."

        SpinBox {
            implicitWidth: 115
            Accessible.name: "Lyrics delay in milliseconds"
            from: -Preferences.lyricsDelayLimitMs
            to: Preferences.lyricsDelayLimitMs
            stepSize: 100
            value: Preferences.lyricsDelayMs
            editable: true
            palette.base: Theme.surfaceHigh
            palette.text: Theme.surfaceText
            palette.button: Theme.surfaceHigh
            palette.buttonText: Theme.surfaceText
            onValueModified: Preferences.apply("lyricsDelayMs", value)
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Lyrics style"
        detail: "Highlight the current line, dim nearby lines, or show uniform text."

        ChoiceBox {
            implicitWidth: 115
            Accessible.name: "Lyrics style"
            model: ["Highlight", "Spotlight", "Plain"]
            currentIndex: Preferences.lyricsStyles.indexOf(Preferences.lyricsStyle)
            onActivated: index => Preferences.apply("lyricsStyle", Preferences.lyricsStyles[index])
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Text size"
        detail: "Lyrics text size in pixels."

        SpinBox {
            implicitWidth: 115
            Accessible.name: "Lyrics text size in pixels"
            from: Preferences.lyricsMinimumTextSize
            to: Preferences.lyricsMaximumTextSize
            value: Preferences.lyricsTextSize
            editable: true
            palette.base: Theme.surfaceHigh
            palette.text: Theme.surfaceText
            palette.button: Theme.surfaceHigh
            palette.buttonText: Theme.surfaceText
            onValueModified: Preferences.apply("lyricsTextSize", value)
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Auto-follow"
        detail: "Scroll to the current line when timestamps are available."

        Switch {
            Accessible.name: "Auto-follow lyrics"
            checked: Preferences.lyricsAutoFollow
            palette.highlight: Theme.primary
            onToggled: Preferences.apply("lyricsAutoFollow", checked)
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Audio visualizer"
        detail: "Show the spectrum along the bottom of the Lyrics window."

        Switch {
            Accessible.name: "Lyrics audio visualizer"
            checked: Preferences.lyricsVisualizer
            palette.highlight: Theme.primary
            onToggled: Preferences.apply("lyricsVisualizer", checked)
        }
    }

    SettingRow {
        Layout.fillWidth: true
        visible: Preferences.lyricsVisualizer
        label: "Visualizer height (px)"
        detail: "Maximum height of the bars along the bottom edge."

        SpinBox {
            implicitWidth: 115
            Accessible.name: "Visualizer height in pixels"
            from: Preferences.lyricsMinimumVisualizerHeight
            to: Preferences.lyricsMaximumVisualizerHeight
            value: Preferences.lyricsVisualizerHeight
            editable: true
            palette.base: Theme.surfaceHigh
            palette.text: Theme.surfaceText
            palette.button: Theme.surfaceHigh
            palette.buttonText: Theme.surfaceText
            onValueModified: Preferences.apply("lyricsVisualizerHeight", value)
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Playback and display defaults"

        ActionButton {
            text: "Reset"
            onClicked: Preferences.resetLyrics()
        }
    }
}
