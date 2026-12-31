pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Hyprland
import Quickshell.Io

Item {
    id: root
    visible: false

    property var request: null
    property var queuedRequest: null
    property var commands: []

    function isSpecial(name) {
        return name === "special" || name.startsWith("special:")
    }

    function switchTo(name, destinationMonitor, sourceMonitor, windowAddress, useSelector) {
        if (!name || /[\r\n\u0000]/.test(name))
            return

        const next = {
            name: name.startsWith("name:") ? name.slice(5) : name,
            destinationMonitor: destinationMonitor,
            sourceMonitor: sourceMonitor,
            useSelector: !!useSelector,
            windowAddress: String(windowAddress || "").replace(/^0x/i, "").toLowerCase()
        }
        if (next.name)
            submit(next)
    }

    function moveWindowTo(windowAddress, workspace) {
        const address = String(windowAddress).replace(/^0x/i, "").toLowerCase()
        const name = workspace?.name || ""
        const destination = !workspace ? "empty"
            : workspace.address || (workspace.id > 0 ? String(workspace.id)
                : isSpecial(name) ? name : "name:" + name)
        if (!/^[a-f0-9]+$/.test(address) || /[\r\n\u0000]/.test(destination))
            return
        submit({ moveWindow: true, name: destination, windowAddress: address })
    }

    function submit(next) {
        if (request) {
            queuedRequest = next
            return
        }
        start(next)
    }

    function start(next) {
        request = next
        if (next.moveWindow) {
            const selector = "address:0x" + next.windowAddress
            if (next.name === "empty" && Hyprland.usingLua) {
                // Let Hyprland finish creating the empty workspace before focusing it.
                commands = [["hyprctl", "eval", "local window = hl.get_window(" + JSON.stringify(selector)
                    + "); if not window then return end"
                    + "; local result = hl.dispatch(hl.dsp.window.move({ window = window, workspace = 'empty', follow = false }))"
                    + "; if result.ok then hl.dispatch(hl.dsp.focus({ window = window })) end"]]
            } else {
                commands = [dispatch(["movetoworkspace", next.name + "," + selector],
                    "hl.dsp.window.move({ window = " + JSON.stringify(selector) + ", workspace = "
                        + JSON.stringify(next.name) + ", follow = true })")]
            }
            runNext()
        } else {
            query.exec(["hyprctl", "-j", "monitors"])
        }
    }

    function finish() {
        const next = queuedRequest
        queuedRequest = null
        request = null
        commands = []
        if (next)
            Qt.callLater(() => { if (!root.request) root.start(next) })
    }

    function specialOn(monitor) {
        const special = monitor?.specialWorkspace || monitor?.special_workspace
        if (!special || String(special.id) === "0")
            return ""
        if (!special.name)
            return Number(special.id) < 0 ? "special" : ""
        return isSpecial(special.name) ? special.name : "special:" + special.name
    }

    function dispatch(legacy, lua) {
        return Hyprland.usingLua ? ["hyprctl", "eval", "hl.dispatch(" + lua + ")"]
            : ["hyprctl", "dispatch"].concat(legacy)
    }

    function focusMonitor(name) {
        return dispatch(["focusmonitor", name], "hl.dsp.focus({ monitor = " + JSON.stringify(name) + " })")
    }

    function toggleSpecial(name) {
        const specialName = name.startsWith("special:") ? name.slice(8) : ""
        return dispatch(specialName ? ["togglespecialworkspace", specialName] : ["togglespecialworkspace"],
            "hl.dsp.workspace.toggle_special(" + (specialName ? JSON.stringify(specialName) : "") + ")")
    }

    function focusWindow(address) {
        if (!Hyprland.usingLua)
            return ["hyprctl", "dispatch", "focuswindow", "address:0x" + address]

        // Lua dispatchers can focus a window object. Resolve it by its exact address.
        const code = "local address = " + JSON.stringify(address)
            + "; for _, win in ipairs(hl.get_windows()) do "
            + "local value = win.address; "
            + "local hex = type(value) == 'number' and string.format('%x', value) "
            + "or tostring(value):lower():gsub('^0x', ''); "
            + "if hex == address then hl.dispatch(hl.dsp.focus({ window = win })); break end end"
        return ["hyprctl", "eval", code]
    }

    function plan(monitors) {
        const target = request
        const focused = monitors.find(monitor => monitor.focused)
        const fromHover = monitors.find(monitor => monitor.name === target.sourceMonitor)
        const source = target.useSelector || specialOn(fromHover) ? fromHover || focused : focused || fromHover
        const destination = monitors.find(monitor => monitor.name === target.destinationMonitor)
            || (isSpecial(target.name) ? monitors.find(monitor => specialOn(monitor) === target.name) : null)
            || source
        let focusedName = focused?.name || ""
        const plan = []

        function focus(monitor) {
            if (monitor && monitor.name !== focusedName) {
                plan.push(root.focusMonitor(monitor.name))
                focusedName = monitor.name
            }
        }

        if (isSpecial(target.name)) {
            focus(destination)
            if (specialOn(destination) !== target.name)
                plan.push(toggleSpecial(target.name))
        } else {
            const affected = [source]
            if (destination && destination.name !== source?.name)
                affected.push(destination)

            for (const monitor of affected) {
                const specialName = specialOn(monitor)
                if (specialName) {
                    focus(monitor)
                    plan.push(toggleSpecial(specialName))
                }
            }

            focus(destination)
            const workspace = target.useSelector || /^\d+$/.test(target.name) ? target.name : "name:" + target.name
            plan.push(dispatch(["workspace", workspace],
                "hl.dsp.focus({ workspace = " + JSON.stringify(workspace) + " })"))
        }
        if (/^[a-f0-9]+$/.test(target.windowAddress) && !/^0+$/.test(target.windowAddress))
            plan.push(focusWindow(target.windowAddress))

        commands = plan
        runNext()
    }

    function runNext() {
        if (commands.length === 0) {
            finish()
            return
        }

        const next = commands[0]
        commands = commands.slice(1)
        operation.exec(next)
    }

    Process {
        id: query
        stdout: StdioCollector { id: monitorInfo }

        onExited: (code, status) => {
            try {
                const monitors = code === 0 && status === 0 ? JSON.parse(monitorInfo.text) : null
                if (!Array.isArray(monitors))
                    throw Error("Monitor state is unavailable")
                root.plan(monitors)
            } catch (error) {
                console.warn("Workspace switch:", error)
                root.finish()
            }
        }
    }

    Process {
        id: operation
        stdout: StdioCollector { id: reply }
        stderr: StdioCollector { id: commandError }

        onExited: (code, status) => {
            const output = reply.text.trim()
            const failed = code !== 0 || status !== 0
                || (!Hyprland.usingLua && output !== "" && output !== "ok")
            if (failed) {
                console.warn("Workspace switch:", commandError.text.trim() || output || "Dispatch failed")
                root.finish()
            } else {
                Qt.callLater(root.runNext)
            }
        }
    }
}
