pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Controls.Basic
import Quickshell.Io
import "../../core"
import "../../ui"

PanelCard {
    id: root

    required property WallpaperController controller
    required property string outputName
    readonly property real transitionProgress: transition.progress
    readonly property var modes: [
        { kind: "image", label: "Wallpaper Image", empty: "No images found." },
        { kind: "video", label: "Wallpaper Live", empty: "No videos found." },
        { kind: "playlist", label: "Wallpaper Live Playlist", empty: "No playlists with playable videos found." },
        { kind: "settings", label: "Settings", empty: "" }
    ]
    readonly property int defaultMode: 1
    property var catalogEntries: []
    property int mode: defaultMode
    readonly property bool showingSettings: modes[mode].kind === "settings"
    property int selection: 0
    property int previousWallpaperMode: defaultMode
    property bool settingsOnOpen: false
    property bool startAtFirst: false
    property bool applyFirstAfterScan: false
    property var selectedByMode: ({})
    property var thumbnailCache: ({})
    readonly property var entries: catalogEntries.filter(entry => entry.kind === modes[mode].kind)
    readonly property int gap: 8
    readonly property real thumbnailWidth: Math.floor((width - 32 - gap * 2) / 3)
    readonly property real thumbnailHeight: thumbnailWidth * 9 / 16
    readonly property real cardStride: thumbnailWidth + gap
    property int carouselAnchor: 0
    property real carouselOffset: 0
    property int modeDirection: 1
    property real modeReveal: 1

    width: Math.min(760, parent.width - 40)
    // Match the normal six-row launcher height (36 + 52 + 12 + 6*58 + 5*6).
    readonly property real settingsHeight: Math.max(1, Math.min(478, parent.height - 32))
    height: showingSettings ? settingsHeight : 122 + thumbnailHeight
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.bottom
    attachToBottom: true
    centeredOnEdge: true

    Behavior on height {
        enabled: root.open && root.transitionProgress > 0.99
        NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
    }

    function wrap(index) {
        return entries.length ? ((index % entries.length) + entries.length) % entries.length : 0
    }

    function settleCarousel() {
        slide.stop()
        carouselAnchor = selection
        carouselOffset = 0
    }

    function restoreSelection() {
        const kind = modes[mode].kind
        const path = selectedByMode[kind] || (controller.activeKind === kind ? controller.activePath : "")
        const index = startAtFirst ? 0 : Math.max(0, entries.findIndex(entry => entry.path === path))
        if (selection !== index || !slide.running) {
            selection = index
            settleCarousel()
        }
    }

    function selectMode(index) {
        const next = Math.max(0, Math.min(modes.length - 1, index))
        if (mode === next)
            return
        applyFirstAfterScan = false
        startAtFirst = false
        modeDirection = next > mode ? 1 : -1
        settleCarousel()
        if (next !== modes.length - 1)
            previousWallpaperMode = next
        mode = next
        restoreSelection()
        revealMode.restart()
    }

    function resetSelection(applyFirst = false) {
        if (showingSettings)
            selectMode(previousWallpaperMode)
        catalogEntries = controller.orderedEntries()
        selection = 0
        startAtFirst = true
        settleCarousel()
        controller.refreshCatalog()
        if (applyFirst) {
            if (controller.loadingCatalog)
                applyFirstAfterScan = true
            else
                choose(0)
        }
        focusPanel()
    }

    function choose(index, close = false, direction = 0) {
        if (!entries[index])
            return
        const previous = selection
        settleCarousel()
        selection = index
        startAtFirst = false
        applyFirstAfterScan = false
        selectedByMode = Object.assign({}, selectedByMode, { [modes[mode].kind]: entries[index].path })
        if (direction && previous !== index && wrap(previous + direction) === index) {
            slide.to = -direction * cardStride
            slide.start()
        } else {
            settleCarousel()
        }
        controller.pick(entries[index], outputName)
        if (close)
            hide()
    }

    function step(delta) {
        if (entries.length > 1)
            choose(wrap(selection + delta), false, delta)
    }

    function fileUrl(path) {
        return "file://" + path.split("/").map(encodeURIComponent).join("/")
    }

    onOpenChanged: {
        if (!open) {
            applyFirstAfterScan = false
            return
        }
        mode = settingsOnOpen ? modes.length - 1 : defaultMode
        settingsOnOpen = false
        startAtFirst = false
        selectedByMode = ({})
        revealMode.stop()
        modeReveal = 1
        previousWallpaperMode = defaultMode
        catalogEntries = controller.orderedEntries()
        restoreSelection()
        controller.errorMessage = ""
        controller.refreshCatalog()
    }

    Item {
        id: keyTarget
        focus: true
        Keys.onLeftPressed: root.step(-1)
        Keys.onRightPressed: root.step(1)
        Keys.onUpPressed: root.selectMode(root.mode - 1)
        Keys.onDownPressed: root.selectMode(root.mode + 1)
        Keys.onReturnPressed: if (!root.showingSettings) root.choose(root.selection, true)
        Keys.onEnterPressed: if (!root.showingSettings) root.choose(root.selection, true)
        Keys.onPressed: event => {
            if (!root.showingSettings && event.key === Qt.Key_R && event.modifiers === Qt.NoModifier) {
                root.resetSelection(true)
                event.accepted = true
            }
        }
    }

    function focusPanel() {
        if (open)
            keyTarget.forceActiveFocus()
    }

    NumberAnimation {
        id: slide
        target: root
        property: "carouselOffset"
        from: 0
        duration: 175
        easing.type: Easing.OutCubic
        onFinished: {
            root.carouselAnchor = root.selection
            root.carouselOffset = 0
        }
    }

    NumberAnimation {
        id: revealMode
        target: root
        property: "modeReveal"
        from: 0
        to: 1
        duration: 200
        easing.type: Easing.OutCubic
    }

    Connections {
        target: root.controller
        function onCatalogRevisionChanged() {
            if (root.open) {
                root.catalogEntries = root.controller.orderedEntries()
                if (root.applyFirstAfterScan) {
                    root.applyFirstAfterScan = false
                    root.choose(0)
                } else
                    root.restoreSelection()
            }
        }
        function onCatalogErrorChanged() {
            if (root.applyFirstAfterScan && root.controller.catalogError) {
                root.applyFirstAfterScan = false
                root.choose(0)
            }
        }
        function onSettingsRequested(outputName) {
            if (outputName !== root.outputName)
                return
            if (root.open)
                root.selectMode(root.modes.length - 1)
            else
                root.settingsOnOpen = true
        }
    }

    Connections {
        target: Preferences
        function onWallpaperModifiedFirstChanged() {
            root.catalogEntries = root.controller.orderedEntries()
            root.restoreSelection()
        }
    }

    Column {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 10

        Row {
            id: modeTabs
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 6

            Repeater {
                model: root.modes

                Rectangle {
                    id: tab

                    required property int index
                    required property var modelData
                    readonly property bool selected: root.mode === index

                    width: title.implicitWidth + 24
                    height: 30
                    radius: 15
                    color: selected ? Theme.primaryContainer : Theme.surfaceHigh
                    Behavior on color { ColorAnimation { duration: 170 } }

                    Text {
                        id: title
                        anchors.centerIn: parent
                        text: tab.modelData.label
                        color: tab.selected ? Theme.primaryContainerText : Theme.surfaceVariantText
                        font.pixelSize: 13
                    }

                    TapHandler { onTapped: root.selectMode(tab.index) }
                }
            }
        }

        ScrollView {
            id: settingsScroll
            width: parent.width
            height: Math.max(1, root.height - 32 - modeTabs.height - shortcutHint.height
                - 2 * parent.spacing - (statusLabel.visible ? statusLabel.height + parent.spacing : 0))
            contentWidth: availableWidth
            contentHeight: wallpaperSettingsLoader.height
            visible: root.showingSettings
            opacity: 0.45 + 0.55 * root.modeReveal
            transform: Translate { y: (1 - root.modeReveal) * root.modeDirection * 10 }
            clip: true
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
            ScrollBar.vertical.policy: ScrollBar.AsNeeded

            Loader {
                id: wallpaperSettingsLoader
                width: settingsScroll.availableWidth
                height: item ? item.implicitHeight : (status === Loader.Error ? 40 : 0)
                active: false

                // The settings page is optional. A failure loading it must
                // never prevent the shared overlay/launcher from starting.
                Component.onCompleted: {
                    setSource(Qt.resolvedUrl("WallpaperSettings.qml"), {
                        popupViewport: settingsScroll,
                        catalogEntries: Qt.binding(function() { return root.catalogEntries }),
                        loadingCatalog: Qt.binding(function() { return root.controller.loadingCatalog }),
                        controller: root.controller,
                        outputName: Qt.binding(function() { return root.outputName })
                    })
                    if (root.showingSettings)
                        active = true
                }
                Connections {
                    target: root
                    function onShowingSettingsChanged() {
                        if (root.showingSettings)
                            wallpaperSettingsLoader.active = true
                    }
                }
                Connections {
                    target: wallpaperSettingsLoader.item
                    function onResetRequested() { root.resetSelection() }
                }
                Text {
                    width: parent.width
                    visible: wallpaperSettingsLoader.status === Loader.Error
                    text: "Wallpaper settings failed to load. Check the Quickshell log."
                    color: Theme.error
                    wrapMode: Text.WordWrap
                }
            }
        }

        Item {
            width: parent.width
            height: root.thumbnailHeight
            visible: !root.showingSettings
            clip: true
            opacity: 0.45 + 0.55 * root.modeReveal
            transform: Translate { y: (1 - root.modeReveal) * root.modeDirection * 10 }

            Repeater {
                model: root.entries.length ? 5 : 0

                delegate: Item {
                    id: card

                    required property int index
                    readonly property int slot: index - 2
                    readonly property int entryIndex: root.wrap(root.carouselAnchor + slot)
                    readonly property var entry: root.entries[entryIndex]
                    readonly property bool selected: slot === (slide.running ? -Math.sign(slide.to) : 0)
                    readonly property string previewPath: entry?.preview || ""
                    readonly property string thumbnailKey: entry && entry.kind !== "image"
                        ? previewPath + ":" + entry.modified : ""
                    property string requestedKey: ""
                    readonly property string thumbnailPath: root.thumbnailCache[thumbnailKey] || ""

                    width: root.thumbnailWidth
                    height: root.thumbnailHeight
                    x: (slot + 1) * root.cardStride + root.carouselOffset
                    visible: root.entries.length > 1 || slot === 0
                    readonly property real radius: Math.min(18, width / 2, height / 2)
                    readonly property int frameWidth: selected ? 3 : 1

                    function requestThumbnail() {
                        if (!visible || !thumbnailKey || thumbnailKey in root.thumbnailCache || thumbnailJob.running)
                            return
                        requestedKey = thumbnailKey
                        thumbnailJob.command = [root.controller.helper, "thumbnail", previewPath]
                        thumbnailJob.running = true
                    }

                    onThumbnailKeyChanged: Qt.callLater(requestThumbnail)
                    onVisibleChanged: if (visible) Qt.callLater(requestThumbnail)

                    Process {
                        id: thumbnailJob
                        stdout: StdioCollector { id: thumbnailResult }
                        onExited: (code, status) => {
                            root.thumbnailCache = Object.assign({}, root.thumbnailCache, {
                                [card.requestedKey]: code === 0 && status === 0 ? thumbnailResult.text.trim() : ""
                            })
                            Qt.callLater(card.requestThumbnail)
                        }
                    }

                    Rectangle {
                        id: thumbnailMask
                        anchors.fill: parent
                        radius: card.radius
                        color: "white"
                        antialiasing: true
                        visible: false
                        layer.enabled: true
                        layer.smooth: true
                    }

                    // Composite the entire thumbnail before masking its outer edge.
                    // Masking individual surfaces creates overlapping AA fringes.
                    Item {
                        anchors.fill: parent
                        clip: true
                        layer.enabled: card.visible
                        layer.smooth: true
                        layer.effect: MultiEffect {
                            autoPaddingEnabled: false
                            maskEnabled: true
                            maskSource: thumbnailMask
                        }

                        Rectangle {
                            anchors.fill: parent
                            color: Theme.surfaceHigh
                        }

                        Image {
                            id: preview
                            anchors.fill: parent
                            asynchronous: true
                            smooth: true
                            fillMode: Image.PreserveAspectCrop
                            sourceSize.width: 480
                            source: card.entry?.kind === "image" ? root.fileUrl(card.previewPath)
                                : card.thumbnailPath ? root.fileUrl(card.thumbnailPath) : ""
                            visible: status === Image.Ready
                        }

                        Text {
                            anchors.centerIn: parent
                            text: card.entry?.kind === "playlist" ? "Playlist"
                                : card.entry?.kind === "video" ? "Video" : "Image"
                            color: Theme.surfaceVariantText
                            visible: !preview.visible
                        }

                        // Extend the frame outside the final silhouette. Only its
                        // inner edge is rendered here; the mask defines the outer edge.
                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: -2
                            radius: card.radius + 2
                            color: "transparent"
                            antialiasing: true
                            border.width: card.frameWidth + 2
                            border.color: card.selected ? Theme.primary : Theme.outlineVariant
                        }
                    }

                    TapHandler {
                        onTapped: root.choose(card.entryIndex, false, Math.sign(card.slot))
                    }
                }
            }

            WheelHandler {
                property real distance: 0
                onWheel: event => {
                    const delta = event.angleDelta.x || event.angleDelta.y
                    distance += delta
                    if (Math.abs(distance) >= 120) {
                        root.step(distance > 0 ? -1 : 1)
                        distance = 0
                    }
                }
            }

            DragHandler {
                target: null
                xAxis.enabled: true
                yAxis.enabled: false
                onActiveChanged: {
                    if (!active && Math.abs(translation.x) > 36)
                        root.step(translation.x > 0 ? -1 : 1)
                }
            }

            Text {
                anchors.centerIn: parent
                visible: !root.entries.length
                text: root.controller.loadingCatalog ? "Loading wallpapers…"
                    : root.controller.catalogError || root.modes[root.mode].empty
                color: Theme.surfaceVariantText
            }
        }

        Text {
            id: statusLabel
            width: parent.width
            visible: !root.showingSettings || !!root.controller.errorMessage
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideMiddle
            text: root.controller.errorMessage || (root.entries[root.selection]?.name || "")
            color: root.controller.errorMessage ? Theme.error : Theme.surfaceText
            font.pixelSize: 13
        }

        Text {
            id: shortcutHint
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.showingSettings ? "↑ ↓  Mode     Tab  Settings controls     Esc  Close"
                : "↑ ↓  Mode     ← →  Switch     R  Apply first     Enter  Apply & close     Esc  Close"
            color: Theme.surfaceVariantText
            font.pixelSize: 11
        }
    }
}
