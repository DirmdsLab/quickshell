pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import QtQuick.Layouts
import Quickshell
import "../../core"
import "../../ui"

FloatingWindow {
    id: root

    required property var notificationCenter
    signal launcherRequested()
    readonly property bool open: visible
    property string page: "appearance"
    readonly property var pages: [
        { key: "appearance", title: "Appearance", glyph: "◐", tags: "theme wallpaper display brightness hover sleep workspace transparency tint opacity blue blur animation compiz elasticity magic lamp" },
        { key: "network", title: "Network & internet", glyph: "◉", tags: "wifi ethernet hotspot vpn airplane" },
        { key: "bluetooth", title: "Bluetooth", glyph: "ᛒ", tags: "connected devices pair scan" },
        { key: "sound", title: "Sound", glyph: "♫", tags: "volume audio mute microphone output speakers media artwork image gif" },
        { key: "notifications", title: "Notifications", glyph: "●", tags: "history do not disturb apps alerts" },
        { key: "apps", title: "Apps & permissions", glyph: "▦", tags: "default browser apps flatpak privacy" },
        { key: "system", title: "System", glyph: "⚙", tags: "profile avatar photo hardware specs cpu gpu ram battery storage lock locale time updates about version" }
    ]
    readonly property var filteredPages: pages.filter(entry => {
        const term = search.text.trim().toLowerCase()
        return !term || (entry.title + " " + entry.tags).toLowerCase().includes(term)
    })

    title: "UwU Settings"
    implicitWidth: 948
    implicitHeight: 650
    minimumSize: Qt.size(670, 425)
    color: Theme.surface
    visible: false

    function showSection(section) {
        if (section && pages.some(entry => entry.key === section))
            page = section
        search.clear()
        visible = true
        focusSearch()
    }

    function chooseWallpaper() { wallpaperDialog.open() }

    function chooseProfilePhoto() {
        Qt.callLater(() => {
            if (page === "system" && pageLoader.item)
                pageLoader.item.choosePhoto()
        })
    }

    function show() { showSection("") }
    function hide() { visible = false }
    function toggle() { visible ? hide() : show() }
    function focusSearch() {
        if (visible)
            Qt.callLater(search.forceActiveFocus)
    }

    Shortcut {
        sequence: "Escape"
        context: Qt.WindowShortcut
        enabled: root.visible
        onActivated: root.hide()
    }

    RowLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.topMargin: 15
        anchors.bottomMargin: 15
        width: Math.min(parent.width - 30, 1120)
        spacing: 17

        Rectangle {
            Layout.fillHeight: true
            Layout.preferredWidth: 224
            radius: 25
            color: Theme.surfaceLow

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 13
                spacing: 10

                PanelLabel {
                    Layout.leftMargin: 7
                    text: "Settings"
                    font.pixelSize: 27
                    font.weight: Font.DemiBold
                }

                EntryField {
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
                    spacing: 5
                    model: root.filteredPages

                    delegate: ActionButton {
                        required property var modelData
                        width: ListView.view.width
                        text: modelData.glyph + "  " + modelData.title
                        selected: modelData.key === root.page
                        onClicked: root.page = modelData.key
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
            spacing: 11

            RowLayout {
                Layout.fillWidth: true

                PanelLabel {
                    Layout.fillWidth: true
                    text: root.pages.find(entry => entry.key === root.page).title
                    font.pixelSize: 25
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                ActionButton {
                    text: "×"
                    Accessible.name: "Close Settings"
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
                        case "network": return networkPage
                        case "bluetooth": return bluetoothPage
                        case "sound": return soundPage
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

    Component {
        id: appearancePage
        ColumnLayout {
            spacing: 8

            SettingRow {
                Layout.fillWidth: true
                label: "Material You"
                detail: "Color theme for UwU Shell"

                ActionButton {
                    text: "Light"
                    selected: !Theme.dark
                    onClicked: Preferences.apply("mode", "light")
                }
                ActionButton {
                    text: "Dark"
                    selected: Theme.dark
                    onClicked: Preferences.apply("mode", "dark")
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
                label: "Edge hover"
                detail: "Top left opens Workspaces, top center opens Dashboard, and top right opens Navbar. Bottom left opens the System tray, bottom center opens Launcher or Clipboard, and bottom right opens Quick Settings."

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
        id: mediaArtworkDialog
        property bool forSpectrum: false

        title: "Choose an image or GIF"
        parentWindow: root.contentItem.Window.window
        fileMode: FileDialog.OpenFile
        nameFilters: ["Images and GIFs (*.png *.jpg *.jpeg *.webp *.gif *.bmp *.avif)"]

        function choose(spectrum) {
            forSpectrum = spectrum
            open()
        }

        onAccepted: {
            const source = selectedFile.toString()
            if (!source.startsWith("file:///"))
                return
            if (forSpectrum) {
                Preferences.apply("spectrumArtwork", source)
                Preferences.apply("spectrumArtworkMode", "custom")
            } else {
                Preferences.apply("mediaArtwork", source)
            }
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
        id: soundPage
        ColumnLayout {
            spacing: 8

            SettingRow {
                Layout.fillWidth: true
                label: "Spectrum artwork"
                detail: "Image in the center of the audio visualizer."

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
                            mediaArtworkDialog.choose(true)
                    }
                }

                ActionButton {
                    text: "Replace"
                    visible: Preferences.spectrumArtworkMode === "custom"
                    onClicked: mediaArtworkDialog.choose(true)
                }
            }

            SettingRow {
                Layout.fillWidth: true
                label: "Media illustration"
                detail: Preferences.mediaArtwork ? "Image or GIF selected" : "Optional image or GIF beside the media controls."

                ActionButton {
                    text: "Choose file"
                    onClicked: mediaArtworkDialog.choose(false)
                }

                ActionButton {
                    text: "Clear"
                    enabled: !!Preferences.mediaArtwork
                    onClicked: Preferences.apply("mediaArtwork", "")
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
