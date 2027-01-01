import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import "../../core"
import "../../ui"
import "../tray"

Item {
    id: root

    property bool open: false
    property real originX: width / 2
    readonly property real transitionProgress: panelTransition.progress
    readonly property bool modalInteraction: confirmationPopup.visible || bootNextAuthorizing
        || bootNextRestartConfirmationPending

    property var pendingCommand: null
    property int confirmationSeconds: 15
    property bool confirmationYesSelected: false

    property bool bootNextMode: false
    property var bootNextEntries: []
    property bool bootNextLoading: false
    property bool bootNextAuthorizing: false
    property bool bootNextRestartConfirmationPending: false
    property bool bootNextApplied: false
    property string bootNextSelectedId: ""
    property var bootNextPendingEntry: null
    property string bootNextVerifyOutput: ""
    property string bootNextError: ""
    property string bootNextStderr: ""
    property string bootNextOperation: ""
    property string bootNextScriptPath: Quickshell.shellDir + "/scripts/os/bootnext.sh"

    property bool selectionResetPending: false

    property bool commandMode: search.text.trim().startsWith(">")

    // "!" lists the current system tray apps.
    property bool trayMode: !commandMode && search.text.trim().startsWith("!")
    property SystemTrayItem trayMenuApp: null
    readonly property bool showingTrayMenu: !!trayMenuApp && trayMenuApp.hasMenu

    property string searchQuery: {
        const text = search.text.trim()

        return (root.commandMode || root.trayMode)
            ? text.slice(1).trim().toLowerCase()
            : text.toLowerCase()
    }

    // Keep the original DesktopEntry objects and their sort order. Building
    // the search strings once avoids sorting/normalizing every app per key.
    readonly property var applicationSearchIndex: {
        const applications = [
            ...DesktopEntries.applications.values
        ].filter(function(application) {
            return application.name && !application.noDisplay
        }).sort(function(left, right) {
            return left.name.localeCompare(right.name)
        })

        return applications.map(function(application) {
            return {
                entry: application,
                searchableText: [
                    application.name,
                    application.genericName,
                    application.comment,
                    application.id,
                    application.execString,
                    ...(application.keywords || []),
                    ...(application.categories || [])
                ].join(" ").toLowerCase()
            }
        })
    }

    function searchApplications(query) {
        const terms = query.length > 0 ? query.split(/\s+/) : []
        return applicationSearchIndex.filter(function(item) {
            return terms.every(function(term) {
                return item.searchableText.includes(term)
            })
        }).map(function(item) { return item.entry })
    }

    signal settingsRequested()
    signal windowRequested(string workspace, string address)

    // Apps that are running but never registered a StatusNotifierItem with the
    // shell (e.g. Discord, Sunshine) are detected by process name and listed as a fallback.
    // "key" matches a line printed by scripts/tray-apps ("key=processName").
    readonly property var processTrayApps: [
        { key: "discord", title: "Discord", fallbackIcon: "discord" },
        { key: "sunshine", title: "Sunshine", fallbackIcon: "sunshine" }
    ]
    property var runningTrayApps: ({})

    function refreshTrayApps() {
        if (!trayAppsProcess.running)
            trayAppsProcess.running = true
    }

    onTrayModeChanged: {
        if (trayMode) {
            refreshTrayApps()
            if (Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE"))
                Hyprland.refreshToplevels()
        }
    }

    Process {
        id: trayAppsProcess

        command: ["bash", Quickshell.shellDir + "/scripts/tray-apps"]

        stdout: StdioCollector {
            onStreamFinished: {
                const apps = {}
                for (const line of this.text.split("\n")) {
                    const index = line.indexOf("=")
                    if (index > 0)
                        apps[line.slice(0, index).trim()] = line.slice(index + 1).trim()
                }
                root.runningTrayApps = apps
            }
        }
    }

    Timer {
        interval: 3000
        repeat: true
        running: root.open && root.trayMode
        onTriggered: root.refreshTrayApps()
    }

    // Visible commands are listed first.
    // Set visible to false to keep a command hidden.
    property var commandEntries: [
        {
            id: "command-poweroff",
            kind: "command",
            name: "Poweroff",
            genericName: "Shut down the system",
            comment: "Power off Linux",
            icon: "system-shutdown",
            action: "poweroff",
            keywords: ["shutdown", "power", "off"]
        },
        {
            id: "command-restart",
            kind: "command",
            name: "Restart",
            genericName: "Restart the system",
            comment: "Reboot Linux",
            icon: "system-reboot",
            action: "restart",
            keywords: ["reboot", "restart"]
        },
        {
            id: "command-firmware",
            kind: "command",
            name: "Firmware Setup",
            genericName: "Reboot into firmware setup",
            comment: "Restart the system and enter UEFI/BIOS setup",
            icon: Qt.resolvedUrl("../../Icon/firmware.svg"),
            action: "custom",
            command: ["systemctl", "reboot", "--firmware-setup"],
            visible: true,
            keywords: ["firmware", "uefi", "bios", "reboot", "restart", "setup"]
        },
        {
            id: "command-next-boot",
            kind: "command",
            name: "Next Boot",
            genericName: "Choose an operating system for the next boot",
            comment: "Select an EFI boot entry and reboot",
            icon: Qt.resolvedUrl("../../Icon/bootnext.svg"),
            action: "bootnext",
            keywords: ["boot", "next", "efi", "uefi", "operating system", "os"]
        },
        {
            id: "command-logout",
            kind: "command",
            name: "Logout",
            genericName: "End the current session",
            comment: "Exit Hyprland",
            icon: "system-log-out",
            action: "logout",
            keywords: ["exit", "session", "logout"]
        },
        {
            id: "command-setting",
            kind: "command",
            name: "Settings",
            genericName: "System settings",
            comment: "Open the custom system settings interface",
            icon: "preferences-system",
            action: "settings",
            keywords: ["settings", "configuration", "preferences", "system"]
        },
        {
            id: "command-posi",
            kind: "command",
            name: "Posi",
            genericName: "Custom command",
            comment: "Hidden command entry",
            icon: "utilities-terminal",
            action: "custom",
            command: ["posi"],
            visible: false,
            keywords: ["posi"]
        }
    ]

    function toggle() {
        if (root.open)
            root.hide()
        else
            root.show()
    }

    function show() {
        if (!root.open && root.transitionProgress <= 0) {
            search.text = ""
            root.bootNextMode = false
            root.bootNextError = ""
            root.trayMenuApp = null
        }

        root.open = true
        root.focusSearch()
    }

    function hide() {
        appList.clearPointerSelection()
        root.open = false
        search.focus = false
    }

    onTransitionProgressChanged: {
        if (!open && transitionProgress <= 0) {
            bootNextMode = false
            trayMenuApp = null
        }
    }

    function focusSearch() {
        if (root.open)
            search.forceActiveFocus()
    }

    function queueSelectionReset() {
        selectionResetPending = true
        Qt.callLater(root.resetSelection)
    }

    function resetSelection() {
        if (!selectionResetPending)
            return
        selectionResetPending = false
        appList.clearPointerSelection()
        appList.cancelFlick()
        appList.forceLayout()
        const firstIndex = appList.count > 0 ? 0 : -1
        if (appList.currentIndex !== firstIndex)
            appList.currentIndex = firstIndex
        // A filtered list already at its beginning should not jump or reset
        // its view transitions just because another character was entered.
        if (appList.count > 0 && Math.abs(appList.contentY - appList.originY) > 0.5)
            appList.positionViewAtBeginning()
    }

    function moveSelection(direction) {
        root.resetSelection()
        if (appList.count <= 0 || root.showingTrayMenu)
            return

        selectionPointer.rememberPosition()
        const baseIndex = appList.effectiveIndex >= 0 ? appList.effectiveIndex : appList.currentIndex
        if (appList.moving)
            appList.cancelFlick()
        // Only a keyboard action is allowed to move the native highlight.
        // Rebase it on the hovered row before restoring the animated duration.
        if (appList.pointerMode && baseIndex >= 0) {
            appList.rebasingKeyboard = true
            appList.currentIndex = baseIndex
            appList.rebasingKeyboard = false
        }
        appList.clearPointerSelection()
        appList.currentIndex = baseIndex < 0
            ? (direction > 0 ? 0 : appList.count - 1)
            : (baseIndex + direction + appList.count) % appList.count

        // ListView animates the highlight and scrolls it into view.
    }

    function launchSelected() {
        root.resetSelection()
        if (appList.count <= 0 || root.showingTrayMenu)
            return

        if (appList.pointerMode && appList.effectiveIndex < 0)
            return
        const selectedIndex = appList.effectiveIndex >= 0
            ? appList.effectiveIndex
            : 0

        const entry = filteredEntries.values[selectedIndex]

        if (entry)
            root.activateEntry(entry)
    }

    function activateEntry(entry) {
        if (!entry)
            return

        if (entry.kind === "bootEntry") {
            root.requestConfirmation(entry)
            return
        }

        if (entry.kind === "command") {
            root.runCommand(entry)
            return
        }

        if (entry.kind === "tray") {
            if (entry.trayItem)
                root.activateTrayApp(entry.trayItem, entry.desktop)
            else
                root.activateProcessApp(entry)
            return
        }

        root.launchApplication(entry)
    }

    // ---- System tray (listed with "!" in the launcher) ----

    function trayIconSource(source) {
        const prefix = "image://icon/"
        if (!source.startsWith(prefix))
            return source

        const [name, path] = source.slice(prefix.length).split("?path=", 2)
        if (name.startsWith("/"))
            return "file://" + name
        if (Quickshell.hasThemeIcon(name))
            return source
        if (path)
            return "file:///" + path.replace(/^\/+|\/+$/g, "") + "/" + name.split("/").pop()
        return ""
    }

    function trayIdentityKeys(values) {
        const keys = []
        for (const value of values) {
            if (!value)
                continue
            const name = String(value).trim().toLowerCase()
                .replace(/^(?:appindicator|statusnotifieritem)[-_. ]+/, "")
            const base = name.replace(/\.desktop$/, "")
            const tail = (base.match(/^(?:org|com|net|io|dev)\..+\.([^.]+)$/) || [])[1]
            for (const part of [name, base, tail]) {
                if (!part)
                    continue
                const key = part.replace(/(?:[-_. ]+(?:status[-_. ]*icon|tray(?:[-_. ]*icon)?|indicator|symbolic)(?:[-_. ]+\d+)?)+$/, "")
                    .replace(/[^a-z0-9]/g, "")
                if (key && !/^(app|application|desktop|tray|indicator|status|service)$/.test(key) && !keys.includes(key))
                    keys.push(key)
            }
        }
        return keys
    }

    function trayDesktopEntry(app) {
        const direct = app.id ? DesktopEntries.byId(app.id) : null
        if (direct)
            return direct

        const entries = DesktopEntries.applications.values
        const keys = root.trayIdentityKeys([app.id, app.title, app.tooltipTitle])
        return entries.find(entry => root.trayIdentityKeys([entry.id, entry.startupClass, entry.name])
            .some(key => keys.includes(key))) || null
    }

    function trayDesktopIcon(entry) {
        const icon = entry?.icon || ""
        if (!icon)
            return ""
        return icon.startsWith("/") ? "file://" + icon : Quickshell.iconPath(icon, true)
    }

    function openTrayMenu(app) {
        if (root.open && app && app.hasMenu)
            root.trayMenuApp = app
    }

    function closeTrayMenu() {
        root.trayMenuApp = null
    }

    function openSelectedTrayMenu() {
        if (!root.trayMode || appList.effectiveIndex < 0 || root.showingTrayMenu)
            return

        const entry = filteredEntries.values[appList.effectiveIndex]

        if (entry && entry.kind === "tray")
            root.openTrayMenu(entry.trayItem)
    }

    function activateProcessApp(entry) {
        const desktop = entry.desktop
        const keys = root.trayIdentityKeys([entry.processName, entry.processKey, desktop?.id,
            desktop?.startupClass, desktop?.name])
        const windows = Hyprland.toplevels.values.filter(window => window.workspace?.name && window.address
            && window.lastIpcObject?.mapped !== false
            && root.trayIdentityKeys([window.wayland?.appId, window.lastIpcObject?.initialClass,
                window.lastIpcObject?.class]).some(key => keys.includes(key)))
        const window = windows.find(candidate => candidate.activated) || windows[0]

        root.hide()
        if (window)
            root.windowRequested(window.workspace.name, window.address)
        else if (entry.processKey === "sunshine")
            Qt.openUrlExternally("https://localhost:47990")
        else if (desktop)
            desktop.execute()
        else if (entry.processName)
            Quickshell.execDetached([entry.processName])
    }

    function activateTrayApp(app, desktop) {
        const keys = root.trayIdentityKeys([app.id, desktop?.id, desktop?.startupClass, desktop?.name,
            app.title, app.tooltipTitle])
        const windows = Hyprland.toplevels.values.filter(window => window.workspace?.name && window.address
            && window.lastIpcObject?.mapped !== false
            && root.trayIdentityKeys([window.wayland?.appId, window.lastIpcObject?.initialClass,
                window.lastIpcObject?.class]).some(key => keys.includes(key)))
        const window = windows.find(candidate => candidate.activated)
            || windows.reduce((recent, candidate) => {
                const order = candidate.lastIpcObject?.focusHistoryID
                const best = recent?.lastIpcObject?.focusHistoryID
                return !recent || (order >= 0 && (!(best >= 0) || order < best)) ? candidate : recent
            }, null)
        if (window) {
            root.hide()
            root.windowRequested(window.workspace.name, window.address)
        } else if (app.hasMenu && (app.onlyMenu || keys.includes("sunshine"))) {
            root.openTrayMenu(app)
        } else if (!app.onlyMenu) {
            root.hide()
            app.activate()
        }
    }

    function launchApplication(application) {
        if (!application)
            return

        root.hide()

        try {
            application.execute()
        } catch (error) {
            console.error(
                "Failed to launch application:",
                application.name,
                error
            )
        }
    }

    function requiresConfirmation(entry) {
        if (!entry)
            return false

        return entry.action === "poweroff"
            || entry.action === "restart"
            || entry.action === "logout"
            || entry.id === "command-firmware"
            || entry.kind === "bootEntry"
    }

    function confirmationTitle(entry) {
        if (!entry)
            return "Confirm action"

        if (entry.kind === "bootEntry") {
            if (
                root.bootNextApplied
                && root.bootNextSelectedId === String(entry.bootId || "").toUpperCase()
            ) {
                return "Restart now to boot into " + entry.name + "?"
            }

            return "Boot next to " + entry.name + "?"
        }

        if (entry.id === "command-firmware")
            return "Restart into firmware setup?"

        switch (entry.action) {
        case "poweroff":
            return "Shut down the system?"

        case "restart":
            return "Restart the system?"

        case "logout":
            return "Log out of the current session?"

        default:
            return "Confirm action"
        }
    }

    function confirmationDescription(entry) {
        if (entry && entry.kind === "bootEntry") {
            if (
                root.bootNextApplied
                && root.bootNextSelectedId === String(entry.bootId || "").toUpperCase()
            ) {
                return "BootNext is verified for this EFI entry. Confirm to restart now and boot into this operating system. Choosing No leaves it selected for your next reboot."
            }

            return "Authorize setting this EFI entry as BootNext. After authorization, BootNext will be verified and you will be asked to confirm the restart."
        }

        return "Are you sure you want to continue? This action may close your session or shut down the system."
    }

    function requestConfirmation(entry) {
        if (!entry)
            return

        confirmationTimer.stop()
        restartConfirmationDelay.stop()
        root.bootNextRestartConfirmationPending = false

        if (entry.kind === "bootEntry") {
            root.bootNextApplied = false
            root.bootNextSelectedId = ""
            root.bootNextPendingEntry = entry
        }

        root.pendingCommand = entry
        root.confirmationSeconds = 15
        root.confirmationYesSelected = false
        confirmationPopup.open()
        confirmationTimer.start()
    }

    function requestRestartConfirmation(entry) {
        if (!entry || !root.open)
            return

        root.bootNextAuthorizing = false
        root.bootNextMode = false
        root.bootNextError = ""
        root.pendingCommand = entry
        root.confirmationSeconds = 15
        root.confirmationYesSelected = false
        root.bootNextRestartConfirmationPending = true

        if (!confirmationPopup.visible)
            restartConfirmationDelay.restart()
    }

    function openRestartConfirmation() {
        if (
            !root.bootNextRestartConfirmationPending
            || !root.pendingCommand
            || !root.bootNextApplied
        ) {
            return
        }

        restartConfirmationDelay.stop()
        root.bootNextRestartConfirmationPending = false
        confirmationPopup.open()
        confirmationTimer.restart()
    }

    function showBootNextFailure(message) {
        root.bootNextAuthorizing = false
        root.bootNextRestartConfirmationPending = false
        restartConfirmationDelay.stop()
        root.bootNextOperation = ""
        root.bootNextApplied = false
        root.bootNextSelectedId = ""
        root.bootNextError = String(message || "Failed to set or verify the next boot entry.")
        root.bootNextMode = true
        root.bootNextLoading = false
        root.pendingCommand = null
        confirmationTimer.stop()
        if (confirmationPopup.visible)
            confirmationPopup.close()
        console.error("Next Boot failed:", root.bootNextError)
        Qt.callLater(function() {
            if (root.open)
                root.focusSearch()
        })
    }

    function requestBootNextMenu() {
        if (bootNextProcess.running || root.bootNextOperation)
            return

        root.bootNextMode = true
        root.bootNextEntries = []
        root.bootNextLoading = true
        root.bootNextError = ""
        root.bootNextStderr = ""
        root.bootNextOperation = "list"
        search.text = ""
        root.open = true

        bootNextProcess.exec([
            "bash",
            root.bootNextScriptPath,
            "list-ui"
        ])

        Qt.callLater(function() {
            if (root.open && root.bootNextMode)
                search.forceActiveFocus()
        })
    }

    function exitBootNextMenu() {
        root.bootNextMode = false
        root.bootNextLoading = false
        root.bootNextError = ""
        search.text = ">"
        root.focusSearch()
    }

    function bootEntryIconSource(label) {
        const normalizedLabel = String(label || "").toLowerCase()

        if (
            normalizedLabel.includes("windows boot manager")
            || normalizedLabel.includes("windows")
        ) {
            return Qt.resolvedUrl("../../Icon/windows.svg")
        }

        const linuxKeywords = [
            "linux",
            "grub",
            "nixos",
            "cachy",
            "arch",
            "ubuntu",
            "fedora",
            "debian",
            "opensuse",
            "open suse",
            "manjaro",
            "endeavour",
            "systemd-boot",
            "pop!_os",
            "elementary os",
            "mint"
        ]

        if (linuxKeywords.some(function(keyword) {
            return normalizedLabel.includes(keyword)
        })) {
            return Qt.resolvedUrl("../../Icon/linux.svg")
        }

        return root.missingIconSource
    }

    function handleBootNextOutput(output) {
        if (root.bootNextOperation === "set") {
            root.bootNextVerifyOutput = String(output || "")
            return
        }

        if (root.bootNextOperation !== "list")
            return

        const entries = []
        const lines = String(output || "").split(/\r?\n/)

        for (const line of lines) {
            if (!line.trim())
                continue

            const fields = line.split("\t")
            if (fields.length < 5 || !/^[0-9A-Fa-f]{4}$/.test(fields[0]))
                continue

            const bootId = fields[0].toUpperCase()
            const label = fields[1].trim() || ("Boot " + bootId)
            const partition = fields[2]
            const partUuid = fields[3]
            const status = fields.slice(4).join(" ").trim() || "-"
            const isCurrent = /\bcurrent\b/i.test(status)
            const details = status !== "-"
                ? status + " · Boot " + bootId + " · Partition " + partition
                : "Boot " + bootId + " · Partition " + partition

            entries.push({
                id: "boot-entry-" + bootId,
                kind: "bootEntry",
                name: label,
                genericName: details,
                comment: status === "-" ? "EFI boot entry" : status,
                icon: root.bootEntryIconSource(label),
                bootId: bootId,
                partition: partition,
                partUuid: partUuid,
                status: status,
                isCurrent: isCurrent,
                keywords: [bootId, partition, partUuid, status]
            })
        }

        root.bootNextEntries = entries
        root.bootNextLoading = false

        if (entries.length === 0 && !root.bootNextError)
            root.bootNextError = "No active EFI boot entries were found."
    }

    function handleBootNextExit(exitCode) {
        const operation = root.bootNextOperation

        if (operation === "list") {
            root.bootNextOperation = ""
            root.bootNextLoading = false

            if (exitCode !== 0) {
                root.bootNextError = root.bootNextStderr.length > 0
                    ? root.bootNextStderr
                    : "Failed to read EFI boot entries. Check the bootnext.sh script and required commands."
            } else if (root.bootNextEntries.length === 0 && !root.bootNextError) {
                root.bootNextError = "No active EFI boot entries were found."
            }

            return
        }

        if (operation === "set") {
            root.bootNextAuthorizing = false

            if (exitCode !== 0) {
                root.showBootNextFailure(
                    root.bootNextStderr.length > 0
                        ? root.bootNextStderr
                        : "Authorization was cancelled or efibootmgr failed. BootNext was not verified."
                )
                return
            }

            const match = /^BootNext:[\t ]*([0-9A-Fa-f]{4})/m.exec(
                root.bootNextVerifyOutput
            )
            const expectedId = String(
                root.bootNextPendingEntry ? root.bootNextPendingEntry.bootId : ""
            ).toUpperCase()

            if (!match || match[1].toUpperCase() !== expectedId) {
                root.showBootNextFailure(
                    "efibootmgr completed, but BootNext could not be verified for Boot" + expectedId + "."
                )
                return
            }

            root.bootNextOperation = ""
            root.bootNextApplied = true
            root.bootNextSelectedId = expectedId
            root.bootNextError = ""
            if (root.bootNextStderr)
                console.warn("Next Boot:", root.bootNextStderr)
            root.requestRestartConfirmation(root.bootNextPendingEntry)
            return
        }

        root.bootNextOperation = ""
    }

    function executeBootNext(entry) {
        if (bootNextProcess.running || root.bootNextOperation)
            return

        if (!entry || !/^[0-9A-F]{4}$/.test(String(entry.bootId || ""))) {
            root.showBootNextFailure("Invalid EFI boot entry selection.")
            return
        }

        root.bootNextPendingEntry = entry
        root.bootNextApplied = false
        root.bootNextSelectedId = ""
        root.bootNextAuthorizing = true
        root.bootNextOperation = "set"
        root.bootNextStderr = ""
        root.bootNextVerifyOutput = ""

        // The overlay releases input while authorization is active.
        bootNextProcess.exec([
            "bash",
            root.bootNextScriptPath,
            "authorize-ui",
            String(entry.bootId).toUpperCase()
        ])
    }

    function cancelConfirmation() {
        const entry = root.pendingCommand

        confirmationTimer.stop()
        restartConfirmationDelay.stop()
        root.bootNextRestartConfirmationPending = false
        root.pendingCommand = null

        if (confirmationPopup.visible)
            confirmationPopup.close()

        if (entry && entry.kind === "bootEntry") {
            root.bootNextAuthorizing = false
            root.hide()
        }
    }

    function confirmPendingCommand() {
        const entry = root.pendingCommand

        if (!entry)
            return

        confirmationTimer.stop()
        restartConfirmationDelay.stop()
        root.bootNextRestartConfirmationPending = false
        root.pendingCommand = null

        confirmationPopup.close()

        if (entry.kind === "bootEntry") {
            if (
                root.bootNextApplied
                && root.bootNextSelectedId === String(entry.bootId || "").toUpperCase()
            ) {
                root.restartWithBootNext(entry)
            } else {
                root.executeBootNext(entry)
            }
            return
        }

        root.executeCommand(entry)
    }

    function restartWithBootNext(entry) {
        const expectedId = String(entry ? entry.bootId : "").toUpperCase()

        if (
            !entry
            || !root.bootNextApplied
            || root.bootNextSelectedId !== expectedId
        ) {
            root.showBootNextFailure("Restart was blocked because BootNext has not been verified.")
            return
        }

        root.bootNextAuthorizing = false
        root.hide()

        Quickshell.execDetached([
            "systemctl",
            "reboot"
        ])
    }


    function runCommand(entry) {
       if (!entry)
           return

       if (entry.action === "settings") {
           root.settingsRequested()
           return
       }

       if (entry.action === "bootnext") {
           root.requestBootNextMenu()
           return
       }

       if (root.requiresConfirmation(entry)) {
           root.requestConfirmation(entry)
           return
       }

       root.executeCommand(entry)
    }

    function executeCommand(entry) {
       if (!entry)
           return

       root.hide()

       try {
           switch (entry.action) {
           case "poweroff":
               Quickshell.execDetached([
                   "systemctl",
                   "poweroff"
               ])
               break

           case "restart":
               Quickshell.execDetached([
                   "systemctl",
                   "reboot"
               ])
               break

           case "logout":
               Quickshell.execDetached([
                   "bash",
                   Quickshell.shellPath("scripts/os/logout.sh")
               ])
               break

           case "custom":
               if (
                   Array.isArray(entry.command)
                   && entry.command.length > 0
               ) {
                   Quickshell.execDetached(entry.command)
               } else {
                   console.warn(
                       "Custom command has no executable:",
                       entry.name
                   )
               }
               break

           default:
               console.warn(
                   "Unknown command action:",
                   entry.action
               )
               break
           }
       } catch (error) {
           console.error(
               "Failed to execute command:",
               entry.name,
               error
           )
       }
    }


    property url missingIconSource: Qt.resolvedUrl("../../Icon/triangle-alert.svg")

    function entryIconSource(entry) {
        if (!entry)
            return root.missingIconSource
    
        if (entry.kind === "command") {
            switch (entry.action) {
            case "poweroff":
                return Qt.resolvedUrl("../../Icon/power.svg")
    
            case "restart":
                return Qt.resolvedUrl("../../Icon/restart.svg")
    
            case "logout":
                return Qt.resolvedUrl("../../Icon/log-out.svg")
    
            case "settings":
                return Qt.resolvedUrl("../../Icon/settings.svg")
    
            default: {
                const commandIcon = String(entry.icon || "").trim()
    
                if (!commandIcon)
                    return root.missingIconSource
    
                if (
                    commandIcon.startsWith("file://")
                    || commandIcon.startsWith("image://")
                    || commandIcon.startsWith("qrc:/")
                ) {
                    return commandIcon
                }
    
                if (commandIcon.startsWith("/"))
                    return "file://" + commandIcon
    
                if (commandIcon.endsWith(".svg"))
                    return Qt.resolvedUrl("../../Icon/" + commandIcon)
    
                return Quickshell.iconPath(commandIcon)
            }
            }
        }
    
        const name = String(entry.icon || "").trim()
    
        if (!name)
            return root.missingIconSource
    
        if (
            name.startsWith("file://")
            || name.startsWith("image://")
            || name.startsWith("qrc:/")
        ) {
            return name
        }
    
        if (name.startsWith("/"))
            return "file://" + name
    
        return Quickshell.iconPath(name)
    }

    width: parent
        ? Math.min(600, Math.max(280, parent.width - 32))
        : 600

    implicitHeight: content.implicitHeight + 36
    height: implicitHeight

    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.bottom

    visible: root.open || root.transitionProgress > 0

    Shortcut {
        sequence: "Escape"
        context: Qt.WindowShortcut
        enabled: root.open && !confirmationPopup.visible

        onActivated: {
            if (root.bootNextMode)
                root.exitBootNextMenu()
            else if (root.showingTrayMenu)
                trayMenuView.back()
            else
                root.hide()
        }
    }

    Shortcut {
        sequence: "Left"
        context: Qt.ApplicationShortcut
        enabled: confirmationPopup.visible

        onActivated: root.confirmationYesSelected = false
    }

    Shortcut {
        sequence: "Right"
        context: Qt.ApplicationShortcut
        enabled: confirmationPopup.visible

        onActivated: root.confirmationYesSelected = true
    }

    Shortcut {
        sequence: "Tab"
        context: Qt.ApplicationShortcut
        enabled: confirmationPopup.visible

        onActivated: root.confirmationYesSelected = !root.confirmationYesSelected
    }

    Shortcut {
        sequence: "Return"
        context: Qt.ApplicationShortcut
        enabled: confirmationPopup.visible

        onActivated: {
            if (root.confirmationYesSelected)
                root.confirmPendingCommand()
            else
                root.cancelConfirmation()
        }
    }

    Shortcut {
        sequence: "Enter"
        context: Qt.ApplicationShortcut
        enabled: confirmationPopup.visible

        onActivated: {
            if (root.confirmationYesSelected)
                root.confirmPendingCommand()
            else
                root.cancelConfirmation()
        }
    }

    Shortcut {
        sequence: "Escape"
        context: Qt.ApplicationShortcut
        enabled: confirmationPopup.visible

        onActivated: root.cancelConfirmation()
    }

    Process {
        id: bootNextProcess

        command: []

        stdout: StdioCollector {
            onStreamFinished: root.handleBootNextOutput(this.text)
        }

        stderr: StdioCollector {
            onStreamFinished: root.bootNextStderr = this.text.trim()
        }

        onExited: function(exitCode, exitStatus) {
            root.handleBootNextExit(exitCode)
        }
    }

    Timer {
        id: confirmationTimer

        interval: 1000
        repeat: true

        onTriggered: {
            if (!root.pendingCommand) {
                stop()
                return
            }

            if (root.confirmationSeconds <= 1) {
                root.confirmationSeconds = 0
                stop()
                root.confirmPendingCommand()
                return
            }

            root.confirmationSeconds--
        }
    }

    Timer {
        id: restartConfirmationDelay
        interval: 200
        repeat: false

        onTriggered: root.openRestartConfirmation()
    }

    EdgePanelTransition {
        id: panelTransition
        open: root.open
        fromBottom: true
        originX: root.originX
        leftBleed: launcherPanelBackground.sideCurve
        rightBleed: launcherPanelBackground.sideCurve
        bottomBleed: launcherPanelBackground.edgeBleed

        Item {
            id: launcherPanelBackground

            anchors.fill: parent
            visible: !root.modalInteraction

            readonly property real sideCurve: 28
            readonly property real edgeBleed: 2

            Canvas {
                id: launcherBackgroundCanvas

                Connections {
                    target: Theme
                    function onSurfaceContainerChanged() { launcherBackgroundCanvas.requestPaint() }
                    function onGlassProgressChanged() { launcherBackgroundCanvas.requestPaint() }
                }

                x: -launcherPanelBackground.sideCurve
                y: 0
                width: root.width + launcherPanelBackground.sideCurve * 2
                height: root.height + launcherPanelBackground.edgeBleed
                antialiasing: true

                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()

                onPaint: {
                    const context = getContext("2d")
                    const left = launcherPanelBackground.sideCurve
                    const right = left + root.width
                    const bottom = height
                    const topRadius = 24
                    const bottomCurve = launcherPanelBackground.sideCurve

                    context.clearRect(0, 0, width, height)

                    // Extend the bottom corners outward to meet the screen edge.
                    context.beginPath()
                    context.moveTo(0, bottom)
                    context.quadraticCurveTo(
                        left, bottom,
                        left, bottom - bottomCurve
                    )

                    // Normal top-left and top-right rounded corners.
                    context.lineTo(left, topRadius)
                    context.quadraticCurveTo(left, 0, left + topRadius, 0)
                    context.lineTo(right - topRadius, 0)
                    context.quadraticCurveTo(right, 0, right, topRadius)

                    // Mirrored outward curve on the bottom-right corner.
                    context.lineTo(right, bottom - bottomCurve)
                    context.quadraticCurveTo(
                        right, bottom,
                        width, bottom
                    )
                    context.closePath()

                    context.fillStyle = Theme.panelPaint(context, height)
                    context.fill()
                }
            }
        }

        Column {
            id: content
            z: 1

            visible: !root.modalInteraction

            x: 18
            y: 18

            width: root.width - 36
            spacing: 12

            MaterialSearchField {
                id: search

                width: parent.width
                height: 52

                placeholderText: root.bootNextMode
                    ? "Select or search an operating system..."
                    : root.commandMode
                        ? "Search commands..."
                        : root.trayMode
                            ? "Search tray apps..."
                            : "Search applications..."

                font.pixelSize: 16

                onTextChanged: {
                    root.closeTrayMenu()

                    root.queueSelectionReset()
                }

                Keys.priority: Keys.BeforeItem

                Keys.onEscapePressed: {
                    if (root.bootNextMode)
                        root.exitBootNextMenu()
                    else if (root.showingTrayMenu)
                        trayMenuView.back()
                    else
                        root.hide()
                    event.accepted = true
                }

                Keys.onMenuPressed: {
                    root.openSelectedTrayMenu()
                    event.accepted = true
                }

                Keys.onDownPressed: {
                    root.moveSelection(1)
                    event.accepted = true
                }

                Keys.onUpPressed: {
                    root.moveSelection(-1)
                    event.accepted = true
                }

                Keys.onReturnPressed: {
                    root.launchSelected()
                    event.accepted = true
                }

                Keys.onEnterPressed: {
                    root.launchSelected()
                    event.accepted = true
                }
            }

            Text {
                width: parent.width
                visible: root.bootNextMode && root.bootNextError.length > 0
                text: root.bootNextError
                color: Theme.error
                font.pixelSize: 12
                wrapMode: Text.Wrap
            }

            Item {
                id: resultsPanel

                width: parent.width

                height: root.showingTrayMenu
                    ? 46 + trayMenuView.bodyHeight
                    : appList.count === 0
                    ? 42
                    : Math.min(appList.count, 6) * 58
                      + (Math.min(appList.count, 6) - 1)
                      * appList.spacing

                Behavior on height {
                    NumberAnimation {
                        duration: 240
                        easing.type: Easing.OutCubic
                    }
                }

                ScriptModel {
                    id: filteredEntries

                    objectProp: "id"

                    values: {
                        const query = root.searchQuery

                        if (root.bootNextMode) {
                            const entries = root.bootNextEntries

                            if (query.length === 0)
                                return entries

                            const terms = query.split(/\s+/)

                            return entries.filter(function(entry) {
                                const searchableText = [
                                    entry.name,
                                    entry.genericName,
                                    entry.comment,
                                    entry.bootId,
                                    entry.partition,
                                    entry.partUuid,
                                    entry.status,
                                    ...(entry.keywords || [])
                                ].join(" ").toLowerCase()

                                return terms.every(function(term) {
                                    return searchableText.includes(term)
                                })
                            })
                        }

                        if (root.trayMode) {
                            // ScriptModel keys rows by "id"; several tray items can share the
                            // same (or an empty) item.id, which made rows get merged/dropped.
                            const seenTrayIds = {}
                            const trayEntries = SystemTray.items.values.map(function(item) {
                                const baseId = item.id || item.title || item.tooltipTitle || "item"
                                const seen = seenTrayIds[baseId] || 0
                                seenTrayIds[baseId] = seen + 1
                                const uniqueId = "tray-" + baseId + (seen > 0 ? "#" + seen : "")
                                const desktop = root.trayDesktopEntry(item)
                                const name = item.title || item.tooltipTitle || item.id || "Tray app"
                                const original = root.trayIconSource(item.icon)

                                return {
                                    id: uniqueId,
                                    kind: "tray",
                                    name: name,
                                    genericName: item.tooltipTitle && item.tooltipTitle !== name
                                        ? item.tooltipTitle
                                        : (item.id || ""),
                                    comment: "",
                                    icon: root.trayDesktopIcon(desktop) || original,
                                    iconFallback: original,
                                    trayItem: item,
                                    desktop: desktop,
                                    keywords: [item.id, item.title, item.tooltipTitle,
                                        desktop ? desktop.name : ""]
                                }
                            })

                            // Fallback: apps that run but are missing from SystemTray
                            // (Discord, Sunshine) are listed by their process name.
                            for (const fallback of root.processTrayApps) {
                                const processName = root.runningTrayApps[fallback.key]
                                if (!processName)
                                    continue

                                const known = trayEntries.some(function(entry) {
                                    return root.trayIdentityKeys([entry.name, entry.genericName,
                                        entry.desktop ? entry.desktop.id : "",
                                        entry.desktop ? entry.desktop.name : "",
                                        ...(entry.keywords || [])])
                                        .some(key => key.includes(fallback.key))
                                })
                                if (known)
                                    continue

                                const desktop = root.trayDesktopEntry({
                                    id: processName, title: fallback.title, tooltipTitle: ""
                                })

                                trayEntries.push({
                                    id: "tray-process-" + fallback.key,
                                    kind: "tray",
                                    name: fallback.title,
                                    genericName: "Running in background",
                                    comment: "",
                                    icon: root.trayDesktopIcon(desktop)
                                        || Quickshell.iconPath(fallback.fallbackIcon, true),
                                    iconFallback: "",
                                    trayItem: null,
                                    processName: processName,
                                    processKey: fallback.key,
                                    desktop: desktop,
                                    keywords: [fallback.key, desktop ? desktop.name : ""]
                                })
                            }

                            if (query.length === 0)
                                return trayEntries

                            const terms = query.split(/\s+/)

                            return trayEntries.filter(function(entry) {
                                const searchableText = [
                                    entry.name,
                                    entry.genericName,
                                    ...(entry.keywords || [])
                                ].join(" ").toLowerCase()

                                return terms.every(function(term) {
                                    return searchableText.includes(term)
                                })
                            })
                        }

                        if (root.commandMode) {
                            const commands = root.commandEntries.filter(
                                function(entry) {
                                    return entry.visible !== false
                                }
                            )

                            if (query.length === 0)
                                return commands

                            const terms = query.split(/\s+/)

                            return commands.filter(function(entry) {
                                const searchableText = [
                                    entry.name,
                                    entry.genericName,
                                    entry.comment,
                                    entry.id,
                                    ...(entry.keywords || [])
                                ].join(" ").toLowerCase()

                                return terms.every(function(term) {
                                    return searchableText.includes(term)
                                })
                            })
                        }

                        return root.searchApplications(query)
                    }
                }

                ListView {
                    id: appList

                    anchors.fill: parent

                    model: filteredEntries

                    spacing: 6
                    clip: true

                    visible: !root.showingTrayMenu

                    boundsBehavior: Flickable.StopAtBounds

                    // Mouse selection is deliberately separate from currentIndex.
                    // Updating currentIndex while a wheel moves the list makes the
                    // native highlight scroll the viewport again (feedback loop).
                    property bool pointerMode: false
                    property bool rebasingKeyboard: false
                    property int pointerIndex: -1
                    property point pointerScenePosition: Qt.point(0, 0)
                    property real pointerTargetY: NaN
                    readonly property real pointerRowHeight: 58
                    readonly property bool pointerScrollActive: moving || scrollQuiet.running || selectionWheel.active
                    readonly property int effectiveIndex: pointerMode ? pointerIndex : currentIndex
                    readonly property bool pointerAllowed: root.open && appList.visible && count > 0 && !root.selectionResetPending
                        && root.transitionProgress >= 0.995

                    function clearPointerSelection() {
                        pointerSlide.stop()
                        scrollQuiet.stop()
                        pointerTargetY = NaN
                        pointerMode = false
                        pointerIndex = -1
                    }

                    // The space between delegates is part of the pointer hit
                    // band: choose the nearest row instead of flashing to -1.
                    function pointerRowAt(content) {
                        const exact = indexAt(content.x, content.y)
                        if (exact >= 0)
                            return exact
                        const halfGap = spacing / 2 + 0.5
                        const before = indexAt(content.x, content.y - halfGap)
                        const after = indexAt(content.x, content.y + halfGap)
                        if (before >= 0 && after >= 0) {
                            const previousRow = itemAtIndex(before)
                            const nextRow = itemAtIndex(after)
                            if (previousRow && nextRow)
                                return content.y - (previousRow.y + previousRow.height) <= nextRow.y - content.y
                                    ? before : after
                        }
                        // Do not extend the first/last hit band into blank space.
                        if (before >= 0 && before < count - 1)
                            return before
                        if (after > 0)
                            return after
                        // indexAt only sees instantiated, visible delegates.
                        // Fixed-height rows let us retain selection across a
                        // temporarily missing delegate during a layout pass.
                        const offset = content.y - originY
                        const stride = pointerRowHeight + spacing
                        const end = count * stride - spacing
                        if (count > 0 && offset >= 0 && offset < end
                                && content.x >= 0 && content.x < width)
                            return Math.min(count - 1, Math.floor((offset + spacing / 2) / stride))
                        return -1
                    }

                    function selectPointerAt(position, animate = true) {
                        if (!pointerAllowed)
                            return
                        const local = mapFromItem(null, position.x, position.y)
                        if (!contains(local))
                            return
                        pointerScenePosition = position
                        updatePointerRow(animate, true)
                    }

                    function updatePointerRow(animate = true, takePointer = false) {
                        if ((!pointerMode && !takePointer) || !pointerAllowed)
                            return
                        const local = mapFromItem(null, pointerScenePosition.x, pointerScenePosition.y)
                        if (!contains(local))
                            return
                        const content = contentItem.mapFromItem(null, pointerScenePosition.x, pointerScenePosition.y)
                        const nextIndex = pointerRowAt(content)
                        const row = nextIndex >= 0 ? itemAtIndex(nextIndex) : null
                        if (!row) {
                            // During kinetic scroll delegates may be recycled
                            // between layout passes. Keep the last real row for
                            // that frame rather than flashing its opacity.
                            if (nextIndex >= 0)
                                return
                            if (pointerMode) {
                                pointerIndex = -1
                                pointerTargetY = NaN
                                pointerSlide.stop()
                            }
                            return
                        }

                        const entering = !pointerMode
                        const targetY = row.y
                        const scrolling = pointerScrollActive || !animate
                        const targetChanged = entering || pointerIndex !== nextIndex
                            || !Number.isFinite(pointerTargetY) || Math.abs(pointerTargetY - targetY) > 0.5
                        // A running slow hover slide must be shortened once
                        // scrolling begins, even when its target is unchanged.
                        const shortenSlide = scrolling && pointerSlide.running && pointerSlide.duration > 70
                        if (!targetChanged && !shortenSlide)
                            return // Scroll updates never restart the same animation.

                        if (entering && highlightItem)
                            mouseHighlight.y = highlightItem.y
                        else if (entering || !Number.isFinite(pointerTargetY))
                            mouseHighlight.y = targetY
                        pointerIndex = nextIndex
                        pointerTargetY = targetY
                        pointerMode = true

                        pointerSlide.stop()
                        const distance = targetY - mouseHighlight.y
                        // At scroll speed, cap the visual lag to less than one
                        // row, then ease the remainder. Normal hover keeps the
                        // original 220 ms slide and keyboard is untouched.
                        const maxTravel = scrolling ? pointerRowHeight * 0.45 : height
                        if (Math.abs(distance) > maxTravel)
                            mouseHighlight.y = scrolling ? targetY - Math.sign(distance) * maxTravel : targetY
                        if (Math.abs(mouseHighlight.y - targetY) > 0.5) {
                            pointerSlide.duration = scrolling ? 70 : 220
                            pointerSlide.from = mouseHighlight.y
                            pointerSlide.to = targetY
                            pointerSlide.start()
                        } else {
                            mouseHighlight.y = targetY
                        }
                    }

                    function updateAfterScroll() {
                        updatePointerRow(false)
                    }

                    Timer {
                        id: scrollQuiet
                        interval: 90
                        onTriggered: if (appList.pointerMode && selectionPointer.hovered)
                            appList.updatePointerRow(false)
                    }

                    onContentYChanged: {
                        if (pointerMode && (selectionPointer.hovered || selectionWheel.active)) {
                            scrollQuiet.restart()
                            Qt.callLater(appList.updateAfterScroll)
                        }
                    }
                    onMovementEnded: {
                        if (pointerMode && (selectionPointer.hovered || selectionWheel.active))
                            Qt.callLater(appList.updateAfterScroll)
                    }
                    onPointerAllowedChanged: if (!pointerAllowed) clearPointerSelection()

                    keyNavigationEnabled: false
                    highlightFollowsCurrentItem: true
                    highlightMoveDuration: rebasingKeyboard ? 0 : 220
                    highlightMoveVelocity: -1
                    highlightResizeDuration: 180
                    highlightResizeVelocity: -1

                    HoverHandler {
                        id: selectionPointer
                        parent: appList
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        enabled: root.open && appList.visible
                        property bool positionKnown: false
                        property point lastScenePosition: Qt.point(0, 0)

                        function rememberPosition() {
                            if (hovered) {
                                lastScenePosition = point.scenePosition
                                positionKnown = true
                            }
                        }

                        onPointChanged: {
                            const position = point.scenePosition
                            const moved = positionKnown && (position.x !== lastScenePosition.x
                                || position.y !== lastScenePosition.y)
                            lastScenePosition = position
                            positionKnown = true
                            if (moved && hovered)
                                appList.selectPointerAt(position)
                        }
                    }

                    // Observe wheel/touchpad input even with a stationary cursor;
                    // let the ListView (or tray icon) handle the actual scroll.
                    WheelHandler {
                        id: selectionWheel
                        parent: appList
                        target: null
                        blocking: false
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        enabled: appList.pointerAllowed
                        onWheel: event => {
                            scrollQuiet.restart()
                            appList.selectPointerAt(point.scenePosition, false)
                            event.accepted = false
                        }
                    }

                    highlight: Rectangle {
                        opacity: appList.pointerMode ? 0 : 1
                        radius: 18
                        color: Theme.secondaryContainer
                    }

                    // One moving mouse highlight, independent of the native
                    // keyboard highlight. Delegates stay transparent; there
                    // is no competing per-row selection or auto-scroll.
                    property Rectangle pointerHighlight: Rectangle {
                        id: mouseHighlight
                        parent: appList.contentItem
                        z: 0
                        x: 0
                        width: appList.width
                        height: 58
                        radius: 18
                        color: Theme.secondaryContainer
                        opacity: appList.pointerMode && appList.pointerIndex >= 0 ? 1 : 0
                    }

                    property NumberAnimation pointerMovement: NumberAnimation {
                        id: pointerSlide
                        target: mouseHighlight
                        property: "y"
                        duration: 220
                        easing.type: Easing.OutCubic
                    }

                    onCountChanged: {
                        if (pointerIndex >= count)
                            pointerIndex = -1
                        if (pointerMode)
                            Qt.callLater(appList.updatePointerRow)
                        if (count === 0) {
                            currentIndex = -1
                        } else if (
                            currentIndex < 0
                            || currentIndex >= count
                        ) {
                            currentIndex = 0
                        }
                    }

                    delegate: Rectangle {
                        id: appDelegate

                        required property var modelData
                        required property int index
                        // Animate artwork/text only; row geometry and input
                        // hit targets remain aligned with the ListView.
                        property real resultOffset: 0

                        onModelDataChanged: {
                            appIcon.fallbackActive = false
                            appIcon.fallbackFailed = false
                        }

                        width: appList.width
                        height: 58

                        radius: 18

                        color: "transparent"

                        Row {
                            anchors.fill: parent

                            anchors.leftMargin: 12
                            anchors.rightMargin: 12

                            transform: Translate { y: appDelegate.resultOffset }
                            spacing: 12


                            Rectangle {
                                id: appIconFrame
                                width: 42
                                height: 42
                                radius: 14
                                anchors.verticalCenter: parent.verticalCenter
                                color: appList.effectiveIndex === appDelegate.index
                                    ? Theme.surfaceContainer : Theme.surfaceHigh
                                Behavior on color { ColorAnimation { duration: appList.pointerMode && appList.pointerScrollActive ? 70 : 160; easing.type: Easing.OutCubic } }

                                ThemedIcon {
                                    id: appIcon

                                    property bool fallbackActive: false
                                    property bool fallbackFailed: false

                                    width: 28
                                    height: 28
                                    anchors.centerIn: parent

                                    artwork: !root.visible ? "" : fallbackFailed
                                        ? root.missingIconSource
                                        : fallbackActive
                                            ? (appDelegate.modelData.iconFallback
                                                || root.missingIconSource)
                                            : root.entryIconSource(appDelegate.modelData)

                                    sourceSize.width: 34
                                    sourceSize.height: 34
                                    fillMode: Image.PreserveAspectFit

                                    // Quickshell's theme icon provider returns QPixmap.
                                    asynchronous: false
                                    cache: true

                                    onStatusChanged: {
                                        if (status !== Image.Error)
                                            return

                                        if (!fallbackActive)
                                            fallbackActive = true
                                        else
                                            fallbackFailed = true
                                    }
                                }
                            }


                            Column {
                                width: parent.width - appIconFrame.width - 12

                                anchors.verticalCenter: parent.verticalCenter

                                spacing: 3

                                Text {
                                    width: parent.width

                                    text: appDelegate.modelData.name

                                    color: appList.effectiveIndex === appDelegate.index ? Theme.secondaryContainerText : Theme.surfaceText
                                    Behavior on color { ColorAnimation { duration: appList.pointerMode && appList.pointerScrollActive ? 70 : 150; easing.type: Easing.OutCubic } }
                                    font.pixelSize: 15
                                    font.weight: Font.Medium

                                    elide: Text.ElideRight
                                }

                                Text {
                                    width: parent.width

                                    text: appDelegate.modelData.genericName
                                        || appDelegate.modelData.comment
                                        || appDelegate.modelData.id

                                    color: appDelegate.modelData.isCurrent
                                        ? Theme.primary
                                        : appList.effectiveIndex === appDelegate.index
                                            ? Theme.secondaryContainerText : Theme.surfaceVariantText
                                    Behavior on color { ColorAnimation { duration: appList.pointerMode && appList.pointerScrollActive ? 70 : 150; easing.type: Easing.OutCubic } }
                                    font.pixelSize: 12

                                    elide: Text.ElideRight
                                }
                            }
                        }

                        MouseArea {
                            id: mouseArea

                            anchors.fill: parent

                            hoverEnabled: true
                            scrollGestureEnabled: false
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                            // An outgoing row can remain visible briefly, but
                            // it must never activate a removed search result.
                            enabled: appDelegate.index >= 0 && appDelegate.index < appList.count

                            onClicked: mouse => {
                                root.selectionResetPending = false
                                appList.currentIndex = appDelegate.index

                                const entry = appDelegate.modelData
                                const isTray = entry.kind === "tray"

                                if (isTray && mouse.button === Qt.RightButton)
                                    root.openTrayMenu(entry.trayItem)
                                else if (isTray && mouse.button === Qt.MiddleButton)
                                    entry.trayItem?.secondaryActivate()
                                else if (mouse.button === Qt.LeftButton)
                                    root.activateEntry(entry)
                            }

                            onWheel: wheel => {
                                const entry = appDelegate.modelData

                                if (entry.kind !== "tray" || !entry.trayItem) {
                                    wheel.accepted = false
                                    return
                                }

                                const delta = wheel.angleDelta.x || wheel.angleDelta.y ? wheel.angleDelta : wheel.pixelDelta
                                const horizontal = Math.abs(delta.x) > Math.abs(delta.y)
                                const amount = horizontal ? delta.x : delta.y

                                if (amount)
                                    entry.trayItem.scroll(amount, horizontal)
                            }
                        }
                    }

                    populate: Transition {
                        ParallelAnimation {
                            NumberAnimation {
                                property: "opacity"
                                from: 0
                                to: 1
                                duration: 190
                                easing.type: Easing.OutCubic
                            }
                            NumberAnimation {
                                property: "resultOffset"
                                from: 5
                                to: 0
                                duration: 230
                                easing.type: Easing.OutCubic
                            }
                        }
                    }

                    add: Transition {
                        ParallelAnimation {
                            NumberAnimation {
                                property: "opacity"
                                from: 0
                                to: 1
                                duration: 180
                                easing.type: Easing.OutCubic
                            }
                            NumberAnimation {
                                property: "resultOffset"
                                from: 5
                                to: 0
                                duration: 230
                                easing.type: Easing.OutCubic
                            }
                        }
                    }

                    remove: Transition {
                        NumberAnimation {
                            property: "opacity"
                            to: 0
                            duration: 100
                            easing.type: Easing.OutCubic
                        }
                    }

                    move: Transition {
                        NumberAnimation {
                            property: "y"
                            duration: 240
                            easing.type: Easing.OutCubic
                        }
                    }

                    displaced: Transition {
                        NumberAnimation {
                            property: "y"
                            duration: 240
                            easing.type: Easing.OutCubic
                        }
                    }

                    Component.onCompleted: {
                        currentIndex = count > 0 ? 0 : -1
                    }
                }

                Text {
                    anchors.fill: parent

                    // Fade the empty state instead of switching it abruptly
                    // while the last result is still leaving the viewport.
                    visible: !root.showingTrayMenu && opacity > 0
                    opacity: appList.count === 0 && !root.showingTrayMenu ? 1 : 0
                    Behavior on opacity {
                        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                    }

                    text: root.bootNextMode
                        ? (root.bootNextLoading
                            ? "Loading EFI boot entries..."
                            : root.bootNextError || "No EFI boot entries found")
                        : root.commandMode
                            ? (root.searchQuery.length > 0
                                ? "No commands found"
                                : "No commands available")
                            : root.trayMode
                                ? (root.searchQuery.length > 0
                                    ? "No tray apps found"
                                    : "No tray apps")
                            : (root.searchQuery.length > 0
                                ? "No applications found"
                                : "No desktop applications available")

                    color: Theme.surfaceVariantText
                    font.pixelSize: 14

                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }

                Column {
                    anchors.fill: parent
                    visible: root.showingTrayMenu
                    spacing: 6

                    Item {
                        width: parent.width
                        height: 40

                        MaterialIconButton {
                            id: trayMenuBack

                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            glyph: "back"
                            label: "Back"
                            onClicked: trayMenuView.back()
                        }

                        PanelLabel {
                            anchors.left: trayMenuBack.right
                            anchors.leftMargin: 8
                            anchors.right: trayMenuClose.left
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            text: trayMenuView.heading
                            font.pixelSize: 18
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                        }

                        MaterialIconButton {
                            id: trayMenuClose

                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            glyph: "close"
                            label: "Close menu"
                            onClicked: root.hide()
                        }
                    }

                    TrayMenu {
                        id: trayMenuView

                        width: parent.width
                        height: parent.height - 46
                        app: root.showingTrayMenu ? root.trayMenuApp : null
                        onBackRequested: root.closeTrayMenu()
                        onActionTaken: root.hide()
                    }
                }
            }
        }
    }

    Popup {
        id: confirmationPopup

        parent: Overlay.overlay

        width: 440
        height: 250

        x: Math.round((parent.width - width) / 2)
        y: Math.round((parent.height - height) / 2)

        padding: 24

        modal: true
        focus: true

        closePolicy: Popup.NoAutoClose

        enter: Transition {
            NumberAnimation {
                property: "opacity"
                from: 0
                to: 1
                duration: 180
                easing.type: Easing.OutCubic
            }
        }

        exit: Transition {
            NumberAnimation {
                property: "opacity"
                from: 1
                to: 0
                duration: 150
                easing.type: Easing.InCubic
            }
        }

        onOpened: {
            Qt.callLater(function() {
                if (confirmationPopup.visible)
                    confirmationContent.forceActiveFocus()
            })
        }

        Overlay.modal: Rectangle {
            color: Theme.scrim
        }

        background: Rectangle {
            radius: 22
            color: Theme.surfaceContainer

        }

        onClosed: {
            if (root.bootNextRestartConfirmationPending) {
                root.openRestartConfirmation()
                return
            }

            confirmationTimer.stop()

            if (root.open && !root.bootNextAuthorizing) {
                Qt.callLater(function() {
                    if (root.open && !confirmationPopup.visible && !root.bootNextAuthorizing)
                        root.focusSearch()
                })
            }
        }

        contentItem: Column {
            id: confirmationContent

            width: 392
            spacing: 12
            focus: true
            Keys.priority: Keys.BeforeItem

            Keys.onPressed: function(event) {
                if (!confirmationPopup.visible)
                    return

                switch (event.key) {
                case Qt.Key_Left:
                case Qt.Key_Up:
                    root.confirmationYesSelected = false
                    event.accepted = true
                    break

                case Qt.Key_Right:
                case Qt.Key_Down:
                    root.confirmationYesSelected = true
                    event.accepted = true
                    break

                case Qt.Key_Tab:
                    root.confirmationYesSelected = !root.confirmationYesSelected
                    event.accepted = true
                    break

                case Qt.Key_Return:
                case Qt.Key_Enter:
                    if (root.confirmationYesSelected)
                        root.confirmPendingCommand()
                    else
                        root.cancelConfirmation()
                    event.accepted = true
                    break

                case Qt.Key_Escape:
                    root.cancelConfirmation()
                    event.accepted = true
                    break
                }
            }

            Text {
                width: parent.width

                text: root.confirmationTitle(
                    root.pendingCommand
                )

                color: Theme.surfaceText
                font.pixelSize: 21
                font.weight: Font.DemiBold

                wrapMode: Text.Wrap
            }

            Text {
                width: parent.width

                text: root.confirmationDescription(root.pendingCommand)

                color: Theme.surfaceVariantText
                font.pixelSize: 13

                wrapMode: Text.Wrap
            }

            Text {
                width: parent.width

                text: "Automatically confirming in "
                    + root.confirmationSeconds
                    + " seconds"

                color: Theme.primary
                font.pixelSize: 13
            }

            Item {
                width: 1
                height: 4
            }

            Row {
                width: parent.width
                spacing: 12

                Button {
                    id: noButton

                    width: (parent.width - parent.spacing) / 2
                    height: 44

                    text: "No"
                    focusPolicy: Qt.StrongFocus

                    onClicked: {
                        root.cancelConfirmation()
                    }

                    background: Rectangle {
                        radius: 12

                        color: noButton.down
                            ? Theme.surfaceHighest
                            : !root.confirmationYesSelected
                                ? Theme.secondaryContainer
                                : Theme.surfaceHigh

                        border.width: 1
                        border.color: !root.confirmationYesSelected
                            ? Theme.primary
                            : Theme.outlineVariant
                    }

                    contentItem: Text {
                        text: noButton.text

                        color: Theme.surfaceText
                        font.pixelSize: 14
                        font.weight: Font.Medium

                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }

                Button {
                    id: yesButton

                    width: (parent.width - parent.spacing) / 2
                    height: 44

                    text: "Yes"
                    focusPolicy: Qt.StrongFocus

                    onClicked: {
                        root.confirmPendingCommand()
                    }

                    background: Rectangle {
                        radius: 12

                        color: yesButton.down
                            ? Theme.primaryContainer
                            : root.confirmationYesSelected
                                ? Theme.primaryContainer
                                : Theme.surfaceHigh

                        border.width: root.confirmationYesSelected ? 1 : 0
                        border.color: Theme.primary
                    }

                    contentItem: Text {
                        text: yesButton.text

                        color: root.confirmationYesSelected
                            ? Theme.primaryContainerText
                            : Theme.surfaceVariantText
                        font.pixelSize: 14
                        font.weight: Font.DemiBold

                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }
        }
    }


}
