pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "../../core"
import "FullscreenGeometry.js" as Geometry

// Visual companion to the compositor's native fullscreen animation.
// Controlled requests acknowledge the rope flight, then Lua dispatches fullscreen.
// No screen capture, input grab, or independent window-resize animation.
Scope {
    id: root
    property bool suspended: false
    property bool playing: false
    property var destination: null
    property var origin: null
    property string address: ""
    property string workspaceAddress: ""
    property real progress: 0
    property double started: 0
    property double effectStart: 0
    property real elapsed: 0
    property real shot: 0
    property bool prepared: false
    property bool commitSent: false
    property bool testMode: false
    property string mode: "enter"
    property string effectSource: ""
    property real snapProgress: 0
    property double dispatchAt: 0
    property double snapStarted: 0
    property string lastNote: "none"
    property string lastWorkspace: "none"
    readonly property int snapMs: 220
    readonly property int exitReadyMs: 32
    property var specialByOutput: ({})
    property var lastConfirmed: null
    readonly property int flightMs: 180
    readonly property int nativeFlightMs: 100
    property string lastResult: "ready; waiting for fullscreen"
    property int nativeEvents: 0
    property int customEvents: 0
    property var nativeCache: ({})
    property var nativeRequest: null
    property int nativeSerial: 0
    readonly property int durationMs: 600
    readonly property var monitor: destination ? Hyprland.monitorFor(destination) : null
    readonly property string activeWorkspaceAddress: Geometry.workspaceKey(monitor?.activeWorkspace) || Geometry.workspaceKey(monitor?.lastIpcObject?.activeWorkspace)

    onSuspendedChanged: if (suspended) {
        cancelNative()
        reset()
    }
    onActiveWorkspaceAddressChanged: {
        if (playing && destination && !origin?.special && !workspaceVisible(destination, workspaceAddress, false))
            reset()
    }

    // The Lua start event precedes the native dispatcher. No native extension,
    // filesystem clock, or per-frame IPC. Client-initiated transitions use the
    // measured layout-settle lag instead.
    function startTime(next) {
        const now = Date.now()
        if (dispatchAt > 0 && now - dispatchAt < 1000)
            return dispatchAt
        return now - next.lag
    }
    function nativeStart(message) {
        const p = String(message).split(",")
        if (p.length !== 4 || !playing || !prepared || !origin || p[1] !== address
            || Number(p[2]) !== origin.token || p[3] !== mode) return
        dispatchAt = Date.now()
        commitSent = true
        shot = 1
    }
    function nativeNote(message) {
        lastNote = String(message).split(",").slice(1).join(": ")
    }

    // Workspace visibility and compositor event handling.
    function workspaceVisible(screen, key, trustCustom) {
        key = Geometry.workspaceKey(key)
        if (!screen || !key || key === "21") return false
        // Lua already validated the actual visible workspace. Do not let
        // Quickshell's legacy numeric workspace model reject that event.
        if (trustCustom) return true
        const mon = Hyprland.monitorFor(screen)
        const active = Hyprland.activeToplevel
        const known = Object.prototype.hasOwnProperty.call(specialByOutput, screen.name)
        const special = known ? specialByOutput[screen.name] : mon?.lastIpcObject?.specialWorkspace
        const normal = mon?.lastIpcObject?.activeWorkspace || mon?.activeWorkspace
        if (Geometry.workspaceMatches(key, normal, special)) return true
        const activeKey = Geometry.workspaceKey(active?.lastIpcObject?.workspace) || Geometry.workspaceKey(active?.workspace)
        return Geometry.isSpecialWorkspace(key) && activeKey === key
            && (Hyprland.focusedMonitor?.name || (active?.monitor || active?.workspace?.monitor)?.name) === screen.name
            && (!known || Geometry.workspaceMatches(key, null, special))
    }
    function specialChanged(event) {
        const change = Geometry.specialEvent(event.name, event.data, specialByOutput)
        if (!change) return
        const map = Object.assign({}, specialByOutput)
        map[change.output] = change.value
        specialByOutput = map
        if (playing && origin?.special && destination?.name === change.output) {
            const next = change.value
            if (!Geometry.workspaceMatches(workspaceAddress, null, next)) {
                cancelNative(); reset()
            }
        }
        if (Geometry.workspaceKey(change.value)) specialRefresh.restart()
        else specialRefresh.stop()
        Hyprland.refreshToplevels()
        Qt.callLater(root.rememberToplevels)
    }
    Timer {
        id: specialRefresh
        interval: 60
        onTriggered: Quickshell.execDetached(["hyprctl", "eval",
            "require('hyprland.animation.fullscreen').refresh_visible()"])
    }
    function rememberConfirmed(next, screen) {
        // Keep both modes in the fallback cache, including when the native
        // fullscreen event arrives after the custom Lua message.
        const rect = next.to
        const old = nativeCache[next.address]
        const cache = Object.assign({}, nativeCache)
        cache[next.address] = {output:screen.name, workspace:next.workspace,
            monitorId:Hyprland.monitorFor(screen)?.id ?? old?.monitorId ?? null,
            x:screen.x+rect.l, y:screen.y+rect.t, w:rect.r-rect.l, h:rect.b-rect.t,
            full:next.kind === "enter",special:next.special}
        nativeCache = cache
        lastConfirmed = {address:next.address, kind:next.kind, at:Date.now()}
    }
    // Keep routine diagnostics available on demand through fullscreen status.
    function report(message) {
        lastResult = message
    }
    function statusText() {
        return lastResult + "; native=" + nativeEvents + "; custom=" + customEvents
            + "; playing=" + playing + "; mode=" + mode + "; geometry=standard Lua; protocol=workspace-address; workspace=" + lastWorkspace + "; note=" + lastNote
            + "; phase=" + (prepared ? "target" : playing ? (snapProgress > 0 ? "snap" : mode === "exit" ? "return" : "pull") : "idle")
    }
    // Transition state machine.
    function begin(message, source) {
        if (source === "custom") ++customEvents
        if (suspended) { report("skipped: suspended"); return false }
        const outputName = String(message).split(",")[2]
        const screen = Quickshell.screens.find(s => s.name === outputName)
        if (!screen) { report("skipped: unknown output " + outputName); return false }
        const next = Geometry.parse(message, screen)
        if (!next) { report("skipped: invalid fullscreen geometry " + message); return false }
        if (!workspaceVisible(screen, next.workspace, source === "custom" || source === "test")) {
            report("skipped: workspace not visible")
            return false
        }
        if (playing && address === next.address && mode === next.kind) {
            if (source === "custom") cancelNative()
            if (!next.prepare && (prepared || source === "custom" && effectSource === "native fallback")) {
                // The final restore goal may differ from the preflight cache.
                // Adopt the actual rectangle instead of retaining the prediction.
                origin = next
                effectSource = source
                prepared = false
                commitSent = true
                shot = 1
                snapProgress = 0
                started = dispatchAt > 0 ? startTime(next) : (started || startTime(next))
                progress = Geometry.clamp((Date.now() - started) / durationMs, 0, 1)
                if (source !== "test") rememberConfirmed(next, screen)
                watchdog.restart()
                report((mode === "exit" ? "return: native exit accepted on " : "pull: native fullscreen accepted on ") + screen.name)
            }
            return true
        }
        cancelNative()
        reset()
        if (source !== "test" && !next.prepare) rememberConfirmed(next, screen)
        origin = next
        address = next.address
        workspaceAddress = next.workspace
        lastWorkspace = next.workspace + "@" + screen.name
        destination = screen
        mode = next.kind
        effectSource = source
        testMode = source === "test"
        prepared = next.prepare
        effectStart = next.prepare ? 0 : startTime(next)
        elapsed = next.lag
        shot = next.kind === "exit" && !next.prepare ? 1 : 0
        progress = next.prepare ? 0 : Geometry.clamp((Date.now() - effectStart) / durationMs, 0, 1)
        started = next.prepare ? 0 : effectStart
        playing = true
        watchdog.restart()
        report((prepared ? (mode === "exit" ? "targeting exit " : "targeting ") : (mode === "exit" ? "returning " : "pulling "))
            + (source || "custom") + " on " + screen.name)
        return true
    }

    function test(exit) {
        const screen = Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name)
            || Quickshell.screens[0]
        if (!screen) return "no screen"
        const active = Hyprland.activeToplevel
        const ws = Geometry.workspaceKey(active?.lastIpcObject?.workspace) || Geometry.workspaceKey(active?.workspace)
            || Geometry.workspaceKey(Hyprland.monitorFor(screen)?.activeWorkspace) || "1"
        const normal = [Math.round(screen.x + screen.width * 0.22), Math.round(screen.y + screen.height * 0.22),
            Math.round(screen.width * 0.56), Math.round(screen.height * 0.56)]
        const full = [screen.x, screen.y, screen.width, screen.height]
        const msg = [exit ? "uwu-fullscreen-prepare-exit" : "uwu-fullscreen-prepare", "abcdef", screen.name, Geometry.encodeWorkspace(ws)]
            .concat(exit ? full : normal, exit ? normal : full).join(",")
        return begin(msg, "test") ? "effect started (visual test only)" : lastResult
    }
    function cancelAddress(value) {
        const a = Geometry.normalAddress(value)
        if (playing && address === a) reset()
    }
    function reset() {
        playing = false
        watchdog.stop()
        destination = null
        origin = null
        address = ""
        workspaceAddress = ""
        progress = 0
        started = 0
        effectStart = 0
        elapsed = 0
        shot = 0
        prepared = false
        commitSent = false
        testMode = false
        snapProgress = 0
        snapStarted = 0
        dispatchAt = 0
        mode = "enter"
        effectSource = ""
    }
    function tick() {
        if (!playing) return
        const now = Date.now()
        if (!effectStart) effectStart = now
        elapsed = Math.max(0, now - effectStart)
        if (prepared) {
            shot = mode === "exit" ? 1 : Geometry.flight(elapsed, flightMs)
            if (elapsed >= (mode === "exit" ? exitReadyMs : flightMs) && !commitSent) {
                commitSent = true
                shot = 1
                if (testMode) {
                    prepared = false
                    started = now
                } else {
                    const method = mode === "exit" ? "commit_exit" : "commit"
                    Quickshell.execDetached(["hyprctl", "eval",
                        "require('hyprland.animation.fullscreen')." + method + "('" + address + "'," + origin.token + ")"])
                }
            }
            return
        }
        if (!started) started = now
        const nativeElapsed = Math.max(0, now - started)
        if (!commitSent && !testMode && mode !== "exit") shot = Geometry.flight(nativeElapsed, nativeFlightMs)
        else shot = 1
        progress = Geometry.clamp(nativeElapsed / durationMs, 0, 1)
        if (mode === "exit") {
            if (progress >= 1 && !snapStarted) snapStarted = now
            if (snapStarted) snapProgress = Geometry.clamp((now - snapStarted) / snapMs, 0, 1)
            if (snapProgress >= 1) reset()
        } else if (progress >= 1) reset()
    }
    // IPC fallback: used when an application requests fullscreen directly.
    function rememberToplevels() {
        const cache = Object.assign({}, nativeCache)
        const live = new Set()
        for (const window of (Hyprland.toplevels?.values || [])) {
            const info = window.lastIpcObject
            const a = Geometry.normalAddress(window.address || info?.address)
            if (!a) continue
            live.add(a)
            const ws = Geometry.workspaceKey(info?.workspace) || Geometry.workspaceKey(window.workspace)
            let output = (window.monitor || window.workspace?.monitor)?.name
            if (Geometry.isSpecialWorkspace(ws)) {
                const opened = Quickshell.screens.find(s => {
                    const spec = specialByOutput[s.name] ?? Hyprland.monitorFor(s)?.lastIpcObject?.specialWorkspace
                    return spec && Geometry.workspaceMatches(ws, null, spec)
                })
                if (opened) output = opened.name
                else if (Geometry.normalAddress(Hyprland.activeToplevel?.address) === a)
                    output = Hyprland.focusedMonitor?.name || output
            }
            const screen = Quickshell.screens.find(s => s.name === output)
            if (!screen || !ws || !workspaceVisible(screen, ws, false)) continue
            // Do not overwrite a freshly confirmed state with the previous
            // IPC snapshot while it is still catching up to the event.
            if (lastConfirmed?.address === a && Date.now() - lastConfirmed.at < 250) continue
            const box = Geometry.clientBox(info, screen, ws)
            if (box) cache[a] = box
        }
        for (const a of Object.keys(cache)) if (!live.has(a)) delete cache[a]
        nativeCache = cache
    }
    function cancelNative() {
        nativeDelay.stop()
        ++nativeSerial
        nativeRequest = null
    }
    function nativeFullscreen(value) {
        ++nativeEvents
        const v = String(value)
        if (suspended || (v !== "0" && v !== "1")) return
        const kind = v === "1" ? "enter" : "exit"
        const active = Geometry.normalAddress(Hyprland.activeToplevel?.address)
        if (lastConfirmed?.kind === kind && lastConfirmed.address === active
                && Date.now() - lastConfirmed.at < 200) return
        // Snapshot BEFORE refreshing: the previous mode must survive an exit.
        const boxes = Object.assign({}, nativeCache)
        if (playing && prepared && mode === kind && origin && destination) {
            const r = origin.from
            boxes[address] = {output:destination.name, workspace:workspaceAddress,
                monitorId:Hyprland.monitorFor(destination)?.id ?? null,
                x:destination.x+r.l, y:destination.y+r.t, w:r.r-r.l, h:r.b-r.t,
                full:kind === "exit",special:origin.special}
        }
        nativeRequest = {serial:++nativeSerial, boxes:boxes, active:active,
            at:Date.now(), kind:kind, tries:0}
        nativeDelay.restart()
    }
    Component.onCompleted: rememberToplevels()
    Timer {
        id: nativeDelay
        interval: 50
        onTriggered: {
            if (!root.nativeRequest || root.suspended) return
            if (nativeQuery.running) { nativeDelay.restart(); return }
            nativeQuery.request = root.nativeRequest
            nativeQuery.running = true
        }
    }
    Process {
        id: nativeQuery
        command: ["hyprctl", "-j", "clients"]
        property var request: null
        stdout: StdioCollector { id: nativeOutput }
        onExited: (code, status) => {
            const req = nativeQuery.request
            nativeQuery.request = null
            if (!req || root.nativeSerial !== req.serial || root.suspended) return
            root.nativeRequest = null
            if (code !== 0 || status !== 0) { root.report("native query failed"); return }
            try {
                const clients = JSON.parse(nativeOutput.text)
                const message = Geometry.nativeMessage(clients, req.boxes, Quickshell.screens, req.active, Date.now() - req.at, req.kind)
                if (message) root.begin(message, "native fallback")
                else if (req.tries < 2) {
                    root.nativeRequest = Object.assign({}, req, {tries:req.tries+1})
                    nativeDelay.restart()
                    return
                } else root.report("native " + req.kind + ": no matching settled rectangle")
                Hyprland.refreshToplevels()
            } catch (error) { root.report("native query: " + error) }
        }
    }
    Timer {
        id: watchdog
        interval: 2000
        onTriggered: {
            root.report("effect watchdog: layer did not finish")
            console.warn("[Fullscreen] " + root.lastResult)
            root.reset()
        }
    }
    Connections {
        target: Hyprland
        ignoreUnknownSignals: true
        function onActiveToplevelChanged() { Qt.callLater(root.rememberToplevels) }
        function onRawEvent(event) {
            if (event.name === "fullscreen") root.nativeFullscreen(event.data)
            else if (event.name === "custom" && event.data.startsWith("uwu-fullscreen-start,")) root.nativeStart(event.data)
            else if (event.name === "custom" && event.data.startsWith("uwu-fullscreen-note,")) root.nativeNote(event.data)
            else if (event.name === "activespecial" || event.name === "activespecialv2") root.specialChanged(event)
            else if (event.name === "configreloaded" || event.name === "monitorremoved"
                || event.name === "monitorremovedv2") { root.specialByOutput = ({}); root.cancelNative(); root.reset() }
            else if (event.name === "closewindow") { root.cancelAddress(event.data); Qt.callLater(root.rememberToplevels) }
            else if (event.name === "movewindowv2" || event.name === "movewindow")
                root.cancelAddress(event.data.split(",")[0])
            else if (["activewindowv2", "openwindow", "workspacev2", "moveworkspacev2"].includes(event.name))
                Qt.callLater(root.rememberToplevels)
        }
    }

    // Rendering only. No input capture or compositor configuration changes.
    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: panel
            required property ShellScreen modelData
            screen: modelData
            readonly property bool selected: root.playing && root.destination?.name === modelData.name
            visible: selected
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            mask: Region {}
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "uwu-fullscreen-pull"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            readonly property var hole: panel.selected && root.origin
                ? Geometry.aperture(root.origin, width, height, root.progress)
                : {l:0, t:0, r:width, b:height}
            readonly property real fxAlpha: Geometry.visualAlpha(root.elapsed, root.progress, root.mode, root.snapProgress)
            readonly property real blurA: Geometry.blurAlpha(root.elapsed, root.progress, root.mode, root.snapProgress)
            readonly property real ropeA: Geometry.ropeAlpha(root.elapsed, root.progress, root.mode, root.snapProgress)
            readonly property color tint: Theme.mixColor(Theme.opaqueSurface, Theme.accent, Theme.glass ? 0.30 : 0.18)
            readonly property color shade: Qt.rgba(tint.r, tint.g, tint.b,
                (Theme.glass ? 0.46 : Theme.dark ? 0.54 : 0.39) * panel.blurA)
            readonly property color cord: Theme.mixColor(Theme.primary, "#ffffff", 0.34)
            FrameAnimation {
                running: panel.selected && panel.visible && panel.width > 0 && panel.height > 0
                onTriggered: root.tick()
            }
            function screenCorner(i) {
                return Qt.point(i % 2 ? width : 0, i >= 2 ? height : 0)
            }
            function windowCorner(i) {
                const c = Geometry.cornerPoint(hole, i)
                return Qt.point(c.x, c.y)
            }
            Item {
                anchors.fill: parent
                clip: true
                Rectangle { x: 0; y: 0; width: panel.width; height: panel.hole.t; color: panel.shade }
                Rectangle { x: 0; y: panel.hole.b; width: panel.width; height: Math.max(0, panel.height - y); color: panel.shade }
                Rectangle { x: 0; y: panel.hole.t; width: panel.hole.l; height: Math.max(0, panel.hole.b - y); color: panel.shade }
                Rectangle { x: panel.hole.r; y: panel.hole.t; width: Math.max(0, panel.width - x); height: Math.max(0, panel.hole.b - y); color: panel.shade }

                Rectangle {
                    x: panel.hole.l; y: panel.hole.t
                    width: Math.max(0, panel.hole.r-x); height: Math.max(0, panel.hole.b-y)
                    color: "transparent"
                    border.color: panel.cord; border.width: 1.5
                    opacity: panel.fxAlpha * (0.45 + 0.55*root.shot)
                    antialiasing: true
                }

                Repeater {
                    model: 4
                    Item {
                        id: rope
                        required property int index
                        anchors.fill: parent
                        readonly property point anchorPoint: panel.screenCorner(index)
                        readonly property point cornerPoint: panel.windowCorner(index)
                        readonly property var curve: Geometry.rope(anchorPoint, cornerPoint,
                            root.shot, root.progress, root.elapsed, width, height, root.mode, root.snapProgress)
                        visible: panel.selected && (curve.length > 1 || (curve.tail?.length || 0) > 1)
                        opacity: panel.ropeA
                        Shape {
                            anchors.fill: parent
                            preferredRendererType: Shape.CurveRenderer
                            antialiasing: true
                            ShapePath {
                                fillColor: "transparent"
                                strokeColor: Qt.rgba(0.04, 0.03, 0.08, 0.84)
                                strokeWidth: 6.0
                                capStyle: ShapePath.RoundCap
                                startX: rope.anchorPoint.x; startY: rope.anchorPoint.y
                                PathCubic {
                                    control1X: rope.curve.c1x; control1Y: rope.curve.c1y
                                    control2X: rope.curve.c2x; control2Y: rope.curve.c2y
                                    x: rope.curve.x; y: rope.curve.y
                                }
                            }
                            ShapePath {
                                fillColor: "transparent"
                                strokeColor: panel.cord
                                strokeWidth: 3.0
                                capStyle: ShapePath.RoundCap
                                startX: rope.anchorPoint.x; startY: rope.anchorPoint.y
                                PathCubic {
                                    control1X: rope.curve.c1x; control1Y: rope.curve.c1y
                                    control2X: rope.curve.c2x; control2Y: rope.curve.c2y
                                    x: rope.curve.x; y: rope.curve.y
                                }
                            }
                        }
                        Rectangle {
                            x: rope.curve.x - width / 2; y: rope.curve.y - height / 2
                            width: 9
                            height: width
                            radius: width / 2
                            color: panel.cord
                            border.color: Qt.rgba(0.04, 0.03, 0.08, 0.70)
                            border.width: 1.2
                            visible: rope.curve.length > 1
                            antialiasing: true
                        }
                        // Tiny end fragment stays attached to the restored
                        // window corner, so the break happens at the window.
                        Shape {
                            anchors.fill: parent
                            visible: (rope.curve.tail?.length || 0) > 1
                            preferredRendererType: Shape.CurveRenderer
                            antialiasing: true
                            readonly property var t: rope.curve.tail || {sx:0,sy:0,c1x:0,c1y:0,c2x:0,c2y:0,x:0,y:0}
                            id: tailShape
                            ShapePath {
                                fillColor: "transparent"
                                strokeColor: Qt.rgba(0.04,0.03,0.08,0.82)
                                strokeWidth: 6
                                capStyle: ShapePath.RoundCap
                                startX: tailShape.t.sx; startY: tailShape.t.sy
                                PathCubic {
                                    control1X: tailShape.t.c1x; control1Y: tailShape.t.c1y
                                    control2X: tailShape.t.c2x; control2Y: tailShape.t.c2y
                                    x: tailShape.t.x; y: tailShape.t.y
                                }
                            }
                            ShapePath {
                                fillColor: "transparent"
                                strokeColor: panel.cord
                                strokeWidth: 3
                                capStyle: ShapePath.RoundCap
                                startX: tailShape.t.sx; startY: tailShape.t.sy
                                PathCubic {
                                    control1X: tailShape.t.c1x; control1Y: tailShape.t.c1y
                                    control2X: tailShape.t.c2x; control2Y: tailShape.t.c2y
                                    x: tailShape.t.x; y: tailShape.t.y
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
