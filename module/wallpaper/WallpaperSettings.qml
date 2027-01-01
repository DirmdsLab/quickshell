pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "../../core"
import "../../ui"
import "../desktopwidgets" as DesktopWidgetsModule

ColumnLayout {
    id: root

    required property var catalogEntries
    required property bool loadingCatalog
    required property WallpaperController controller
    required property Item popupViewport
    required property string outputName
    property bool globalWidgetExpanded: false
    property bool specificAudioExpanded: false
    readonly property var globalClock: Preferences.sharedDesktopClock
    readonly property var globalClockLayout: globalClock.layouts?.[outputName] || {}
    readonly property int globalClockInset: {
        const style = globalClock.style
        const size = style === "compact" ? 42 : style === "iphone" ? 54 : 64
        return Math.round(Math.round(size * Math.max(0.5, Math.min(2, globalClockLayout.scale ?? 1))) / 8)
    }
    readonly property var clockAnimations: [
        { label: "None", value: "none" }, { label: "Fade", value: "fade" },
        { label: "Slide", value: "slide" }, { label: "Zoom", value: "zoom" }
    ]
    readonly property var clockDirections: [
        { label: "Left", value: "left" }, { label: "Right", value: "right" },
        { label: "Top", value: "top" }, { label: "Bottom", value: "bottom" }
    ]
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
        && Preferences.clockWallpaperKey === controller.activePath && !controller.busy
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

    // Keep all wallpaper lists compact, using the same ComboBox model and
    // existing image thumbnail source. Only the popup viewport is limited.
    component WallpaperChoiceBox: ChoiceBox {
        id: picker

        property bool thumbnails: false
        readonly property int rowHeight: 44

        textRole: "name"
        valueRole: "path"

        delegate: ItemDelegate {
            id: option
            required property int index
            required property var modelData
            width: picker.popup.availableWidth
            height: picker.rowHeight
            padding: 4
            leftPadding: 8
            rightPadding: 10
            text: modelData.name
            highlighted: picker.highlightedIndex === index

            contentItem: RowLayout {
                spacing: 8
                Image {
                    Layout.preferredWidth: 64
                    Layout.preferredHeight: 36
                    visible: picker.thumbnails && !!option.modelData.path
                    source: visible ? root.pngUrl(option.modelData.path) : ""
                    sourceSize.width: 112
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
                Text {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: option.text
                    color: option.highlighted ? Theme.primaryContainerText : Theme.surfaceText
                    font.pixelSize: 13
                    elide: Text.ElideMiddle
                }
            }
        }

        popup: Popup {
            id: choicesPopup
            parent: picker
            width: picker.width
            height: Math.max(1, Math.min(Math.min(picker.count, 5) * picker.rowHeight
                + topPadding + bottomPadding, root.popupViewport.height))
            padding: 1
            margins: 0

            // The Hyprland layer accepts input only inside the wallpaper panel.
            // Keep the entire dropdown inside its visible scrolling viewport.
            onAboutToShow: {
                const top = picker.mapToItem(root.popupViewport, 0, 0).y
                const below = top + picker.height
                const above = top - height
                const lastTop = Math.max(0, root.popupViewport.height - height)
                const position = below >= 0 && below <= lastTop ? below
                    : above >= 0 && above <= lastTop ? above
                    : Math.max(0, Math.min(lastTop, below))
                y = position - top
            }
            onOpened: {
                if (picker.currentIndex >= 0)
                    choicesList.positionViewAtIndex(picker.currentIndex, ListView.Contain)
            }

            background: Rectangle {
                radius: 8
                color: Theme.surfaceContainer
                border.color: Theme.outlineVariant
            }

            contentItem: ListView {
                id: choicesList
                clip: true
                spacing: 0
                model: choicesPopup.visible ? picker.delegateModel : null
                currentIndex: picker.highlightedIndex
                implicitHeight: contentHeight
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            }
        }

        onVisibleChanged: if (!visible) popup?.close()
    }

    function setGlobalClockLayout(changes) {
        if (!outputName)
            return
        const layout = Object.assign({}, globalClockLayout, changes)
        Preferences.updateSharedDesktopClock({
            layouts: Object.assign({}, globalClock.layouts, { [outputName]: layout })
        })
    }

    function resetGlobalClockLayout() {
        if (!outputName)
            return
        const layouts = Object.assign({}, globalClock.layouts)
        delete layouts[outputName]
        Preferences.updateSharedDesktopClock({ layouts: layouts })
    }

    component ClockChoice: ActionButton {
        leftPadding: 9
        rightPadding: 9
    }

    component ClockNumber: SpinBox {
        id: numberControl

        implicitWidth: 120
        implicitHeight: 36
        editable: true
        hoverEnabled: true
        font.pixelSize: 13
        leftPadding: 30
        rightPadding: 30
        topPadding: 2
        bottomPadding: 2
        opacity: enabled ? 1 : 0.55

        background: Rectangle {
            radius: 12
            color: Theme.surfaceHigh
            border.width: 1
            border.color: numberControl.activeFocus ? Theme.primary : Theme.outlineVariant
        }

        contentItem: TextInput {
            text: numberControl.displayText
            font: numberControl.font
            color: Theme.surfaceText
            selectionColor: Theme.primaryContainer
            selectedTextColor: Theme.primaryContainerText
            horizontalAlignment: TextInput.AlignHCenter
            verticalAlignment: TextInput.AlignVCenter
            readOnly: !numberControl.editable
            validator: numberControl.validator
            inputMethodHints: numberControl.inputMethodHints
            selectByMouse: numberControl.editable
            clip: true
        }

        down.indicator: Rectangle {
            x: numberControl.mirrored ? numberControl.width - width - 3 : 3
            y: 3
            implicitWidth: 26
            implicitHeight: 30
            width: implicitWidth
            height: Math.max(0, numberControl.height - 6)
            radius: 9
            color: numberControl.down.pressed ? Theme.primaryContainer
                : numberControl.down.hovered ? Theme.surfaceHighest : "transparent"

            Text {
                anchors.centerIn: parent
                text: "\u2212"
                font.pixelSize: 18
                color: numberControl.down.pressed ? Theme.primaryContainerText : Theme.surfaceText
                opacity: numberControl.value > Math.min(numberControl.from, numberControl.to) ? 1 : 0.35
            }
        }

        up.indicator: Rectangle {
            x: numberControl.mirrored ? 3 : numberControl.width - width - 3
            y: 3
            implicitWidth: 26
            implicitHeight: 30
            width: implicitWidth
            height: Math.max(0, numberControl.height - 6)
            radius: 9
            color: numberControl.up.pressed ? Theme.primaryContainer
                : numberControl.up.hovered ? Theme.surfaceHighest : "transparent"

            Text {
                anchors.centerIn: parent
                text: "+"
                font.pixelSize: 18
                color: numberControl.up.pressed ? Theme.primaryContainerText : Theme.surfaceText
                opacity: numberControl.value < Math.max(numberControl.from, numberControl.to) ? 1 : 0.35
            }
        }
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
        label: "Global widget settings"
        detail: "Clock, date, extra text and audio bars. Configure shared defaults and workspace visibility."

        ActionButton {
            text: root.globalWidgetExpanded ? "Collapse" : "Configure"
            selected: root.globalWidgetExpanded
            onClicked: root.globalWidgetExpanded = !root.globalWidgetExpanded
        }
    }

    Rectangle {
        Layout.fillWidth: true
        visible: root.globalWidgetExpanded
        implicitHeight: globalWidgetSettings.implicitHeight + 12
        radius: 16
        color: Theme.surfaceLow

        ColumnLayout {
            id: globalWidgetSettings
            anchors.fill: parent
            anchors.margins: 6
            spacing: 0

            SettingRow {
                Layout.fillWidth: true
                label: "Global clock"
                detail: "Used by wallpapers with Widgets per wallpaper turned off. Enabled wallpaper profiles keep their own widget settings."

                Switch {
                    Accessible.name: "Global clock visibility"
                    checked: Preferences.sharedDesktopWidgetsVisible
                    palette.highlight: Theme.primary
                    onToggled: Preferences.apply("sharedDesktopWidgetsVisible", checked)
                }
            }

            SettingRow {
                Layout.fillWidth: true
                label: "Show clock when"
                detail: "Applies to all wallpapers. Always keeps the clock on the desktop layer, behind apps. Special workspaces still hide the clock."

                Repeater {
                    model: Preferences.desktopClockVisibilityModes
                    delegate: ClockChoice {
                        required property var modelData
                        text: modelData.label
                        selected: Preferences.desktopClockVisibilityMode === modelData.value
                        onClicked: Preferences.apply("desktopClockVisibilityMode", modelData.value)
                    }
                }
            }

            SettingRow {
                Layout.fillWidth: true
                label: "Appearance animation"

                Repeater {
                    model: root.clockAnimations
                    delegate: ClockChoice {
                        required property var modelData
                        text: modelData.label
                        selected: root.globalClock.enterAnimation === modelData.value
                        onClicked: Preferences.updateSharedDesktopClock({ enterAnimation: modelData.value })
                    }
                }
            }

            SettingRow {
                Layout.fillWidth: true
                visible: root.globalClock.enterAnimation === "slide"
                label: "Appearance direction"

                Repeater {
                    model: root.clockDirections
                    delegate: ClockChoice {
                        required property var modelData
                        text: modelData.label
                        selected: root.globalClock.enterDirection === modelData.value
                        onClicked: Preferences.updateSharedDesktopClock({ enterDirection: modelData.value })
                    }
                }
            }

            SettingRow {
                Layout.fillWidth: true
                label: "Disappearance animation"

                Repeater {
                    model: root.clockAnimations
                    delegate: ClockChoice {
                        required property var modelData
                        text: modelData.label
                        selected: root.globalClock.exitAnimation === modelData.value
                        onClicked: Preferences.updateSharedDesktopClock({ exitAnimation: modelData.value })
                    }
                }
            }

            SettingRow {
                Layout.fillWidth: true
                visible: root.globalClock.exitAnimation === "slide"
                label: "Disappearance direction"

                Repeater {
                    model: root.clockDirections
                    delegate: ClockChoice {
                        required property var modelData
                        text: modelData.label
                        selected: root.globalClock.exitDirection === modelData.value
                        onClicked: Preferences.updateSharedDesktopClock({ exitDirection: modelData.value })
                    }
                }
            }

            SettingRow {
                Layout.fillWidth: true
                label: "Global clock position"
                detail: "Top and right offsets in pixels on " + (root.outputName || "the current monitor") + "."

                Text { text: "Top"; color: Theme.surfaceText }
                ClockNumber {
                    Accessible.name: "Global clock top offset"
                    enabled: !!root.outputName
                    from: 0
                    to: 8192
                    value: root.globalClockLayout.top ?? (root.globalClock.background ? 24 : root.globalClockInset)
                    onValueModified: root.setGlobalClockLayout({ top: value })
                }

                Text { text: "Right"; color: Theme.surfaceText }
                ClockNumber {
                    Accessible.name: "Global clock right offset"
                    enabled: !!root.outputName
                    from: 0
                    to: 8192
                    value: root.globalClockLayout.right ?? (root.globalClock.background ? 32 : root.globalClockInset)
                    onValueModified: root.setGlobalClockLayout({ right: value })
                }
            }

            SettingRow {
                Layout.fillWidth: true
                label: "Global clock size (%)"
                detail: "Reset restores the default top-right layout and size on this monitor."

                ClockNumber {
                    Accessible.name: "Global clock size"
                    enabled: !!root.outputName
                    from: 50
                    to: 200
                    stepSize: 5
                    value: Math.round(Math.max(0.5, Math.min(2, root.globalClockLayout.scale ?? 1)) * 100)
                    onValueModified: root.setGlobalClockLayout({ scale: value / 100 })
                }

                ActionButton {
                    text: "Reset layout"
                    enabled: !!root.outputName && Object.keys(root.globalClockLayout).length > 0
                    onClicked: root.resetGlobalClockLayout()
                }
            }

            DesktopWidgetsModule.DesktopAudioSettings {
                Layout.fillWidth: true
                shared: true
            }
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Startup wallpaper"
        detail: "Play a live wallpaper when Hyprland starts."

        WallpaperChoiceBox {
            Accessible.name: "Startup wallpaper"
            implicitWidth: Math.min(270, Math.max(130, root.width * 0.43))
            model: root.startupChoices
            currentIndex: Math.max(0, root.startupChoices.findIndex(entry => entry.path === Preferences.wallpaperStartupPath))
            onActivated: index => Preferences.apply("wallpaperStartupPath", root.startupChoices[index].path)
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Default wallpaper"
        detail: "Use this image if mpvpaper stops."

        Image {
            Layout.preferredWidth: 64
            Layout.preferredHeight: 36
            visible: !!fallbackPicker.currentValue
            source: root.pngUrl(fallbackPicker.currentValue)
            sourceSize.width: 112
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }

        WallpaperChoiceBox {
            id: fallbackPicker
            thumbnails: true
            Accessible.name: "Default wallpaper"
            implicitWidth: Math.min(270, Math.max(130, root.width * 0.43))
            model: root.fallbackChoices
            currentIndex: Math.max(0, root.fallbackChoices.findIndex(entry => entry.path === Preferences.wallpaperFallbackPath))
            onActivated: index => Preferences.apply("wallpaperFallbackPath", root.fallbackChoices[index].path)
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Focus wallpaper overlay"
        detail: "Show a PNG after the focus delay. Pause live wallpaper only when the PNG is ready."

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
        label: "Focus overlay delay"
        detail: "Seconds with a tiled window before showing the overlay. 0 = instant."

        ClockNumber {
            Accessible.name: "Focus overlay delay in seconds"
            enabled: Preferences.wallpaperFocusOverlayEnabled
            from: 0
            to: 60
            stepSize: 1
            value: Preferences.wallpaperFocusOverlayDelaySeconds
            onValueModified: Preferences.apply("wallpaperFocusOverlayDelaySeconds", value)
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Random overlay PNG"
        detail: "Pick a PNG at random when the focus wallpaper overlay activates."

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

        WallpaperChoiceBox {
            id: overlayPicker
            thumbnails: true
            Accessible.name: "Overlay PNG"
            implicitWidth: Math.min(230, Math.max(130, root.width * 0.38))
            enabled: root.pngChoices.length > 0
            model: root.overlayChoices
            currentIndex: Math.max(0, root.overlayChoices.findIndex(entry => entry.path === Preferences.wallpaperFocusOverlayPath))
            onActivated: index => Preferences.apply("wallpaperFocusOverlayPath", root.overlayChoices[index].path)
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

        WallpaperChoiceBox {
            id: transitionImagePicker
            Accessible.name: "Transition image"
            implicitWidth: Math.min(230, Math.max(130, root.width * 0.38))
            model: root.transitionImages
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

        ClockNumber {
            Accessible.name: "Global wallpaper saturation"
            implicitWidth: 130
            editable: true
            from: -100
            to: 100
            value: Preferences.wallpaperGlobalSaturation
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

        ClockNumber {
            Accessible.name: "Wallpaper saturation"
            implicitWidth: 104
            visible: root.saturationOverride
            enabled: !root.controller.busy
            editable: true
            from: -100
            to: 100
            value: Preferences.saturationForWallpaper(root.controller.activePath)
            onValueModified: Preferences.setWallpaperSaturation(root.controller.activePath, value)
        }
    }

    SettingRow {
        Layout.fillWidth: true
        label: "Widgets per wallpaper"
        detail: root.activeName
            ? root.activeName + " — Save independent clock and audio bar settings for this wallpaper only. Off uses global settings."
            : "Select a wallpaper to customize its widgets."

        Switch {
            Accessible.name: "Widgets per wallpaper"
            enabled: !!root.controller.activePath && !root.controller.busy
                && root.controller.activePath === Preferences.wallpaperActivePath
            checked: Preferences.wallpaperClockSpecific
            palette.highlight: Theme.primary
            onToggled: {
                if (root.controller.activePath === Preferences.wallpaperActivePath && !root.controller.busy)
                    Preferences.apply("wallpaperClockSpecific", checked)
            }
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

        ClockNumber {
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

        ClockNumber {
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
        visible: Preferences.wallpaperClockSpecific
        label: "Audio bars for this wallpaper"
        detail: root.activeName

        ActionButton {
            text: root.specificAudioExpanded ? "Collapse" : "Configure"
            selected: root.specificAudioExpanded
            enabled: root.clockProfileAvailable
            onClicked: root.specificAudioExpanded = !root.specificAudioExpanded
        }
    }

    DesktopWidgetsModule.DesktopAudioSettings {
        Layout.fillWidth: true
        visible: Preferences.wallpaperClockSpecific && root.specificAudioExpanded
        enabled: root.clockProfileAvailable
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
