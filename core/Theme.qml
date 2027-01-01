pragma Singleton

import QtQuick

QtObject {
    id: root
    readonly property string mode: Preferences.mode
    readonly property bool glass: mode === "glass"
    // Glass uses the high-contrast dark foreground palette.
    readonly property bool dark: mode !== "light"
    readonly property string nextMode: cycleMode(mode)

    function cycleMode(current) {
        return current === "dark" ? "light" : current === "light" ? "glass" : "dark"
    }

    function modeLabel(value) {
        return value === "glass" ? "Glass" : value === "light" ? "Light" : "Dark"
    }
    // Panel reveals need the new palette immediately behind the aperture.
    // IPC / configuration changes still use the original color interpolation.
    property bool revealActive: false
    property real darkProgress: dark ? 1 : 0
    Behavior on darkProgress {
        enabled: !root.revealActive
        NumberAnimation { duration: 280; easing.type: Easing.InOutCubic }
    }

    property real glassProgress: glass ? 1 : 0
    Behavior on glassProgress {
        enabled: !root.revealActive
        NumberAnimation { duration: 280; easing.type: Easing.InOutCubic }
    }

    function mixColor(first, second, amount) {
        const t = Math.max(0, Math.min(1, amount))
        const a = typeof first === "string" ? Qt.color(first) : first
        const b = typeof second === "string" ? Qt.color(second) : second
        return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t,
            a.b + (b.b - a.b) * t, a.a + (b.a - a.a) * t)
    }

    function modeColor(lightColor, darkColor) {
        const t = Math.max(0, Math.min(1, darkProgress))
        const light = typeof lightColor === "string" ? Qt.color(lightColor) : lightColor
        const shade = typeof darkColor === "string" ? Qt.color(darkColor) : darkColor
        if (t <= 0) return light
        if (t >= 1) return shade
        return Qt.rgba(light.r + (shade.r - light.r) * t,
            light.g + (shade.g - light.g) * t,
            light.b + (shade.b - light.b) * t,
            light.a + (shade.a - light.a) * t)
    }
    property string wallpaperAccent: ""
    // A single animated accent drives every existing palette binding. Start it
    // when the wallpaper iris opens; do not run a second panel reveal/capture.
    readonly property int wallpaperAccentAnimationMs: 500
    property color accent: wallpaperAccent || "#6389c5"
    readonly property bool wallpaperColors: Preferences.wallpaperThemeEnabled && wallpaperAccent !== ""
    Behavior on accent {
        enabled: root.wallpaperColors && !root.revealActive
        ColorAnimation { duration: root.wallpaperAccentAnimationMs; easing.type: Easing.InOutCubic }
    }

    function tone(sample, saturation, lightness) {
        return Qt.hsla(Math.max(0, sample.hslHue), Math.min(saturation, sample.hslSaturation * 1.25), lightness, 1)
    }

    // Only shell surfaces become translucent. Keep text, selections and
    // wallpaper/lockscreen curtains independent of the surface alpha.
    function glassColor(base, lightness, alpha) {
        if (glassProgress <= 0)
            return base
        const sample = wallpaperColors ? accent : Qt.color("#6389c5")
        const tint = tone(sample, 0.48, lightness)
        return mixColor(base, Qt.rgba(tint.r, tint.g, tint.b, alpha), glassProgress)
    }

    function panelPaint(context, height) {
        if (glassProgress <= 0 || height <= 0)
            return surfaceContainer
        const base = surfaceContainer
        const shine = mixColor(base, Qt.rgba(1, 1, 1, base.a), 0.12 * glassProgress)
        const shade = mixColor(base, Qt.rgba(0, 0, 0, base.a), 0.13 * glassProgress)
        const gradient = context.createLinearGradient(0, 0, 0, height)
        gradient.addColorStop(0, shine)
        gradient.addColorStop(0.32, base)
        gradient.addColorStop(1, shade)
        return gradient
    }

    function irisColor(sample) {
        return sample ? tone(Qt.color(sample), 0.68, dark ? 0.29 : 0.63) : opaqueSurface
    }

    readonly property color surface: glassColor(wallpaperColors ? modeColor(tone(accent, 0.22, 0.98), tone(accent, 0.22, 0.09)) : modeColor("#F8F9FF", "#101418"), 0.15, 0.76)
    readonly property color opaqueSurface: Qt.rgba(surface.r, surface.g, surface.b, 1)
    readonly property color surfaceLow: glassColor(wallpaperColors ? modeColor(tone(accent, 0.24, 0.95), tone(accent, 0.24, 0.12)) : modeColor("#F0F3FA", "#181C20"), 0.17, 0.69)
    readonly property color surfaceContainer: glassColor(wallpaperColors ? modeColor(tone(accent, 0.24, 0.92), tone(accent, 0.24, 0.15)) : modeColor("#EAEEF6", "#1C2025"), 0.2, 0.72)
    readonly property color surfaceHigh: glassColor(wallpaperColors ? modeColor(tone(accent, 0.22, 0.88), tone(accent, 0.22, 0.20)) : modeColor("#E4E8F0", "#272B30"), 0.27, 0.69)
    readonly property color surfaceHighest: glassColor(wallpaperColors ? modeColor(tone(accent, 0.20, 0.84), tone(accent, 0.20, 0.24)) : modeColor("#DEE3EB", "#32353A"), 0.34, 0.75)
    readonly property color surfaceText: wallpaperColors ? modeColor(tone(accent, 0.24, 0.11), tone(accent, 0.24, 0.93)) : modeColor("#181C20", "#E0E3EB")
    readonly property color surfaceVariantText: wallpaperColors ? modeColor(tone(accent, 0.21, 0.29), tone(accent, 0.21, 0.80)) : modeColor("#414750", "#C1C7D1")
    readonly property color outline: wallpaperColors ? modeColor(tone(accent, 0.20, 0.44), tone(accent, 0.20, 0.61)) : modeColor("#717782", "#8B919B")
    readonly property color outlineVariant: glassColor(wallpaperColors ? modeColor(tone(accent, 0.24, 0.79), tone(accent, 0.24, 0.29)) : modeColor("#C1C7D1", "#414750"), 0.52, 0.55)
    readonly property color primary: wallpaperColors ? modeColor(tone(accent, 0.72, 0.37), tone(accent, 0.72, 0.78)) : modeColor("#365E9D", "#ADC8FF")
    readonly property color primaryText: wallpaperColors ? modeColor(tone(accent, 0.48, 1), tone(accent, 0.48, 0.15)) : modeColor("#FFFFFF", "#092F64")
    readonly property color primaryContainer: wallpaperColors ? modeColor(tone(accent, 0.47, 0.88), tone(accent, 0.47, 0.29)) : modeColor("#D8E3FF", "#244579")
    readonly property color primaryContainerText: wallpaperColors ? modeColor(tone(accent, 0.52, 0.14), tone(accent, 0.52, 0.91)) : modeColor("#102F60", "#D8E3FF")
    readonly property color secondaryContainer: wallpaperColors ? modeColor(tone(accent, 0.25, 0.87), tone(accent, 0.25, 0.30)) : modeColor("#DAE3F8", "#3C475C")
    readonly property color secondaryContainerText: wallpaperColors ? modeColor(tone(accent, 0.26, 0.15), tone(accent, 0.26, 0.91)) : modeColor("#151F32", "#DAE3F8")
    readonly property color error: modeColor("#BA1A1A", "#FFB4AB")
    readonly property color errorContainer: modeColor("#FFDAD6", "#93000A")
    readonly property color errorContainerText: modeColor("#410002", "#FFDAD6")
    readonly property color scrim: "#99000000"
}
