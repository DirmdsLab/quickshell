pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "../../core"
import "../../ui"

ColumnLayout {
    id: root

    required property var catalogEntries
    required property bool loadingCatalog
    required property WallpaperController controller
    signal resetRequested()
    readonly property var startupChoices: [{ name: "First available local video", path: "" }].concat(
        catalogEntries.filter(entry => entry.kind === "video" && entry.regular))
    readonly property var fallbackChoices: [{ name: "No default image", path: "" }].concat(
        catalogEntries.filter(entry => entry.kind === "image" && entry.regular))
    readonly property var pngChoices: catalogEntries.filter(entry =>
        entry.kind === "image" && entry.regular && entry.path.toLowerCase().endsWith(".png"))
    readonly property var overlayChoices: [{ name: "Choose a PNG", path: "" }].concat(pngChoices)
    readonly property var transitionChoices: [
        { label: "Wallpaper overlay", value: "overlay" },
        { label: "Custom image", value: "custom" },
        { label: "Solid color", value: "solid" },
        { label: "Off", value: "off" }
    ]
    readonly property var transitionImages: [{ name: "Choose an image", path: "" }].concat(
        catalogEntries.filter(entry => entry.kind === "image"))
    readonly property string activeName: controller.activePath.split("/").pop() || ""
    readonly property bool clockProfileAvailable: !!Preferences.clockWallpaperKey && !!controller.output
    readonly property var clockLayout: Preferences.desktopClock.layouts?.[controller.output] || {}
    readonly property int clockInset: {
        const style = Preferences.desktopClock.style
        const size = style === "compact" ? 42 : style === "iphone" ? 54 : 64
        return Math.round(Math.round(size * Math.max(0.5, Math.min(2, clockLayout.scale ?? 1))) / 8)
    }
    readonly property bool saturationOverride: controller.liveWallpaperActive
        && Number.isFinite(Preferences.wallpaperSaturation[controller.activePath])

    spacing: 0

    function pngUrl(path) {
        return path ? "file://" + path.split("/").map(encodeURIComponent).join("/") : ""
    }

    function setClockOffset(edge, value) {
        const outputName = controller.output
        if (!clockProfileAvailable)
            return
        const layout = Object.assign({}, clockLayout, { [edge]: value })
        Preferences.updateDesktopClock({ layouts: Object.assign({}, Preferences.desktopClock.layouts, { [outputName]: layout }) })
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Startup wallpaper"
        detail: "Play a live wallpaper when Hyprland starts."

        ChoiceBox {
            Accessible.name: "Startup wallpaper"
            implicitWidth: Math.min(270, Math.max(130, root.width * 0.43))
            model: root.startupChoices
            textRole: "name"
            currentIndex: Math.max(0, root.startupChoices.findIndex(entry => entry.path === Preferences.wallpaperStartupPath))
            onActivated: index => Preferences.apply("wallpaperStartupPath", root.startupChoices[index].path)
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Default wallpaper"
        detail: "Use this image if mpvpaper stops."

        ChoiceBox {
            Accessible.name: "Default wallpaper"
            implicitWidth: Math.min(270, Math.max(130, root.width * 0.43))
            model: root.fallbackChoices
            textRole: "name"
            currentIndex: Math.max(0, root.fallbackChoices.findIndex(entry => entry.path === Preferences.wallpaperFallbackPath))
            onActivated: index => Preferences.apply("wallpaperFallbackPath", root.fallbackChoices[index].path)
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Focus wallpaper overlay"
        detail: "Show the selected PNG and pause video while a window has focus."

        Switch {
            Accessible.name: "Focus wallpaper overlay"
            enabled: root.pngChoices.length > 0 || Preferences.wallpaperFocusOverlayEnabled
            checked: Preferences.wallpaperFocusOverlayEnabled
            palette.highlight: Theme.primary
            onToggled: {
                if (checked && !Preferences.wallpaperFocusOverlayRandom && root.pngChoices.length
                    && !root.pngChoices.some(entry => entry.path === Preferences.wallpaperFocusOverlayPath))
                    Preferences.apply("wallpaperFocusOverlayPath", root.pngChoices[0].path)
                Preferences.apply("wallpaperFocusOverlayEnabled", checked)
            }
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Random overlay PNG"
        detail: "Pick a PNG at random when an application gains focus."

        Switch {
            Accessible.name: "Random overlay PNG"
            checked: Preferences.wallpaperFocusOverlayRandom
            palette.highlight: Theme.primary
            onToggled: Preferences.apply("wallpaperFocusOverlayRandom", checked)
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Manual overlay PNG"
        detail: root.pngChoices.length ? "" : root.loadingCatalog ? "Loading PNG wallpapers…" : "No PNG wallpapers found."

        Image {
            Layout.preferredWidth: 64
            Layout.preferredHeight: 36
            visible: !!overlayPicker.currentValue
            source: root.pngUrl(overlayPicker.currentValue)
            sourceSize.width: 112
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }

        ChoiceBox {
            id: overlayPicker
            Accessible.name: "Overlay PNG"
            implicitWidth: Math.min(230, Math.max(130, root.width * 0.38))
            enabled: root.pngChoices.length > 0
            model: root.overlayChoices
            textRole: "name"
            valueRole: "path"
            currentIndex: Math.max(0, root.overlayChoices.findIndex(entry => entry.path === Preferences.wallpaperFocusOverlayPath))
            onActivated: index => Preferences.apply("wallpaperFocusOverlayPath", root.overlayChoices[index].path)

            delegate: ItemDelegate {
                id: option
                required property int index
                required property var modelData
                width: overlayPicker.width
                text: modelData.name
                highlighted: overlayPicker.highlightedIndex === index

                contentItem: RowLayout {
                    spacing: 8
                    Image {
                        Layout.preferredWidth: 64
                        Layout.preferredHeight: 36
                        visible: !!option.modelData.path
                        source: root.pngUrl(option.modelData.path)
                        sourceSize.width: 112
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }
                    Text {
                        Layout.fillWidth: true
                        text: option.text
                        color: option.highlighted ? Theme.primaryContainerText : Theme.surfaceText
                        font.pixelSize: 13
                        elide: Text.ElideMiddle
                    }
                }
            }
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Iris transition"
        detail: "Choose what covers the desktop while the wallpaper changes."

        ChoiceBox {
            Accessible.name: "Iris transition"
            implicitWidth: 172
            model: root.transitionChoices
            textRole: "label"
            valueRole: "value"
            currentIndex: Math.max(0, root.transitionChoices.findIndex(entry => entry.value === Preferences.wallpaperTransitionMode))
            onActivated: Preferences.apply("wallpaperTransitionMode", currentValue)
        }
    }

    SettingRow {
        Layout.fillWidth: true
        visible: Preferences.wallpaperTransitionMode === "custom"
        label: "Transition image"

        Image {
            Layout.preferredWidth: 64
            Layout.preferredHeight: 36
            visible: !!transitionImagePicker.currentValue
            source: root.pngUrl(transitionImagePicker.currentValue)
            sourceSize.width: 112
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }

        ChoiceBox {
            id: transitionImagePicker
            Accessible.name: "Transition image"
            implicitWidth: Math.min(230, Math.max(130, root.width * 0.38))
            model: root.transitionImages
            textRole: "name"
            valueRole: "path"
            currentIndex: Math.max(0, root.transitionImages.findIndex(entry => entry.path === Preferences.wallpaperTransitionImage))
            onActivated: Preferences.apply("wallpaperTransitionImage", currentValue)
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Color"
        detail: "Adjust saturation on live wallpapers."

        Switch {
            Accessible.name: "Wallpaper color adjustment"
            checked: Preferences.wallpaperColorEnabled
            palette.highlight: Theme.primary
            onToggled: Preferences.apply("wallpaperColorEnabled", checked)
        }
    }

    SettingRow {
        Layout.fillWidth: true
        visible: Preferences.wallpaperColorEnabled
        label: "Global saturation"
        detail: "Used by all live wallpapers without a specific value."

        SpinBox {
            Accessible.name: "Global wallpaper saturation"
            implicitWidth: 130
            editable: true
            from: -100
            to: 100
            value: Preferences.wallpaperGlobalSaturation
            palette.base: Theme.surfaceHigh
            palette.text: Theme.surfaceText
            palette.button: Theme.surfaceHigh
            palette.buttonText: Theme.surfaceText
            onValueModified: Preferences.apply("wallpaperGlobalSaturation", value)
        }
    }

    SettingRow {
        Layout.fillWidth: true
        visible: Preferences.wallpaperColorEnabled
        label: "Specific saturation"
        detail: root.controller.liveWallpaperActive ? root.activeName : "Switch to a live wallpaper to customize it."

        Switch {
            Accessible.name: "Specific wallpaper saturation"
            enabled: root.controller.liveWallpaperActive && !root.controller.busy
            checked: root.saturationOverride
            palette.highlight: Theme.primary
            onToggled: Preferences.setWallpaperSaturationOverride(root.controller.activePath, checked)
        }

        SpinBox {
            Accessible.name: "Wallpaper saturation"
            implicitWidth: 104
            visible: root.saturationOverride
            enabled: !root.controller.busy
            editable: true
            from: -100
            to: 100
            value: Preferences.saturationForWallpaper(root.controller.activePath)
            palette.base: Theme.surfaceHigh
            palette.text: Theme.surfaceText
            palette.button: Theme.surfaceHigh
            palette.buttonText: Theme.surfaceText
            onValueModified: Preferences.setWallpaperSaturation(root.controller.activePath, value)
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Clock per wallpaper"
        detail: "Save clock position, appearance, and visibility for each wallpaper."

        Switch {
            Accessible.name: "Clock per wallpaper"
            checked: Preferences.wallpaperClockSpecific
            palette.highlight: Theme.primary
            onToggled: Preferences.apply("wallpaperClockSpecific", checked)
        }
    }

    SettingRow {
        Layout.fillWidth: true
        visible: Preferences.wallpaperClockSpecific
        label: "Show clock on this wallpaper"
        detail: root.activeName

        Switch {
            Accessible.name: "Show clock on this wallpaper"
            enabled: root.clockProfileAvailable
            checked: Preferences.desktopWidgetsVisible
            palette.highlight: Theme.primary
            onToggled: Preferences.setDesktopWidgetsVisible(checked)
        }
    }

    SettingRow {
        Layout.fillWidth: true
        visible: Preferences.wallpaperClockSpecific
        label: "Clock position"
        detail: "Offsets from the top and right edges in pixels."

        Text { text: "Top"; color: Theme.surfaceText }

        SpinBox {
            Accessible.name: "Clock top offset"
            implicitWidth: 98
            enabled: root.clockProfileAvailable
            editable: true
            from: 0
            to: 8192
            value: root.clockLayout.top ?? (Preferences.desktopClock.background ? 24 : root.clockInset)
            onValueModified: root.setClockOffset("top", value)
        }

        Text { text: "Right"; color: Theme.surfaceText }

        SpinBox {
            Accessible.name: "Clock right offset"
            implicitWidth: 98
            enabled: root.clockProfileAvailable
            editable: true
            from: 0
            to: 8192
            value: root.clockLayout.right ?? (Preferences.desktopClock.background ? 32 : root.clockInset)
            onValueModified: root.setClockOffset("right", value)
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Theme follows wallpaper"
        detail: "Use colors from the current wallpaper in Quickshell."

        Switch {
            Accessible.name: "Theme follows wallpaper"
            checked: Preferences.wallpaperThemeEnabled
            palette.highlight: Theme.primary
            onToggled: Preferences.apply("wallpaperThemeEnabled", checked)
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Recently modified first"
        detail: "Sort by the file modification time on disk."

        Switch {
            Accessible.name: "Recently modified first"
            checked: Preferences.wallpaperModifiedFirst
            palette.highlight: Theme.primary
            onToggled: Preferences.apply("wallpaperModifiedFirst", checked)
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Reset selection position"
        detail: "Go back to the first wallpaper in the current list."

        Button {
            text: "Reset"
            palette.button: Theme.surfaceHigh
            palette.buttonText: Theme.surfaceText
            onClicked: root.resetRequested()
        }
    }
}
