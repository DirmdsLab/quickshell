pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import "../../core"

Scope {
    id: root

    readonly property string helper: Quickshell.shellPath("scripts/wallpaper-helper")
    readonly property bool busy: phase !== "idle"
    property string phase: "idle"
    property string errorMessage: ""
    property string activePath: ""
    property string activeKind: ""
    property string activePreview: ""
    property string activeOutput: ""
    property bool shellInteracting: false
    property var focusState: ({})
    property var catalogEntries: []
    property int catalogRevision: 0
    property int wallpaperRevision: 0
    readonly property bool loadingCatalog: catalog.running
    property string catalogError: ""
    property var traversal: []
    property int pendingStep: 0
    property double catalogLoadedAt: 0
    property string fallbackAttempt: ""
    signal settingsRequested(string outputName)
    property var colors: ({})
    readonly property string output: activeOutput || Hyprland.focusedMonitor?.name || Quickshell.screens[0]?.name || ""
    readonly property string overlayPath: focusState.overlayPath || ""
    property string overlayTexturePath: ""
    readonly property bool liveWallpaperActive: activeKind === "video" || activeKind === "playlist"
    // Shell panels can take keyboard focus without changing the workspace behind them.
    readonly property bool wantsOverlay: Preferences.wallpaperFocusOverlayEnabled
        && focusState.focused === true && focusState.overlayAvailable === true
        && liveWallpaperActive
    readonly property bool overlayVisible: focusOverlays.instances.some(window => window.replacesWallpaper)
    readonly property bool holdOverlayPause: overlayVisible || focusOverlays.instances.some(window => window.progress > 0)
    readonly property bool shouldPause: focusState.pause === true || holdOverlayPause
    readonly property int desiredSaturation: Preferences.wallpaperColorEnabled && liveWallpaperActive
        ? Preferences.saturationForWallpaper(activePath) : 0
    property bool resetSaturation: false
    readonly property string colorSource: activePreview
    readonly property string accent: colors[colorSource] || ""
    property color irisFill: Theme.surface
    readonly property string transitionImage: {
        switch (Preferences.wallpaperTransitionMode) {
        case "custom": return Preferences.wallpaperTransitionImage
        case "overlay": return overlayPath || Preferences.wallpaperFocusOverlayPath
        default: return ""
        }
    }
    property string irisImagePath: ""
    property bool useIris: true
    property var pending: null
    property var applying: null
    property point irisCenter: Qt.point(0.5, 0.5)
    property real irisOpening: 1
    Behavior on irisFill {
        enabled: root.phase === "applying"
        ColorAnimation { duration: 140 }
    }

    onAccentChanged: Theme.wallpaperAccent = accent
    onColorSourceChanged: requestColor()
    onShouldPauseChanged: syncPause(false)
    onDesiredSaturationChanged: saturationUpdate.restart()
    onBusyChanged: if (!busy) saturationUpdate.restart()
    onOverlayPathChanged: if (overlayPath) overlayTexturePath = overlayPath
    onLiveWallpaperActiveChanged: if (liveWallpaperActive) fallbackAttempt = ""
    onOutputChanged: {
        focusState = {}
        traversal = []
        refreshCatalog()
        focusRefresh.restart()
    }

    function orderedEntries() {
        if (!Preferences.wallpaperModifiedFirst)
            return catalogEntries
        return catalogEntries.slice().sort((a, b) => b.modified - a.modified)
    }

    function refreshCatalog() {
        if (!output || catalog.running)
            return
        catalogError = ""
        catalog.wallpaperRevision = wallpaperRevision
        catalog.command = [helper, "catalog", output]
        catalog.running = true
    }

    function refreshFocus() {
        focusRefresh.restart()
    }

    function start(outputName) {
        if (!outputName)
            return false
        if (!startupQuery.running) {
            startupQuery.outputName = outputName
            startupQuery.command = [helper, "startup-entry", Preferences.wallpaperStartupPath]
            startupQuery.running = true
        }
        return true
    }

    function pick(entry, outputName) {
        traversal = []
        pendingStep = 0
        apply(entry, outputName)
    }

    function move(delta) {
        if (!delta || !output)
            return
        if (!catalogEntries.length) {
            pendingStep += delta
            refreshCatalog()
            return
        }
        moveInCatalog(delta)
        if (Date.now() - catalogLoadedAt > 15000)
            refreshCatalog()
    }

    function moveInCatalog(delta) {
        const desired = pending?.entry || (phase === "applying" ? applying?.entry : null)
        const kind = desired?.kind || activeKind || "video"
        if (!traversal.length || traversal[0].kind !== kind)
            traversal = orderedEntries().filter(entry => entry.kind === kind)
        if (!traversal.length)
            return
        const index = traversal.findIndex(entry => entry.path === (desired?.path || activePath))
        const base = index >= 0 ? index : delta > 0 ? -1 : 0
        const length = traversal.length
        const next = ((base + delta) % length + length) % length
        apply(traversal[next], output, Math.sign(delta), 2)
    }

    function syncPause(force) {
        const socket = focusState.socket || ""
        if (!socket || pause.running
            || (!force && pause.appliedSocket === socket && pause.appliedValue === shouldPause))
            return
        pause.requestSocket = socket
        pause.requestValue = shouldPause
        pause.command = [helper, "pause", String(shouldPause), socket]
        pause.running = true
    }

    function syncSaturation() {
        const socket = focusState.socket || ""
        if (!socket || !liveWallpaperActive || busy || saturation.running
            || (!Preferences.wallpaperColorEnabled && !resetSaturation))
            return
        if (saturation.appliedSocket === socket && saturation.appliedValue === desiredSaturation) {
            resetSaturation = false
            return
        }
        saturation.requestSocket = socket
        saturation.requestValue = desiredSaturation
        saturation.command = [helper, "saturation", String(desiredSaturation), socket]
        saturation.running = true
    }

    function requestColor() {
        if (!colorSource || colorSource in colors || palette.running)
            return
        palette.sample = colorSource
        palette.command = [helper, "color", colorSource]
        palette.running = true
    }

    function updateActive(data) {
        if (data.color)
            colors = Object.assign({}, colors, { [data.preview]: data.color })
        activePath = data.path
        activeKind = data.kind
        activePreview = data.preview
    }

    function applyFallback(outputName) {
        const path = Preferences.wallpaperFallbackPath
        if (!path || path === activePath || path === fallbackAttempt || !outputName)
            return false
        fallbackAttempt = path
        apply({ kind: "image", path, defaultImage: true }, outputName)
        return true
    }

    function apply(entry, output, direction = 0, retries = 0) {
        if (!entry || !output || (phase === "idle" && entry.path === activePath))
            return
        pending = { entry, output, direction, retries }
        if (phase === "idle") {
            errorMessage = ""
            useIris = Preferences.wallpaperTransitionMode !== "off"
            irisImagePath = transitionImage
            if (!useIris) {
                applyPending()
                return
            }
            irisCenter = Qt.point(0.15 + Math.random() * 0.7, 0.15 + Math.random() * 0.7)
            irisFill = Theme.irisColor(accent)
            phase = "closing"
            closeIris.start()
        }
    }

    function applyPending() {
        applying = pending
        pending = null
        wallpaperRevision++
        phase = "applying"
        const value = Preferences.wallpaperColorEnabled ? Preferences.saturationForWallpaper(applying.entry.path) : 0
        const action = applying.entry.defaultImage ? "apply-fallback" : applying.entry.startup ? "apply-startup" : "apply-info"
        change.command = [helper, action,
            applying.entry.kind, applying.entry.path, applying.output, String(value)]
        change.running = true
    }

    function reveal() {
        if (pending && pending.entry.path !== activePath) {
            applyPending()
        } else {
            pending = null
            if (useIris) {
                phase = "opening"
                openIris.start()
            } else {
                phase = "idle"
            }
        }
    }

    property NumberAnimation closeAnimation: NumberAnimation {
        id: closeIris
        target: root
        property: "irisOpening"
        from: 1
        to: 0
        duration: 310
        easing.type: Easing.InOutCubic
        onFinished: root.applyPending()
    }

    property NumberAnimation openAnimation: NumberAnimation {
        id: openIris
        target: root
        property: "irisOpening"
        from: 0
        to: 1
        duration: 500
        easing.type: Easing.InOutCubic
        onFinished: {
            root.phase = "idle"
            if (root.pending) {
                const request = root.pending
                root.pending = null
                root.apply(request.entry, request.output, request.direction, request.retries)
            }
        }
    }

    Process {
        id: change
        stdout: StdioCollector { id: changeOutput }
        stderr: StdioCollector { id: changeError }
        onExited: (code, status) => {
            if (code === 0 && status === 0) {
                root.activeOutput = root.applying.output
                try {
                    const data = JSON.parse(changeOutput.text)
                    root.updateActive(data)
                    root.irisFill = Theme.irisColor(data.color)
                } catch (error) {
                    root.activePath = root.applying.entry.path
                    root.activeKind = root.applying.entry.kind
                    root.activePreview = root.applying.entry.preview || root.applying.entry.path
                }
                focusRefresh.restart()
                root.errorMessage = ""
                // Let the compositor commit the new background before exposing it.
                settle.restart()
            } else {
                const failedIndex = root.traversal.findIndex(entry => entry.path === root.applying.entry.path)
                root.traversal = root.traversal.filter(entry => entry.path !== root.applying.entry.path)
                if (!root.pending && failedIndex >= 0 && root.applying.retries && root.traversal.length > 1) {
                    const count = root.traversal.length
                    const index = (failedIndex + (root.applying.direction < 0 ? -1 : 0) + count) % count
                    const entry = root.traversal[index]
                    if (entry.path !== root.activePath) {
                        root.apply(entry, root.applying.output, root.applying.direction, root.applying.retries - 1)
                        root.applyPending()
                        return
                    }
                }
                const fallback = root.applying.entry.fallback
                if (!root.pending && fallback && fallback !== root.applying.entry.path) {
                    root.pending = { entry: { kind: "video", path: fallback, startup: true }, output: root.applying.output }
                    root.applyPending()
                    return
                }
                if (!root.pending && root.applying.entry.startup && root.applyFallback(root.applying.output)) {
                    root.applyPending()
                    return
                }
                root.errorMessage = changeError.text.trim().split("\n")[0] || "Could not change wallpaper."
                root.reveal()
            }
        }
    }

    Timer { id: settle; interval: 110; onTriggered: root.reveal() }

    Process {
        id: catalog
        property int wallpaperRevision: 0
        stdout: StdioCollector { id: catalogOutput }
        onExited: (code, status) => {
            try {
                if (code !== 0 || status !== 0)
                    throw new Error("Catalog scan failed.")
                const data = JSON.parse(catalogOutput.text)
                root.catalogEntries = data.entries
                if (root.traversal.length) {
                    const kind = root.traversal[0].kind
                    root.traversal = root.orderedEntries().filter(entry => entry.kind === kind)
                }
                root.catalogLoadedAt = Date.now()
                if (!root.busy && wallpaperRevision === root.wallpaperRevision && data.current?.path
                    && (!data.current.liveRunning || data.current.kind !== "image"))
                    root.updateActive(data.current)
                root.catalogRevision++
                if (root.pendingStep) {
                    const delta = root.pendingStep
                    root.pendingStep = 0
                    root.moveInCatalog(delta)
                }
            } catch (error) {
                root.pendingStep = 0
                root.catalogError = "Could not read wallpaper folders."
            }
        }
    }

    Process {
        id: startupQuery
        property string outputName: ""
        stdout: StdioCollector { id: startupOutput }
        onExited: (code, status) => {
            if (code !== 0 || status !== 0)
                return
            try {
                const entry = JSON.parse(startupOutput.text)
                if (entry.path)
                    root.apply(entry, outputName)
                else
                    root.applyFallback(outputName)
            } catch (error) {
                console.warn("Could not select a startup wallpaper.")
            }
        }
    }

    Connections {
        target: Preferences
        function onWallpaperModifiedFirstChanged() { root.traversal = [] }
        function onWallpaperFallbackPathChanged() { root.fallbackAttempt = "" }
        function onWallpaperFocusOverlayPathChanged() {
            if (!Preferences.wallpaperFocusOverlayRandom)
                focusRefresh.restart()
        }
        function onWallpaperFocusOverlayRandomChanged() {
            root.focusState = Object.assign({}, root.focusState, { overlayPath: "", overlayAvailable: false })
            focusRefresh.restart()
        }
        function onWallpaperFocusOverlayEnabledChanged() {
            if (Preferences.wallpaperFocusOverlayRandom)
                root.focusState = Object.assign({}, root.focusState, { overlayPath: "", overlayAvailable: false })
            focusRefresh.restart()
        }
        function onWallpaperColorEnabledChanged() {
            root.resetSaturation = !Preferences.wallpaperColorEnabled && root.liveWallpaperActive
            saturationUpdate.restart()
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (["activewindowv2", "workspacev2", "focusedmonv2", "activespecialv2",
                 "openwindow", "closewindow", "changefloatingmode", "movewindowv2"].includes(event.name))
                focusRefresh.restart()
        }
    }

    Timer {
        id: focusRefresh
        interval: 55
        onTriggered: {
            if (!root.output)
                return
            if (focusProbe.running) {
                restart()
                return
            }
            const random = Preferences.wallpaperFocusOverlayEnabled && Preferences.wallpaperFocusOverlayRandom
            const overlay = random ? root.overlayPath : Preferences.wallpaperFocusOverlayPath
            focusProbe.command = [root.helper, "focus-state", root.output, overlay,
                String(root.holdOverlayPause), String(random)]
            focusProbe.running = true
        }
    }

    Timer {
        interval: 1600
        repeat: true
        running: !!root.output
        triggeredOnStart: true
        onTriggered: if (!focusRefresh.running) focusRefresh.start()
    }

    Process {
        id: focusProbe
        stdout: StdioCollector { id: focusOutput }
        onExited: (code, status) => {
            try {
                root.focusState = code === 0 && status === 0 ? JSON.parse(focusOutput.text) : {}
                root.syncPause(root.holdOverlayPause && root.focusState.paused === false)
                root.syncSaturation()
            } catch (error) {
                root.focusState = {}
            }
        }
    }

    Process {
        id: pause
        property string appliedSocket: ""
        property bool appliedValue: false
        property string requestSocket: ""
        property bool requestValue: false
        onExited: (code, status) => {
            if (code === 0 && status === 0) {
                appliedSocket = requestSocket
                appliedValue = requestValue
                root.syncPause(false)
            }
        }
    }

    Timer { id: saturationUpdate; interval: 70; onTriggered: root.syncSaturation() }

    Process {
        id: saturation
        property string appliedSocket: ""
        property int appliedValue: 0
        property string requestSocket: ""
        property int requestValue: 0
        onExited: (code, status) => {
            if (code === 0 && status === 0) {
                appliedSocket = requestSocket
                appliedValue = requestValue
                root.syncSaturation()
            }
        }
    }

    Process {
        id: probe
        property int wallpaperRevision: 0
        stdout: StdioCollector { id: probeOutput }
        onExited: (code, status) => {
            if (code !== 0 || status !== 0 || root.busy || wallpaperRevision !== root.wallpaperRevision)
                return
            try {
                const data = JSON.parse(probeOutput.text)
                const stopped = data.liveStopped || (root.liveWallpaperActive && data.liveRunning === false)
                const liveStillRunning = root.liveWallpaperActive && data.liveRunning && data.kind === "image"
                if (!liveStillRunning &&
                    (!stopped || data.path === Preferences.wallpaperFallbackPath || !root.applyFallback(root.output)))
                    root.updateActive(data)
            } catch (error) {
                console.warn("Could not read the active wallpaper.")
            }
        }
    }

    Timer {
        interval: 3000
        repeat: true
        running: !!root.output
        triggeredOnStart: true
        onTriggered: {
            if (!root.busy && !probe.running) {
                probe.wallpaperRevision = root.wallpaperRevision
                probe.command = [root.helper, "active", root.output]
                probe.running = true
            }
            root.requestColor()
        }
    }

    Process {
        id: palette
        property string sample: ""
        stdout: StdioCollector { id: paletteOutput }
        onExited: (code, status) => {
            const color = paletteOutput.text.trim()
            root.colors = Object.assign({}, root.colors, {
                [sample]: code === 0 && status === 0 && /^#[0-9a-f]{6}$/i.test(color) ? color : ""
            })
            Qt.callLater(root.requestColor)
        }
    }

    Variants {
        id: focusOverlays
        model: Quickshell.screens

        PanelWindow {
            id: replacement
            required property ShellScreen modelData
            readonly property bool replacesWallpaper: root.wantsOverlay && modelData.name === root.output
                && replacementImage.status === Image.Ready
            property real progress: replacesWallpaper ? 1 : 0
            Behavior on progress {
                NumberAnimation { duration: replacement.replacesWallpaper ? 320 : 220; easing.type: Easing.InOutCubic }
            }

            screen: modelData
            visible: replacesWallpaper || progress > 0
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            mask: Region {}
            WlrLayershell.namespace: "uwu-wallpaper-focus"
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            Image {
                id: replacementImage
                anchors.fill: parent
                asynchronous: true
                fillMode: Image.PreserveAspectCrop
                opacity: replacement.progress
                source: root.overlayTexturePath && replacement.modelData.name === root.output
                    ? "file://" + root.overlayTexturePath.split("/").map(encodeURIComponent).join("/") : ""
            }
        }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: iris

            required property ShellScreen modelData
            readonly property bool imageReady: curtain.status === Image.Ready
            readonly property real centerX: width * root.irisCenter.x
            readonly property real centerY: height * root.irisCenter.y
            readonly property real radius: root.irisOpening * (2 + Math.hypot(
                Math.max(centerX, width - centerX), Math.max(centerY, height - centerY)))

            screen: modelData
            visible: root.busy && root.useIris
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            mask: Region {}
            WlrLayershell.namespace: "uwu-wallpaper-iris"
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            Shape {
                anchors.fill: parent
                visible: !iris.imageReady
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    strokeWidth: -1
                    fillColor: root.irisFill
                    fillRule: ShapePath.OddEvenFill
                    startX: 0
                    startY: 0
                    PathLine { x: iris.width; y: 0 }
                    PathLine { x: iris.width; y: iris.height }
                    PathLine { x: 0; y: iris.height }
                    PathLine { x: 0; y: 0 }
                    PathAngleArc {
                        centerX: iris.centerX
                        centerY: iris.centerY
                        radiusX: iris.radius
                        radiusY: iris.radius
                        startAngle: 0
                        sweepAngle: 360
                        moveToStart: true
                    }
                }
            }

            Item {
                id: apertureMask
                anchors.fill: parent
                visible: false
                layer.enabled: iris.imageReady

                Rectangle {
                    x: iris.centerX - iris.radius
                    y: iris.centerY - iris.radius
                    width: iris.radius * 2
                    height: width
                    radius: iris.radius
                    antialiasing: true
                    color: "white"
                }
            }

            Image {
                id: curtain
                readonly property string path: root.busy ? root.irisImagePath : root.transitionImage
                anchors.fill: parent
                visible: iris.imageReady
                source: path ? "file://" + path.split("/").map(encodeURIComponent).join("/") : ""
                asynchronous: true
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(iris.modelData.width, iris.modelData.height)
                layer.enabled: iris.imageReady
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: apertureMask
                    maskInverted: true
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 0.3
                }
            }
        }
    }
}
