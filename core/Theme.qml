pragma Singleton

import QtQuick

QtObject {
    readonly property bool dark: Preferences.mode === "dark"
    property string wallpaperAccent: ""
    readonly property color accent: wallpaperAccent || "#6389c5"
    readonly property bool wallpaperColors: Preferences.wallpaperThemeEnabled && wallpaperAccent !== ""

    function tone(sample, saturation, lightness) {
        return Qt.hsla(Math.max(0, sample.hslHue), Math.min(saturation, sample.hslSaturation * 1.25), lightness, 1)
    }

    function irisColor(sample) {
        return sample ? tone(Qt.color(sample), 0.68, dark ? 0.29 : 0.63) : surface
    }

    readonly property color surface: wallpaperColors ? tone(accent, 0.22, dark ? 0.09 : 0.98) : dark ? "#101418" : "#F8F9FF"
    readonly property color surfaceLow: wallpaperColors ? tone(accent, 0.24, dark ? 0.12 : 0.95) : dark ? "#181C20" : "#F0F3FA"
    readonly property color surfaceContainer: wallpaperColors ? tone(accent, 0.24, dark ? 0.15 : 0.92) : dark ? "#1C2025" : "#EAEEF6"
    readonly property color surfaceHigh: wallpaperColors ? tone(accent, 0.22, dark ? 0.20 : 0.88) : dark ? "#272B30" : "#E4E8F0"
    readonly property color surfaceHighest: wallpaperColors ? tone(accent, 0.20, dark ? 0.24 : 0.84) : dark ? "#32353A" : "#DEE3EB"
    readonly property color surfaceText: wallpaperColors ? tone(accent, 0.24, dark ? 0.93 : 0.11) : dark ? "#E0E3EB" : "#181C20"
    readonly property color surfaceVariantText: wallpaperColors ? tone(accent, 0.21, dark ? 0.80 : 0.29) : dark ? "#C1C7D1" : "#414750"
    readonly property color outline: wallpaperColors ? tone(accent, 0.20, dark ? 0.61 : 0.44) : dark ? "#8B919B" : "#717782"
    readonly property color outlineVariant: wallpaperColors ? tone(accent, 0.24, dark ? 0.29 : 0.79) : dark ? "#414750" : "#C1C7D1"
    readonly property color primary: wallpaperColors ? tone(accent, 0.72, dark ? 0.78 : 0.37) : dark ? "#ADC8FF" : "#365E9D"
    readonly property color primaryText: wallpaperColors ? tone(accent, 0.48, dark ? 0.15 : 1) : dark ? "#092F64" : "#FFFFFF"
    readonly property color primaryContainer: wallpaperColors ? tone(accent, 0.47, dark ? 0.29 : 0.88) : dark ? "#244579" : "#D8E3FF"
    readonly property color primaryContainerText: wallpaperColors ? tone(accent, 0.52, dark ? 0.91 : 0.14) : dark ? "#D8E3FF" : "#102F60"
    readonly property color secondaryContainer: wallpaperColors ? tone(accent, 0.25, dark ? 0.30 : 0.87) : dark ? "#3C475C" : "#DAE3F8"
    readonly property color secondaryContainerText: wallpaperColors ? tone(accent, 0.26, dark ? 0.91 : 0.15) : dark ? "#DAE3F8" : "#151F32"
    readonly property color error: dark ? "#FFB4AB" : "#BA1A1A"
    readonly property color errorContainer: dark ? "#93000A" : "#FFDAD6"
    readonly property color errorContainerText: dark ? "#FFDAD6" : "#410002"
    readonly property color scrim: "#99000000"
}
