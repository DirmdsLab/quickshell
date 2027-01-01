pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root
    visible: false

    property string mode: "dark"
    // Normalized position relative to the available screen area.
    property var virtualKeyboardPosition: ({ x: 0.5, y: 1 })
    property var virtualKeyboardBubblePosition: ({ x: 1, y: 1 })
    property string virtualKeyboardLayout: "floating"
    property bool wallpaperThemeEnabled: true
    property bool wallpaperFocusOverlayEnabled: false
    property string wallpaperFocusOverlayPath: ""
    property bool wallpaperFocusOverlayRandom: false
    property int wallpaperFocusOverlayDelaySeconds: 5
    property string wallpaperStartupPath: ""
    property string wallpaperFallbackPath: ""
    readonly property var wallpaperTransitionModes: ["overlay", "custom", "solid", "off"]
    property string wallpaperTransitionMode: "overlay"
    property string wallpaperTransitionImage: ""
    property bool wallpaperModifiedFirst: true
    property bool wallpaperColorEnabled: false
    property int wallpaperGlobalSaturation: 0
    property var wallpaperSaturation: ({})
    property string wallpaperActivePath: ""
    property var wallpaperClockProfiles: ({})
    // Keep the original property interface; the value is derived from the
    // active path rather than a saved global switch.
    readonly property var activeWallpaperProfile: wallpaperActivePath
        ? wallpaperClockProfiles[wallpaperActivePath] || null : null
    property bool wallpaperClockSpecific: !!activeWallpaperProfile
        && activeWallpaperProfile.specific === true
    property bool edgeHover: true
    property bool overlaysPaused: false
    property bool compizEnabled: true
    property int compizElasticity: 100
    readonly property real panelElasticity: compizEnabled ? compizElasticity / 100 : 0
    property int workspaceOpacity: 63
    property int workspaceBlur: 0
    property string workspaceBlue: "azure"
    readonly property var workspaceBlues: ["sky", "azure", "indigo", "blue"]
    property bool doNotDisturb: false
    property bool keepHistory: true
    property bool notificationSound: false
    property int screenTimeout: 0
    property string networkSpeedUnit: "Mbps"
    property int performanceIntervalMs: 2000
    property string performanceGpu: ""
    readonly property int minimumPerformanceIntervalMs: 500
    readonly property int maximumPerformanceIntervalMs: 10000
    property var mutedApps: []
    property string configSaveError: ""
    property string wallpaperSaveError: ""
    readonly property string saveError: wallpaperSaveError || configSaveError
    property bool hasProfilePhoto: false
    property bool profilePhotoInAssets: false
    property int profilePhotoRevision: 0
    property string profilePhotoError: ""
    property string spectrumArtworkMode: "default"
    property string spectrumArtwork: ""
    property bool lyricsOverlayEnabled: false
    readonly property var lyricsDefaults: Object.freeze({ lyricsDelayMs: 0, lyricsStyle: "highlight",
        lyricsTextSize: 17, lyricsAutoFollow: true, lyricsVisualizer: true, lyricsVisualizerHeight: 42 })
    readonly property var lyricsStyles: ["highlight", "spotlight", "plain"]
    readonly property int lyricsDelayLimitMs: 10000
    readonly property int lyricsMinimumTextSize: 12
    readonly property int lyricsMaximumTextSize: 36
    property int lyricsDelayMs: lyricsDefaults.lyricsDelayMs
    property string lyricsStyle: lyricsDefaults.lyricsStyle
    property int lyricsTextSize: lyricsDefaults.lyricsTextSize
    property bool lyricsAutoFollow: lyricsDefaults.lyricsAutoFollow
    property bool lyricsVisualizer: lyricsDefaults.lyricsVisualizer
    readonly property var desktopClockDefaults: Object.freeze({
        fontFamily: "Cherry Bomb One", textColor: "#ffffff", style: "default", background: false,
        extraText: "", showExtraText: false, extraTextAlignment: "",
        enterAnimation: "none", exitAnimation: "none", enterDirection: "top", exitDirection: "top", layouts: {}
    })
    property var sharedDesktopClock: desktopClockDefaults
    property bool sharedDesktopWidgetsVisible: true
    // One workspace visibility rule for every wallpaper. Existing clock
    // profiles still override the shared enabled flag, animations and layout.
    readonly property var desktopClockVisibilityModes: [
        { label: "Empty only", value: "empty" },
        { label: "Allow floating", value: "no-tiled" },
        { label: "Always", value: "always" }
    ]
    property string desktopClockVisibilityMode: "no-tiled"
    readonly property string clockWallpaperKey: wallpaperClockSpecific ? wallpaperActivePath : ""
    readonly property var clockProfile: clockWallpaperKey ? wallpaperClockProfiles[clockWallpaperKey] : null
    readonly property var desktopClock: clockProfile ? Object.assign({}, sharedDesktopClock, clockProfile) : sharedDesktopClock
    readonly property bool desktopWidgetsVisible: clockProfile?.enabled ?? sharedDesktopWidgetsVisible
    property bool desktopSelectionEnabled: true
    property string desktopSelectionColor: "#7aa2f7"
    readonly property var desktopAudioBarsDefaults: Object.freeze({
        enabled: true, opacity: 30, maximumHeight: 70, barCount: 16, barGap: 6,
        color: "#ffffff", gradientEnabled: false, gradientStart: 0,
        gradientTopColor: "#ffffff", gradientBottomColor: "#7aa2f7", style: "square"
    })
    property var sharedDesktopAudioBars: desktopAudioBarsDefaults
    property var desktopAudioBars: clockProfile && clockProfile.audioBars
        ? clockProfile.audioBars : sharedDesktopAudioBars
    readonly property var desktopClockTextAlignments: [
        { label: "Left", value: "left" }, { label: "Center", value: "center" }, { label: "Right", value: "right" }
    ]
    readonly property int lyricsMinimumVisualizerHeight: 16
    readonly property int lyricsMaximumVisualizerHeight: 96
    property int lyricsVisualizerHeight: lyricsDefaults.lyricsVisualizerHeight
    property var storedConfig: ({})
    property bool writableConfig: false
    property bool savingConfig: false
    property bool savePending: false
    readonly property string configPath: Quickshell.shellPath("config-user.json")
    readonly property string wallpaperConfigPath: Quickshell.shellPath("user-data/wallpaper.json")
    readonly property var wallpaperConfigKeys: [
        "wallpaperThemeEnabled", "wallpaperFocusOverlayEnabled", "wallpaperFocusOverlayPath",
        "wallpaperFocusOverlayRandom", "wallpaperFocusOverlayDelaySeconds",
        "wallpaperStartupPath", "wallpaperFallbackPath",
        "wallpaperTransitionMode", "wallpaperTransitionImage", "wallpaperModifiedFirst",
        "wallpaperColorEnabled", "wallpaperGlobalSaturation", "wallpaperSaturation", "wallpaperClockProfiles"
    ]
    property var storedWallpaperConfig: ({})
    property bool writableWallpaperConfig: false
    property bool savingWallpaperConfig: false
    property bool wallpaperSavePending: false
    // Never remove legacy wallpaper preferences until the separate file is safely saved.
    property bool wallpaperConfigReady: false
    readonly property bool profilePhotoBusy: photoOperation.phase !== ""
    readonly property string croppedProfilePhotoPath: Quickshell.shellPath("user-assets/profile-photo.png")
    readonly property string profilePhotoPath: profilePhotoInAssets ? croppedProfilePhotoPath : Quickshell.statePath("profile-photo")
    readonly property url profilePhotoUrl: Qt.resolvedUrl(profilePhotoPath)
    readonly property var timeoutOptions: [0, 60, 180, 300, 600, 900]

    function apply(key, value) {
        if (key === "wallpaperClockSpecific") {
            setWidgetProfileEnabled(wallpaperActivePath, value === true)
            return
        }
        if (key === "desktopAudioBars") {
            updateDesktopAudioBars(value)
            return
        }
        if (key === "wallpaperFocusOverlayDelaySeconds") {
            if (!Number.isFinite(value))
                return
            value = Math.max(0, Math.min(60, Math.round(value)))
        }
        root[key] = value
        if (wallpaperConfigKeys.includes(key))
            queueWallpaperSave()
        else
            queueSave()
    }

    function updateSharedDesktopClock(changes) {
        apply("sharedDesktopClock", Object.assign({}, sharedDesktopClock, changes))
    }

    function isWidgetProfile(value) {
        return !!value && typeof value === "object" && !Array.isArray(value)
    }

    function snapshotWidgetProfile(previous) {
        const saved = isWidgetProfile(previous) ? previous : {}
        const result = Object.assign({}, sharedDesktopClock,
            { enabled: sharedDesktopWidgetsVisible }, saved)
        result.audioBars = normalizedAudioBars(saved.audioBars, sharedDesktopAudioBars)
        return JSON.parse(JSON.stringify(result))
    }

    function setWidgetProfileEnabled(path, selected) {
        if (!path)
            return
        const existing = wallpaperClockProfiles[path]
        const wasEnabled = !!existing && existing.specific === true
        if (wasEnabled === selected)
            return
        const next = Object.assign({}, wallpaperClockProfiles)
        const profile = selected ? snapshotWidgetProfile(existing) : Object.assign({}, existing)
        profile.specific = selected
        next[path] = profile
        apply("wallpaperClockProfiles", next)
    }

    function loadWallpaperClockProfiles(profiles, legacySpecific) {
        const next = {}
        if (!isWidgetProfile(profiles))
            return next
        const paths = Object.keys(profiles)
        for (let i = 0; i < paths.length; i++) {
            const path = paths[i]
            const saved = profiles[path]
            if (!path || !isWidgetProfile(saved))
                continue
            const profile = snapshotWidgetProfile(saved)
            profile.specific = typeof saved.specific === "boolean" ? saved.specific : legacySpecific === true
            if (!profile.specific && !isWidgetProfile(saved.audioBars))
                delete profile.audioBars
            next[path] = profile
        }
        return next
    }

    function updateDesktopClock(changes) {
        const path = clockWallpaperKey
        if (path) {
            const profile = Object.assign({}, desktopClock, { enabled: desktopWidgetsVisible },
                changes, { specific: true, audioBars: desktopAudioBars })
            apply("wallpaperClockProfiles", Object.assign({}, wallpaperClockProfiles, { [path]: profile }))
        } else {
            updateSharedDesktopClock(changes)
        }
    }

    function setDesktopWidgetsVisible(visible) {
        if (clockWallpaperKey)
            updateDesktopClock({ enabled: visible })
        else
            apply("sharedDesktopWidgetsVisible", visible)
    }

    function updateSharedDesktopAudioBars(changes) {
        apply("sharedDesktopAudioBars", Object.assign({}, sharedDesktopAudioBars, changes))
    }

    function updateDesktopAudioBars(changes) {
        const path = clockWallpaperKey
        if (path) {
            const profile = Object.assign({}, wallpaperClockProfiles[path], {
                audioBars: Object.assign({}, desktopAudioBars, changes), specific: true
            })
            apply("wallpaperClockProfiles", Object.assign({}, wallpaperClockProfiles, { [path]: profile }))
        } else {
            updateSharedDesktopAudioBars(changes)
        }
    }

    function saturationForWallpaper(path) {
        const value = wallpaperSaturation[path]
        return Number.isFinite(value) ? Math.max(-100, Math.min(100, Math.round(value))) : wallpaperGlobalSaturation
    }

    function setWallpaperSaturation(path, value) {
        if (path && Number.isFinite(value))
            apply("wallpaperSaturation", Object.assign({}, wallpaperSaturation, {
                [path]: Math.max(-100, Math.min(100, Math.round(value)))
            }))
    }

    function setWallpaperSaturationOverride(path, enabled) {
        if (!path)
            return
        if (enabled) {
            setWallpaperSaturation(path, wallpaperGlobalSaturation)
        } else {
            const next = Object.assign({}, wallpaperSaturation)
            delete next[path]
            apply("wallpaperSaturation", next)
        }
    }

    function hexColorOrDefault(value, fallback) {
        return typeof value === "string" && /^#[0-9a-f]{6}$/i.test(value) ? value.toLowerCase() : fallback
    }

    function normalizedAudioBars(value, fallback) {
        const defaults = fallback || desktopAudioBarsDefaults
        const bars = isWidgetProfile(value) ? value : {}
        return {
            enabled: typeof bars.enabled === "boolean" ? bars.enabled : defaults.enabled,
            opacity: Number.isFinite(bars.opacity) ? Math.max(0, Math.min(100, Math.round(bars.opacity))) : defaults.opacity,
            maximumHeight: Number.isFinite(bars.maximumHeight)
                ? Math.max(5, Math.min(100, Math.round(bars.maximumHeight))) : defaults.maximumHeight,
            barCount: Number.isFinite(bars.barCount) ? Math.max(4, Math.min(64, Math.round(bars.barCount))) : defaults.barCount,
            barGap: Number.isFinite(bars.barGap) ? Math.max(0, Math.min(48, Math.round(bars.barGap))) : defaults.barGap,
            color: hexColorOrDefault(bars.color, defaults.color),
            gradientEnabled: typeof bars.gradientEnabled === "boolean" ? bars.gradientEnabled : defaults.gradientEnabled,
            gradientStart: Number.isFinite(bars.gradientStart)
                ? Math.max(0, Math.min(100, Math.round(bars.gradientStart))) : defaults.gradientStart,
            gradientTopColor: hexColorOrDefault(bars.gradientTopColor, defaults.gradientTopColor),
            gradientBottomColor: hexColorOrDefault(bars.gradientBottomColor, defaults.gradientBottomColor),
            style: ["square", "rounded", "pill"].includes(bars.style) ? bars.style : defaults.style
        }
    }

    function queueSave() {
        if (!writableConfig)
            return
        savePending = true
        Qt.callLater(root.writeConfig)
    }

    function writeConfig() {
        if (savingConfig || !savePending)
            return

        savePending = false
        const next = Object.assign({}, storedConfig, {
            mode: mode,
            virtualKeyboardPosition: virtualKeyboardPosition,
            virtualKeyboardBubblePosition: virtualKeyboardBubblePosition,
            virtualKeyboardLayout: virtualKeyboardLayout,
            edgeHover: edgeHover,
            compizEnabled: compizEnabled,
            compizElasticity: compizElasticity,
            workspaceOpacity: workspaceOpacity,
            workspaceBlur: workspaceBlur,
            workspaceBlue: workspaceBlue,
            doNotDisturb: doNotDisturb,
            keepHistory: keepHistory,
            notificationSound: notificationSound,
            screenTimeout: screenTimeout,
            networkSpeedUnit: networkSpeedUnit,
            performanceIntervalMs: performanceIntervalMs,
            performanceGpu: performanceGpu,
            mutedApps: mutedApps,
            hasProfilePhoto: hasProfilePhoto,
            profilePhotoInAssets: profilePhotoInAssets,
            spectrumArtworkMode: spectrumArtworkMode,
            spectrumArtwork: spectrumArtwork,
            lyricsOverlayEnabled: lyricsOverlayEnabled,
            lyricsDelayMs: lyricsDelayMs,
            lyricsStyle: lyricsStyle,
            lyricsTextSize: lyricsTextSize,
            lyricsAutoFollow: lyricsAutoFollow,
            lyricsVisualizer: lyricsVisualizer,
            lyricsVisualizerHeight: lyricsVisualizerHeight,
            desktopClock: sharedDesktopClock,
            desktopWidgetsVisible: sharedDesktopWidgetsVisible,
            desktopClockVisibilityMode: desktopClockVisibilityMode,
            desktopSelectionEnabled: desktopSelectionEnabled,
            desktopSelectionColor: desktopSelectionColor,
            desktopAudioBars: sharedDesktopAudioBars
        })
        if (wallpaperConfigReady) {
            for (const key of wallpaperConfigKeys)
                delete next[key]
            delete next.wallpaperClockSpecific
            delete next.wallpaperRecentFirst
            delete next.wallpaperRecentPaths
        }
        const serialized = JSON.stringify(next, null, 2) + "\n"
        if (file.text() === serialized)
            return

        savingConfig = true
        file.setText(serialized)
    }

    function queueWallpaperSave() {
        wallpaperSavePending = true
        if (writableWallpaperConfig)
            Qt.callLater(root.writeWallpaperConfig)
    }

    function confirmWallpaperSaved() {
        if (!wallpaperConfigReady) {
            wallpaperConfigReady = true
            // Migration is committed only after wallpaper.json is available.
            queueSave()
        }
    }

    function wallpaperConfigSnapshot() {
        const next = Object.assign({}, storedWallpaperConfig)
        for (const key of wallpaperConfigKeys)
            next[key] = root[key]
        delete next.wallpaperClockSpecific
        delete next.wallpaperRecentFirst
        delete next.wallpaperRecentPaths
        return next
    }

    function writeWallpaperConfig() {
        if (!writableWallpaperConfig || savingWallpaperConfig || !wallpaperSavePending)
            return
        wallpaperSavePending = false
        const next = wallpaperConfigSnapshot()
        const serialized = JSON.stringify(next, null, 2) + "\n"
        if (wallpaperFile.text() === serialized) {
            confirmWallpaperSaved()
            return
        }
        savingWallpaperConfig = true
        wallpaperFile.setText(serialized)
    }

    function reportConfigError(message) {
        configSaveError = message
        console.warn(message)
    }

    function reportWallpaperError(message) {
        wallpaperSaveError = message
        console.warn(message)
    }

    function resetLyrics() {
        for (const [key, value] of Object.entries(lyricsDefaults))
            root[key] = value
        queueSave()
    }

    function setWorkspaceOpacity(value) {
        if (Number.isFinite(value))
            apply("workspaceOpacity", Math.max(0, Math.min(100, Math.round(value))))
    }

    function setCompizElasticity(value) {
        if (Number.isFinite(value))
            apply("compizElasticity", Math.max(0, Math.min(100, Math.round(value))))
    }

    function setWorkspaceBlur(value) {
        if (Number.isFinite(value))
            apply("workspaceBlur", Math.max(0, Math.min(100, Math.round(value))))
    }

    function setWorkspaceBlue(value) {
        if (workspaceBlues.includes(value))
            apply("workspaceBlue", value)
    }

    function toggleApp(app) {
        const next = mutedApps.slice()
        const index = next.indexOf(app)
        if (index < 0)
            next.push(app)
        else
            next.splice(index, 1)
        apply("mutedApps", next)
    }

    function saveProfilePhoto(cropItem) {
        if (!cropItem || profilePhotoBusy)
            return
        profilePhotoError = ""
        photoOperation.cropItem = cropItem
        photoOperation.run("stage", ["profile-photo-stage", croppedProfilePhotoPath])
    }

    function removeProfilePhoto() {
        if (profilePhotoBusy)
            return
        profilePhotoError = ""
        photoOperation.run("remove", ["profile-photo-remove", profilePhotoPath])
    }

    Timer {
        interval: 3000
        running: photoOperation.phase === "capture"
        onTriggered: photoOperation.fail("The photo preview could not be captured.")
    }

    Process {
        id: photoOperation
        property string phase: ""
        property Item cropItem: null
        property string stagedPath: ""

        stdout: StdioCollector { id: photoOutput }
        stderr: StdioCollector { id: photoError }

        function run(nextPhase, args) {
            phase = nextPhase
            exec(["bash", Quickshell.shellPath("scripts/system-controls")].concat(args))
        }

        function fail(message) {
            if (stagedPath)
                Quickshell.execDetached(["bash", Quickshell.shellPath("scripts/system-controls"), "profile-photo-remove", stagedPath])
            stagedPath = ""
            cropItem = null
            phase = ""
            root.profilePhotoError = message
        }

        onExited: (code, status) => {
            if (code !== 0 || status !== 0) {
                fail(photoError.text.trim() || "The profile photo could not be updated.")
                return
            }
            if (phase === "stage") {
                stagedPath = photoOutput.text.trim()
                const destination = stagedPath
                phase = "capture"
                const started = destination && cropItem && cropItem.grabToImage(result => {
                    if (phase !== "capture" || stagedPath !== destination)
                        return
                    if (result.saveToFile(destination))
                        run("publish", ["profile-photo-commit", destination, root.croppedProfilePhotoPath])
                    else
                        fail("The square photo could not be saved.")
                }, Qt.size(512, 512))
                cropItem = null
                if (!started)
                    fail("The photo preview is unavailable.")
                return
            }
            const savedInAssets = phase === "publish"
            stagedPath = ""
            phase = ""
            root.apply("profilePhotoInAssets", savedInAssets)
            root.apply("hasProfilePhoto", savedInAssets)
            root.profilePhotoRevision += 1
        }
    }

    FileView {
        id: file
        property int readError: FileViewError.Unknown
        path: root.configPath
        printErrors: false
        atomicWrites: true
        blockLoading: true

        onLoaded: { readError = FileViewError.Success }
        onLoadFailed: error => { readError = error }
        onSaved: {
            root.savingConfig = false
            root.configSaveError = ""
            Qt.callLater(root.writeConfig)
        }
        onSaveFailed: error => {
            root.savingConfig = false
            root.reportConfigError("Could not save config-user.json: " + FileViewError.toString(error))
            Qt.callLater(root.writeConfig)
        }
    }

    Process {
        id: wallpaperDirectory
        onExited: (code, status) => {
            root.writableWallpaperConfig = code === 0 && status === 0
            if (root.writableWallpaperConfig)
                root.queueWallpaperSave()
            else
                root.reportWallpaperError("Could not create user-data directory for wallpaper.json.")
        }
    }

    FileView {
        id: wallpaperFile
        property int readError: FileViewError.Unknown
        path: root.wallpaperConfigPath
        printErrors: false
        atomicWrites: true
        blockLoading: true

        onLoaded: { readError = FileViewError.Success }
        onLoadFailed: error => { readError = error }
        onSaved: {
            root.savingWallpaperConfig = false
            root.wallpaperSaveError = ""
            root.confirmWallpaperSaved()
            Qt.callLater(root.writeWallpaperConfig)
        }
        onSaveFailed: error => {
            root.savingWallpaperConfig = false
            root.reportWallpaperError("Could not save user-data/wallpaper.json: " + FileViewError.toString(error))
            Qt.callLater(root.writeWallpaperConfig)
        }
    }

    FileView {
        id: legacyFile
        property int readError: FileViewError.Unknown
        path: Quickshell.statePath("preferences.json")
        printErrors: false
        preload: false
        blockLoading: true
        onLoaded: { readError = FileViewError.Success }
        onLoadFailed: error => { readError = error }
    }

    function loadWallpaperPreferences(saved) {
        if (typeof saved.wallpaperThemeEnabled === "boolean")
            wallpaperThemeEnabled = saved.wallpaperThemeEnabled
        if (typeof saved.wallpaperFocusOverlayEnabled === "boolean")
            wallpaperFocusOverlayEnabled = saved.wallpaperFocusOverlayEnabled
        if (typeof saved.wallpaperFocusOverlayPath === "string")
            wallpaperFocusOverlayPath = saved.wallpaperFocusOverlayPath
        if (typeof saved.wallpaperFocusOverlayRandom === "boolean")
            wallpaperFocusOverlayRandom = saved.wallpaperFocusOverlayRandom
        if (Number.isFinite(saved.wallpaperFocusOverlayDelaySeconds))
            wallpaperFocusOverlayDelaySeconds = Math.max(0, Math.min(60, Math.round(saved.wallpaperFocusOverlayDelaySeconds)))
        if (typeof saved.wallpaperStartupPath === "string")
            wallpaperStartupPath = saved.wallpaperStartupPath
        if (typeof saved.wallpaperFallbackPath === "string")
            wallpaperFallbackPath = saved.wallpaperFallbackPath
        if (wallpaperTransitionModes.includes(saved.wallpaperTransitionMode))
            wallpaperTransitionMode = saved.wallpaperTransitionMode
        if (typeof saved.wallpaperTransitionImage === "string")
            wallpaperTransitionImage = saved.wallpaperTransitionImage
        if (typeof saved.wallpaperModifiedFirst === "boolean")
            wallpaperModifiedFirst = saved.wallpaperModifiedFirst
        if (typeof saved.wallpaperColorEnabled === "boolean")
            wallpaperColorEnabled = saved.wallpaperColorEnabled
        if (Number.isFinite(saved.wallpaperGlobalSaturation))
            wallpaperGlobalSaturation = Math.max(-100, Math.min(100, Math.round(saved.wallpaperGlobalSaturation)))
        if (saved.wallpaperSaturation && typeof saved.wallpaperSaturation === "object" && !Array.isArray(saved.wallpaperSaturation))
            wallpaperSaturation = saved.wallpaperSaturation
        wallpaperClockProfiles = loadWallpaperClockProfiles(saved.wallpaperClockProfiles, saved.wallpaperClockSpecific)
    }

    function initializeWallpaperConfig() {
        const text = wallpaperFile.text()
        if (wallpaperFile.readError === FileViewError.Success) {
            try {
                const saved = JSON.parse(text)
                if (!saved || typeof saved !== "object" || Array.isArray(saved))
                    throw new Error("Expected a JSON object.")
                storedWallpaperConfig = saved
                // The separate file takes priority. Legacy keys fill only missing fields.
                loadWallpaperPreferences(Object.assign({}, storedConfig, saved))
                writableWallpaperConfig = true
                // Commit only if migration/normalization actually changes the file.
                // Comparing parsed objects avoids writes on every shell startup.
                if (writableConfig) {
                    const next = wallpaperConfigSnapshot()
                    if (JSON.stringify(next) !== JSON.stringify(saved))
                        queueWallpaperSave()
                    else
                        confirmWallpaperSaved()
                }
            } catch (error) {
                loadWallpaperPreferences(storedConfig)
                reportWallpaperError("Could not read user-data/wallpaper.json: " + error)
            }
        } else {
            loadWallpaperPreferences(storedConfig)
            if (wallpaperFile.readError === FileViewError.FileNotFound && writableConfig) {
                wallpaperSavePending = true
                wallpaperDirectory.exec(["mkdir", "-p", "--", Quickshell.shellPath("user-data")])
            } else if (wallpaperFile.readError !== FileViewError.FileNotFound) {
                reportWallpaperError("Could not read user-data/wallpaper.json: " + FileViewError.toString(wallpaperFile.readError))
            }
        }
    }

    function loadConfig(text, name) {
        try {
            const saved = JSON.parse(text)
            if (!saved || typeof saved !== "object" || Array.isArray(saved))
                throw new Error("Expected a JSON object.")
            storedConfig = saved
            mode = ["dark", "light", "glass"].includes(saved.mode) ? saved.mode : "dark"
            if (saved.virtualKeyboardPosition && Number.isFinite(saved.virtualKeyboardPosition.x)
                    && Number.isFinite(saved.virtualKeyboardPosition.y)) {
                virtualKeyboardPosition = {
                    x: Math.max(0, Math.min(1, saved.virtualKeyboardPosition.x)),
                    y: Math.max(0, Math.min(1, saved.virtualKeyboardPosition.y))
                }
            }
            virtualKeyboardLayout = saved.virtualKeyboardLayout === "docked" ? "docked" : "floating"
            if (saved.virtualKeyboardBubblePosition && Number.isFinite(saved.virtualKeyboardBubblePosition.x)
                    && Number.isFinite(saved.virtualKeyboardBubblePosition.y)) {
                virtualKeyboardBubblePosition = {
                    x: Math.max(0, Math.min(1, saved.virtualKeyboardBubblePosition.x)),
                    y: Math.max(0, Math.min(1, saved.virtualKeyboardBubblePosition.y))
                }
            }
            if (typeof saved.edgeHover === "boolean")
                edgeHover = saved.edgeHover
            if (typeof saved.compizEnabled === "boolean")
                compizEnabled = saved.compizEnabled
            if (Number.isFinite(saved.compizElasticity))
                compizElasticity = Math.max(0, Math.min(100, Math.round(saved.compizElasticity)))
            if (Number.isFinite(saved.workspaceOpacity))
                workspaceOpacity = Math.max(0, Math.min(100, Math.round(saved.workspaceOpacity)))
            if (Number.isFinite(saved.workspaceBlur))
                workspaceBlur = Math.max(0, Math.min(100, Math.round(saved.workspaceBlur)))
            if (workspaceBlues.includes(saved.workspaceBlue))
                workspaceBlue = saved.workspaceBlue
            doNotDisturb = saved.doNotDisturb === true
            if (typeof saved.keepHistory === "boolean")
                keepHistory = saved.keepHistory
            notificationSound = saved.notificationSound === true
            hasProfilePhoto = saved.hasProfilePhoto === true
            profilePhotoInAssets = saved.profilePhotoInAssets === true
            if (typeof saved.spectrumArtwork === "string" && saved.spectrumArtwork.startsWith("file:///"))
                spectrumArtwork = saved.spectrumArtwork
            if (saved.spectrumArtworkMode === "custom" && !!spectrumArtwork)
                spectrumArtworkMode = "custom"
            else
                spectrumArtworkMode = saved.spectrumArtworkMode === "source" ? "source" : "default"
            lyricsOverlayEnabled = saved.lyricsOverlayEnabled === true
            if (Number.isFinite(saved.lyricsDelayMs)) {
                lyricsDelayMs = Math.max(-lyricsDelayLimitMs,
                    Math.min(lyricsDelayLimitMs, Math.round(saved.lyricsDelayMs)))
            }
            if (lyricsStyles.includes(saved.lyricsStyle))
                lyricsStyle = saved.lyricsStyle
            if (Number.isFinite(saved.lyricsTextSize)) {
                lyricsTextSize = Math.max(lyricsMinimumTextSize,
                    Math.min(lyricsMaximumTextSize, Math.round(saved.lyricsTextSize)))
            }
            if (typeof saved.lyricsAutoFollow === "boolean")
                lyricsAutoFollow = saved.lyricsAutoFollow
            if (typeof saved.lyricsVisualizer === "boolean")
                lyricsVisualizer = saved.lyricsVisualizer
            if (Number.isFinite(saved.lyricsVisualizerHeight)) {
                lyricsVisualizerHeight = Math.max(lyricsMinimumVisualizerHeight,
                    Math.min(lyricsMaximumVisualizerHeight, Math.round(saved.lyricsVisualizerHeight)))
            }
            if (timeoutOptions.includes(saved.screenTimeout))
                screenTimeout = saved.screenTimeout
            networkSpeedUnit = saved.networkSpeedUnit === "MB/s" ? "MB/s" : "Mbps"
            if (Number.isFinite(saved.performanceIntervalMs)) {
                performanceIntervalMs = Math.max(minimumPerformanceIntervalMs,
                    Math.min(maximumPerformanceIntervalMs, Math.round(saved.performanceIntervalMs)))
            }
            if (typeof saved.performanceGpu === "string")
                performanceGpu = saved.performanceGpu
            if (Array.isArray(saved.mutedApps))
                mutedApps = saved.mutedApps.filter(app => typeof app === "string")
            if (saved.desktopClock && typeof saved.desktopClock === "object" && !Array.isArray(saved.desktopClock)) {
                const clock = Object.assign({}, saved.desktopClock)
                sharedDesktopWidgetsVisible = clock.enabled !== false
                delete clock.enabled
                sharedDesktopClock = Object.assign({}, desktopClockDefaults, clock)
            }
            if (typeof saved.desktopWidgetsVisible === "boolean")
                sharedDesktopWidgetsVisible = saved.desktopWidgetsVisible
            if (desktopClockVisibilityModes.some(option => option.value === saved.desktopClockVisibilityMode))
                desktopClockVisibilityMode = saved.desktopClockVisibilityMode
            if (typeof saved.desktopSelectionEnabled === "boolean")
                desktopSelectionEnabled = saved.desktopSelectionEnabled
            desktopSelectionColor = hexColorOrDefault(saved.desktopSelectionColor, desktopSelectionColor)
            sharedDesktopAudioBars = normalizedAudioBars(saved.desktopAudioBars)
            return true
        } catch (error) {
            reportConfigError("Could not read " + name + ": " + error)
            return false
        }
    }

    Component.onCompleted: {
        const text = file.text()
        if (file.readError === FileViewError.Success) {
            writableConfig = loadConfig(text, "config-user.json")
        } else if (file.readError === FileViewError.FileNotFound) {
            const previous = legacyFile.text()
            if (legacyFile.readError === FileViewError.Success) {
                writableConfig = loadConfig(previous, "preferences.json")
            } else if (legacyFile.readError === FileViewError.FileNotFound) {
                writableConfig = true
            } else {
                reportConfigError("Could not read preferences.json: " + FileViewError.toString(legacyFile.readError))
            }
            queueSave()
        } else {
            reportConfigError("Could not read config-user.json: " + FileViewError.toString(file.readError))
        }
        try {
            initializeWallpaperConfig()
        } catch (error) {
            reportWallpaperError("Could not initialize user-data/wallpaper.json: " + error)
        }
    }
}
