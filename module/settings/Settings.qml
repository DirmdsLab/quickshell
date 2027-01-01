pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../../core"
import "../../ui"
import "../desktopwidgets" as DesktopWidgetsModule

FloatingWindow {
    id: root

    required property var notificationCenter
    signal launcherRequested()
    signal themeRequested(string mode, point origin)
    readonly property alias themeRevealController: themeReveal
    readonly property bool open: visible
    property string page: "appearance"
    readonly property var pages: [
        { key: "appearance", title: "Appearance", glyph: "palette", tags: "theme wallpaper display brightness hover overlay pause fullscreen sleep workspace transparency tint opacity blue blur animation compiz elasticity magic lamp" },
        { key: "desktopwidgets", title: "Desktop Widgets", glyph: "apps", tags: "clock date widget extra text audio bars cava spectrum selection drag enable disable" },
        { key: "network", title: "Network & internet", glyph: "wifi", tags: "wifi ethernet hotspot vpn airplane navbar speed mbps mb/s upload download" },
        { key: "bluetooth", title: "Bluetooth", glyph: "bluetooth", tags: "connected devices pair scan" },
        { key: "sound", title: "Sound", glyph: "volume", tags: "volume audio mute microphone output speakers media artwork image gif" },
        { key: "lyrics", title: "Lyrics", glyph: "lyrics", tags: "media overlay song timing delay style text size follow spectrum visualizer" },
        { key: "notifications", title: "Notifications", glyph: "bell", tags: "history do not disturb apps alerts" },
        { key: "apps", title: "Apps & permissions", glyph: "apps", tags: "default browser apps flatpak privacy" },
        { key: "system", title: "System", glyph: "system", tags: "profile avatar photo hardware specs cpu gpu ram battery storage lock locale time updates about version" }
    ]
    readonly property var filteredPages: pages.filter(entry => {
        const term = search.text.trim().toLowerCase()
        return !term || (entry.title + " " + entry.tags).toLowerCase().includes(term)
    })

    title: "UwU Settings"
    implicitWidth: 948
    implicitHeight: 650
    minimumSize: Qt.size(670, 425)
    color: Theme.opaqueSurface
    visible: false

    function showSection(section) {
        const wasOpen = visible
        if (section && pages.some(entry => entry.key === section)) {
            page = section
            search.clear()
        } else if (!wasOpen) {
            search.clear()
        }
        visible = true
        if (minimized)
            minimized = false
        if (wasOpen)
            Qt.callLater(root.focusWindow)
        else
            focusSearch()
    }

    function focusWindow() {
        if (!visible)
            return
        if (minimized)
            minimized = false
        // Same compositor activation path as UwU Lyrics, including other workspaces.
        const toplevel = Array.from(ToplevelManager.toplevels.values).find(window => window.title === root.title)
        if (toplevel)
            toplevel.activate()
        else
            contentItem.Window.window?.requestActivate()
    }

    function chooseWallpaper() { wallpaperDialog.open() }

    function chooseProfilePhoto() {
        Qt.callLater(() => {
            if (page === "system" && pageLoader.item)
                pageLoader.item.choosePhoto()
        })
    }

    function show() { showSection("") }
    function hide() { themeReveal?.cancel(); visible = false }
    function toggle() { show() }
    function focusSearch() {
        if (visible) {
            Qt.callLater(root.focusWindow)
            Qt.callLater(search.forceActiveFocus)
        }
    }

    onVisibleChanged: if (!visible) themeReveal?.cancel()
    onPageChanged: if (themeReveal && themeReveal.phase !== "idle") themeReveal?.cancel()

    Shortcut {
        sequence: "Escape"
        context: Qt.WindowShortcut
        enabled: root.visible && !(root.page === "system" && pageLoader.item?.cropOpen)
        onActivated: root.hide()
    }

    SettingsThemeReveal {
        id: themeReveal
        anchors.fill: parent

        Rectangle {
            anchors.fill: parent
            color: Theme.opaqueSurface
        }

        RowLayout {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.topMargin: 18
            anchors.bottomMargin: 18
            width: Math.min(parent.width - 36, 1120)
            spacing: 22

            Rectangle {
                Layout.fillHeight: true
                Layout.preferredWidth: 230
                radius: 28
                color: Theme.surfaceLow

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 13
                    spacing: 12

                    PanelLabel {
                        Layout.leftMargin: 12
                        text: "Settings"
                        font.pixelSize: 28
                        font.weight: Font.Medium
                    }

                    MaterialSearchField {
                        id: search
                        Layout.fillWidth: true
                        placeholderText: "Search settings"
                        onAccepted: {
                            if (root.filteredPages.length > 0)
                                root.page = root.filteredPages[0].key
                        }
                    }

                    ListView {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: 3
                        model: root.filteredPages

                        delegate: ActionButton {
                            required property var modelData
                            width: ListView.view.width
                            height: 45
                            flat: true
                            text: modelData.title
                            selected: modelData.key === root.page
                            onClicked: root.page = modelData.key

                            contentItem: RowLayout {
                                spacing: 11

                                MaterialIcon {
                                    glyph: modelData.glyph
                                    tint: modelData.key === root.page ? Theme.primaryContainerText : Theme.surfaceVariantText
                                }

                                PanelLabel {
                                    Layout.fillWidth: true
                                    text: modelData.title
                                    font.pixelSize: 13
                                    font.weight: modelData.key === root.page ? Font.DemiBold : Font.Medium
                                    elide: Text.ElideRight
                                    color: modelData.key === root.page ? Theme.primaryContainerText : Theme.surfaceText
                                }
                            }
                        }
                    }

                    PanelLabel {
                        Layout.fillWidth: true
                        Layout.leftMargin: 7
                        visible: root.filteredPages.length === 0
                        text: "No matching sections"
                        muted: true
                    }
                }
            }

            ColumnLayout {
                Layout.fillHeight: true
                Layout.fillWidth: true
                spacing: 15

                RowLayout {
                    Layout.fillWidth: true

                    PanelLabel {
                        Layout.fillWidth: true
                        text: root.pages.find(entry => entry.key === root.page)?.title || ""
                        font.pixelSize: 29
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                    }

                    MaterialIconButton {
                        glyph: "close"
                        label: "Close Settings"
                        onClicked: root.hide()
                    }
                }

                ScrollView {
                    id: scroll
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentWidth: availableWidth
                    clip: true
                    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

                    Loader {
                        id: pageLoader
                        width: scroll.availableWidth
                        active: root.visible
                        onSourceComponentChanged: {
                            if (scroll.contentItem)
                                scroll.contentItem.contentY = 0
                        }
                        sourceComponent: {
                            switch (root.page) {
                            case "desktopwidgets": return desktopWidgetsPage
                            case "network": return networkPage
                            case "bluetooth": return bluetoothPage
                            case "sound": return soundPage
                            case "lyrics": return lyricsPage
                            case "notifications": return notificationsPage
                            case "apps": return appsPage
                            case "system": return systemPage
                            default: return appearancePage
                            }
                        }
                    }
                }

                PanelLabel {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: Preferences.saveError || SystemState.error || SystemState.message
                        || (SystemState.action ? SystemState.action + "…" : "")
                    color: Preferences.saveError || SystemState.error ? Theme.error : Theme.surfaceVariantText
                    wrapMode: Text.Wrap
                }
            }
        }
    }

    Component {
        id: desktopWidgetsPage

        ColumnLayout {
            spacing: 8

            SettingRow {
                Layout.fillWidth: true
                label: "Desktop clock"
                detail: "Show the clock on empty workspaces."

                ActionButton {
                    text: Preferences.desktopWidgetsVisible ? "On" : "Off"
                    selected: Preferences.desktopWidgetsVisible
                    onClicked: Preferences.setDesktopWidgetsVisible(!Preferences.desktopWidgetsVisible)
                }
            }

            SettingRow {
                Layout.fillWidth: true
                label: "Show extra text"
                detail: "Show a custom line below the date."

                ActionButton {
                    text: Preferences.desktopClock.showExtraText ? "On" : "Off"
                    selected: Preferences.desktopClock.showExtraText
                    onClicked: Preferences.updateDesktopClock({ showExtraText: !Preferences.desktopClock.showExtraText })
                }
            }

            SettingRow {
                Layout.fillWidth: true
                label: "Extra text"

                EntryField {
                    id: extraTextField
                    Layout.preferredWidth: 190
                    Layout.minimumWidth: 110
                    maximumLength: 80
                    placeholderText: "Enter text"
                    text: Preferences.desktopClock.extraText
                    Accessible.name: "Extra text"
                    onAccepted: Preferences.updateDesktopClock({ extraText: text.trim() })
                }

                ActionButton {
                    text: "Save"
                    enabled: extraTextField.text.trim() !== Preferences.desktopClock.extraText
                    onClicked: Preferences.updateDesktopClock({ extraText: extraTextField.text.trim() })
                }
            }

            SettingRow {
                Layout.fillWidth: true
                label: "Extra text alignment"

                ChoiceBox {
                    Layout.preferredWidth: 136
                    model: Preferences.desktopClockTextAlignments
                    textRole: "label"
                    valueRole: "value"
                    currentIndex: indexOfValue(Preferences.desktopClock.extraTextAlignment)
                    displayText: currentIndex < 0 ? "Follow style" : currentText
                    onActivated: Preferences.updateDesktopClock({ extraTextAlignment: currentValue })
                }
            }

            ColorPicker {
                Layout.fillWidth: true
                label: "Clock color"
                value: Preferences.desktopClock.textColor
                onSelected: color => Preferences.updateDesktopClock({ textColor: color })
            }

            DesktopWidgetsModule.DesktopAudioSettings {
                Layout.fillWidth: true
            }

            DesktopWidgetsModule.DesktopSelectionSettings {
                Layout.fillWidth: true
            }
        }
    }

    Component {
        id: appearancePage
        ColumnLayout {
            spacing: 8

            SettingRow {
                Layout.fillWidth: true
                label: "Material You"
                detail: "Color theme for UwU Shell"

                ActionButton {
                    id: lightThemeButton
                    text: "Light"
                    selected: Theme.mode === "light"
                    onClicked: root.themeRequested("light", lightThemeButton.mapToItem(null,
                        lightThemeButton.width / 2, lightThemeButton.height / 2))
                }
                ActionButton {
                    id: darkThemeButton
                    text: "Dark"
                    selected: Theme.mode === "dark"
                    onClicked: root.themeRequested("dark", darkThemeButton.mapToItem(null,
                        darkThemeButton.width / 2, darkThemeButton.height / 2))
                }
                ActionButton {
                    id: glassThemeButton
                    text: "Glass"
                    selected: Theme.glass
                    onClicked: root.themeRequested("glass", glassThemeButton.mapToItem(null,
                        glassThemeButton.width / 2, glassThemeButton.height / 2))
                }
            }

            SettingRow {
                Layout.fillWidth: true
                label: "Desktop wallpaper"
                detail: "Choose an image for the active wallpaper service."

                ActionButton {
                    text: "Choose image"
                    enabled: SystemState.status.wallpaper === "yes"
                    onClicked: root.chooseWallpaper()
                }
            }

            SettingRow {
                Layout.fillWidth: true
                label: "Overlay pause"
                detail: "Pause desktop panels, edge hover, and notification alerts."

                ActionButton {
                    text: Preferences.overlaysPaused ? "Resume" : "Pause"
                    selected: Preferences.overlaysPaused
                    onClicked: {
                        Preferences.overlaysPaused = !Preferences.overlaysPaused
                        if (Preferences.overlaysPaused)
                            root.hide()
                    }
                }
            }

            SettingRow {
                Layout.fillWidth: true
                label: "Edge hover"
                detail: "Top left opens Workspaces, top center opens Dashboard, and top right opens Navbar. Right center opens Volume and brightness, bottom center opens Launcher or Clipboard, and bottom right opens Quick Settings."

                ActionButton {
                    text: Preferences.edgeHover ? "On" : "Off"
                    selected: Preferences.edgeHover
                    onClicked: Preferences.apply("edgeHover", !Preferences.edgeHover)
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: animationSettings.implicitHeight + 12
                radius: 20
                color: Theme.surfaceLow

                ColumnLayout {
                    id: animationSettings
                    anchors.fill: parent
                    anchors.margins: 6
                    spacing: 4

                    SettingRow {
                        Layout.fillWidth: true
                        label: "Compiz animation"
                        detail: "Applies to hover panels and notifications. Off uses a smooth slide with a slight overshoot."

                        ActionButton {
                            text: Preferences.compizEnabled ? "On" : "Off"
                            selected: Preferences.compizEnabled
                            onClicked: Preferences.apply("compizEnabled", !Preferences.compizEnabled)
                        }
                    }

                    LevelSlider {
                        Layout.fillWidth: true
                        Layout.leftMargin: 10
                        Layout.rightMargin: 10
                        label: "Elasticity"
                        level: Preferences.compizElasticity
                        onAdjusted: value => Preferences.setCompizElasticity(value)
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: workspaceBackground.implicitHeight + 12
                radius: 20
                color: Theme.surfaceLow

                ColumnLayout {
                    id: workspaceBackground
                    anchors.fill: parent
                    anchors.margins: 6
                    spacing: 4

                    SettingRow {
                        Layout.fillWidth: true
                        label: "Workspace background"
                        detail: "Blue tint, opacity and blur for the full-screen overview."

                        ChoiceBox {
                            Layout.preferredWidth: 124
                            model: Preferences.workspaceBlues.map(shade => shade.charAt(0).toUpperCase() + shade.slice(1))
                            currentIndex: Preferences.workspaceBlues.indexOf(Preferences.workspaceBlue)
                            onActivated: index => Preferences.setWorkspaceBlue(Preferences.workspaceBlues[index])
                        }
                    }

                    LevelSlider {
                        Layout.fillWidth: true
                        Layout.leftMargin: 10
                        Layout.rightMargin: 10
                        label: "Opacity"
                        level: Preferences.workspaceOpacity
                        onAdjusted: value => Preferences.setWorkspaceOpacity(value)
                    }

                    LevelSlider {
                        Layout.fillWidth: true
                        Layout.leftMargin: 10
                        Layout.rightMargin: 10
                        label: "Blur"
                        level: Preferences.workspaceBlur
                        onAdjusted: value => Preferences.setWorkspaceBlur(value)
                    }
                }
            }

            SettingRow {
                Layout.fillWidth: true
                label: "Screen timeout"
                detail: "Turn off the display after inactivity."

                ChoiceBox {
                    Layout.preferredWidth: 124
                    model: ["Off", "1 minute", "3 minutes", "5 minutes", "10 minutes", "15 minutes"]
                    currentIndex: Preferences.timeoutOptions.indexOf(Preferences.screenTimeout)
                    onActivated: index => Preferences.apply("screenTimeout", Preferences.timeoutOptions[index])
                }
            }

            LevelSlider {
                Layout.fillWidth: true
                Layout.margins: 10
                label: "Brightness"
                available: SystemState.brightnessAvailable
                level: SystemState.brightness
                onAdjusted: value => SystemState.setBrightness(value)
            }
        }
    }

    FileDialog {
        id: wallpaperDialog
        title: "Select a wallpaper"
        parentWindow: root.contentItem.Window.window
        fileMode: FileDialog.OpenFile
        nameFilters: ["Images (*.jpg *.jpeg *.png *.webp *.bmp *.avif *.jxl)", "All files (*)"]
        onAccepted: {
            const url = selectedFile.toString()
            if (url.startsWith("file:///"))
                SystemState.control("Wallpaper", ["wallpaper", decodeURIComponent(url.slice(7))]
                    .concat(Quickshell.screens.map(screen => screen.name)))
        }
    }

    FileDialog {
        id: spectrumArtworkDialog

        title: "Choose spectrum artwork"
        parentWindow: root.contentItem.Window.window
        fileMode: FileDialog.OpenFile
        nameFilters: ["Images and GIFs (*.png *.jpg *.jpeg *.webp *.gif *.bmp *.avif)"]

        onAccepted: {
            const source = selectedFile.toString()
            if (!source.startsWith("file:///"))
                return
            Preferences.apply("spectrumArtwork", source)
            Preferences.apply("spectrumArtworkMode", "custom")
        }
    }

    Component {
        id: networkPage
        NetworkSettings {}
    }

    Component {
        id: bluetoothPage
        BluetoothSettings {}
    }

    Component {
        id: lyricsPage
        LyricsPreferences {}
    }

    Component {
        id: soundPage
        ColumnLayout {
            spacing: 8

            SettingRow {
                Layout.fillWidth: true
                label: "Spectrum artwork"
                detail: "Image or looping GIF in the center of the visualizer."

                ActionButton {
                    text: "Default"
                    selected: Preferences.spectrumArtworkMode === "default"
                    onClicked: Preferences.apply("spectrumArtworkMode", "default")
                }

                ActionButton {
                    text: "From source"
                    selected: Preferences.spectrumArtworkMode === "source"
                    onClicked: Preferences.apply("spectrumArtworkMode", "source")
                }

                ActionButton {
                    text: "Custom file"
                    selected: Preferences.spectrumArtworkMode === "custom"
                    onClicked: {
                        if (Preferences.spectrumArtwork)
                            Preferences.apply("spectrumArtworkMode", "custom")
                        else
                            spectrumArtworkDialog.open()
                    }
                }

                ActionButton {
                    text: "Replace"
                    visible: Preferences.spectrumArtworkMode === "custom"
                    onClicked: spectrumArtworkDialog.open()
                }
            }

            LevelSlider {
                Layout.fillWidth: true
                Layout.margins: 10
                label: "Output"
                available: !!SystemState.sink && !!SystemState.sink.audio
                level: SystemState.volume
                onAdjusted: value => SystemState.setLevel(SystemState.sink, value)
            }

            SettingRow {
                Layout.fillWidth: true
                label: "Output mute"
                detail: SystemState.outputName(SystemState.sink)

                ActionButton {
                    text: SystemState.muted ? "Unmute" : "Mute"
                    enabled: !!SystemState.sink && !!SystemState.sink.audio
                    onClicked: SystemState.toggleMute(SystemState.sink)
                }
            }

            Repeater {
                model: SystemState.outputDevices
                delegate: SettingRow {
                    required property var modelData
                    Layout.fillWidth: true
                    label: SystemState.outputName(modelData)
                    detail: modelData === SystemState.sink ? "Default output" : ""

                    ActionButton {
                        text: "Select"
                        selected: modelData === SystemState.sink
                        onClicked: SystemState.selectOutput(modelData)
                    }
                }
            }

            LevelSlider {
                Layout.fillWidth: true
                Layout.margins: 10
                label: "Microphone"
                available: !!SystemState.source && !!SystemState.source.audio
                level: SystemState.microphoneVolume
                onAdjusted: value => SystemState.setLevel(SystemState.source, value)
            }

            SettingRow {
                Layout.fillWidth: true
                label: "Microphone mute"
                detail: SystemState.outputName(SystemState.source)

                ActionButton {
                    text: SystemState.microphoneMuted ? "Unmute" : "Mute"
                    enabled: !!SystemState.source && !!SystemState.source.audio
                    onClicked: SystemState.toggleMute(SystemState.source)
                }
            }
        }
    }

    Component {
        id: notificationsPage
        NotificationSettings { center: root.notificationCenter }
    }

    Component {
        id: appsPage
        AppSettings { onLauncherRequested: root.launcherRequested() }
    }

    Component {
        id: systemPage
        SystemSettings {}
    }
}
