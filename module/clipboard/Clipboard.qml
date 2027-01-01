import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import "../../core"
import "../../ui"

Item {
    id: root

    property bool open: false
    property real originX: width / 2
    readonly property real transitionProgress: panelTransition.progress
    property bool showActions: false
    property string helperPath: Quickshell.shellPath("scripts/clipboard-helper")
    property var historyEntries: []
    property var imagePaths: ({})
    property var activeEntry: null
    readonly property string activeEntryLabel: !activeEntry ? ""
        : activeEntry.isImage ? "Image · ID " + activeEntry.id : activeEntry.preview
    property int actionIndex: 0
    property bool pointerSelectionActive: false
    property bool confirmingDelete: false
    property bool deleteYesSelected: false
    property string pendingAction: ""
    property bool closeAfterAction: false
    property string actionReturnText: ""
    property bool suppressSearchChanges: false
    property bool resumeSearchOnReopen: false

    property int requestSequence: 0
    property int latestRequestId: 0
    property var activeRequest: null
    property var queuedRequest: null
    property bool hasQueuedRequest: false
    property bool isLoadingMore: false
    property bool showMoreAvailable: false
    property string lastInputMode: "history"

    property bool selectionResetPending: false

    property bool commandMode: search.text.trim().startsWith(">")
    property bool pinMode: search.text.trim().startsWith("!")
    property string searchQuery: {
        const value = search.text.trim()
        return value.startsWith(">")
            ? value.slice(1).trim().toLowerCase()
            : ""
    }

    property var commandEntries: [
        {
            id: "delete-range-10",
            kind: "command",
            name: "Delete last 10",
            genericName: "Delete the 10 most recent clipboard entries",
            comment: "Delete clipboard entries",
            action: "delete-range",
            count: 10,
            icon: Qt.resolvedUrl("../../Icon/trash.svg"),
            keywords: ["delete", "remove", "10", "last", "recent"]
        },
        {
            id: "delete-range-20",
            kind: "command",
            name: "Delete last 20",
            genericName: "Delete the 20 most recent clipboard entries",
            comment: "Delete clipboard entries",
            action: "delete-range",
            count: 20,
            icon: Qt.resolvedUrl("../../Icon/trash.svg"),
            keywords: ["delete", "remove", "20", "last", "recent"]
        },
        {
            id: "delete-range-30",
            kind: "command",
            name: "Delete last 30",
            genericName: "Delete the 30 most recent clipboard entries",
            comment: "Delete clipboard entries",
            action: "delete-range",
            count: 30,
            icon: Qt.resolvedUrl("../../Icon/trash.svg"),
            keywords: ["delete", "remove", "30", "last", "recent"]
        },
        {
            id: "delete-range-50",
            kind: "command",
            name: "Delete last 50",
            genericName: "Delete the 50 most recent clipboard entries",
            comment: "Delete clipboard entries",
            action: "delete-range",
            count: 50,
            icon: Qt.resolvedUrl("../../Icon/trash.svg"),
            keywords: ["delete", "remove", "50", "last", "recent"]
        },
        {
            id: "delete-range-all",
            kind: "command",
            name: "Delete all",
            genericName: "Delete all clipboard entries and pins",
            comment: "Clear clipboard history",
            action: "delete-range",
            count: "all",
            icon: Qt.resolvedUrl("../../Icon/trash.svg"),
            keywords: ["delete", "remove", "all", "clear", "wipe"]
        }
    ]

    property var actionEntries: [
        {
            id: "paste",
            name: "Paste",
            genericName: "Copy this entry to the system clipboard",
            action: "sel",
            icon: Qt.resolvedUrl("../../Icon/clipboard-pen.svg")
        },
        {
            id: "pin",
            name: "Pin",
            genericName: "Keep this entry in the pinned list",
            action: "pin",
            icon: Qt.resolvedUrl("../../Icon/pin.svg")
        },
        {
            id: "delete",
            name: "Delete",
            genericName: "Remove this entry from clipboard history",
            action: "del",
            icon: Qt.resolvedUrl("../../Icon/trash.svg")
        }
    ]

    property url missingIconSource: Qt.resolvedUrl("../../Icon/triangle-alert.svg")

    property var filteredEntries: {
        if (root.commandMode) {
            const commands = root.commandEntries
            const query = root.searchQuery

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

        return root.historyEntries
    }

    property var displayEntries: {
        const entries = root.filteredEntries.slice()

        if (
            !root.commandMode
            && !root.pinMode
            && search.text.trim().length === 0
            && root.showMoreAvailable
        ) {
            entries.push(root.createShowMoreEntry())
        }

        return entries
    }

    function serializeEntry(entry) {
        const serializableEntry = Object.assign({}, entry)

        if (serializableEntry.icon !== undefined)
            serializableEntry.icon = String(serializableEntry.icon)

        return JSON.stringify(serializableEntry)
    }

    function appendDisplayEntry(entry) {
        displayModel.append({
            entryKind: String(entry.kind || "history"),
            payload: root.serializeEntry(entry)
        })
    }

    function createShowMoreEntry() {
        return {
            id: "clipboard-show-more",
            kind: "show-more",
            name: "Show more",
            genericName: "Load older clipboard entries",
            icon: Qt.resolvedUrl("../../Icon/more.svg")
        }
    }

    function shouldShowMoreEntry() {
        return !root.commandMode
            && !root.pinMode
            && search.text.trim().length === 0
            && root.showMoreAvailable
    }

    function rebuildDisplayModel() {
        displayModel.clear()

        let entries = []

        if (search.text.trim().startsWith(">")) {
            const query = search.text.trim().slice(1).trim().toLowerCase()
            const terms = query.length > 0 ? query.split(/\s+/) : []

            entries = root.commandEntries.filter(function(entry) {
                if (terms.length === 0)
                    return true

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
        } else {
            entries = root.historyEntries.slice()

            if (root.shouldShowMoreEntry())
                entries.push(root.createShowMoreEntry())
        }

        for (let index = 0; index < entries.length; index++)
            root.appendDisplayEntry(entries[index])
    }

    function removeTrailingShowMoreEntry() {
        if (
            displayModel.count > 0
            && displayModel.get(displayModel.count - 1).entryKind === "show-more"
        ) {
            displayModel.remove(displayModel.count - 1)
        }
    }

    function appendHistoryMoreEntries(entries) {
        const lastIndex = displayModel.count - 1
        const hasMarker = lastIndex >= 0 && displayModel.get(lastIndex).entryKind === "show-more"
        let startIndex = 0

        // Reuse the marker's row so the selection and viewport keep their position.
        if (hasMarker && entries.length > 0) {
            displayModel.set(lastIndex, {
                entryKind: "history",
                payload: root.serializeEntry(entries[0])
            })
            startIndex = 1
        } else if (hasMarker) {
            if (!root.shouldShowMoreEntry())
                root.removeTrailingShowMoreEntry()
            return
        }

        for (let index = startIndex; index < entries.length; index++)
            root.appendDisplayEntry(entries[index])

        if (root.shouldShowMoreEntry())
            root.appendDisplayEntry(root.createShowMoreEntry())
    }

    function displayEntryAt(index) {
        if (index < 0 || index >= displayModel.count)
            return null

        try {
            return JSON.parse(displayModel.get(index).payload)
        } catch (error) {
            console.error("Failed to decode clipboard display entry:", error)
            return null
        }
    }

    function currentInputMode() {
        if (root.commandMode)
            return "command"
        if (root.pinMode)
            return "pin"
        return search.text.trim().length === 0 ? "history" : "search"
    }

    function toggle() {
        if (root.open)
            root.hide()
        else
            root.show()
    }

    function show() {
        if (root.transitionProgress > 0) {
            if (!root.open) {
                root.actionIndex = 0
                root.pointerSelectionActive = false
                root.confirmingDelete = false
            }
            root.open = true
            if (root.resumeSearchOnReopen)
                searchTimer.restart()
            root.resumeSearchOnReopen = false
            root.focusSearch()
            return
        }

        searchTimer.stop()
        root.resumeSearchOnReopen = false
        root.showActions = false
        root.activeEntry = null
        root.actionIndex = 0
        root.pointerSelectionActive = false
        root.confirmingDelete = false
        root.historyEntries = []
        root.imagePaths = ({})
        root.showMoreAvailable = false
        root.isLoadingMore = false
        root.lastInputMode = "history"
        displayModel.clear()

        root.invalidatePendingRequests()

        root.suppressSearchChanges = true
        search.text = ""
        root.suppressSearchChanges = false
        root.open = true
        root.requestInitialHistory()
        root.focusSearch()
    }

    function hide() {
        root.resumeSearchOnReopen = searchTimer.running
        searchTimer.stop()
        root.open = false
        search.focus = false
    }

    onTransitionProgressChanged: {
        if (!open && transitionProgress <= 0) {
            resumeSearchOnReopen = false
            showActions = false
            activeEntry = null
            confirmingDelete = false
        }
    }

    function focusSearch() {
        if (root.open)
            search.forceActiveFocus()
    }

    function invalidatePendingRequests() {
        root.requestSequence += 1
        root.latestRequestId = root.requestSequence
        root.queuedRequest = null
        root.hasQueuedRequest = false
        root.isLoadingMore = false
    }

    function requestList(args, mode) {
        root.requestSequence += 1

        const request = {
            id: root.requestSequence,
            args: args,
            mode: mode
        }

        root.latestRequestId = request.id

        if (listProcess.running || indexProcess.running) {
            root.queuedRequest = request
            root.hasQueuedRequest = true
            return
        }

        root.startListRequest(request)
    }

    function startListRequest(request) {
        root.activeRequest = request
        listProcess.command = ["bash", root.helperPath].concat(request.args)
        listProcess.running = true
    }

    function requestInitialHistory() {
        root.showMoreAvailable = false
        root.requestList(["list", "page"], "history-initial")
    }

    function loadMore() {
        if (!root.shouldShowMoreEntry() || root.isLoadingMore || root.historyEntries.length === 0)
            return

        const oldestId = root.historyEntries[root.historyEntries.length - 1].id
        root.isLoadingMore = true
        root.requestList(["list", "page", oldestId], "history-more")
    }

    function runSearch() {
        if (!root.open || root.showActions || root.commandMode)
            return

        const value = search.text.trim()

        if (root.pinMode) {
            root.historyEntries = []
            root.imagePaths = ({})
            displayModel.clear()
            root.showMoreAvailable = false
            root.requestList(["list", "pin", "all"], "pins")
            return
        }

        if (value.length === 0) {
            root.historyEntries = []
            root.imagePaths = ({})
            displayModel.clear()
            root.requestInitialHistory()
            return
        }

        root.historyEntries = []
        root.imagePaths = ({})
        root.showMoreAvailable = false
        displayModel.clear()

        const imageTypeQuery = /^type\s+img$/i.test(value)
        const textTypeQuery = /^type\s+text$/i.test(value)

        if (imageTypeQuery) {
            root.requestList(["search", "type", "img"], "search")
        } else if (textTypeQuery) {
            root.requestList(["search", "type", "text"], "search")
        } else {
            root.requestList(["search", value], "search")
        }
    }

    function parseListOutput(output) {
        const request = root.activeRequest

        if (!request || request.id !== root.latestRequestId)
            return

        const parsedEntries = []
        const lines = output.split(/\r?\n/)
        const rowPattern = /^\s*(\d+)\s*\|\s*(.*?)\s*\|\s*(img|text)\s*$/i

        for (let lineIndex = 0; lineIndex < lines.length; lineIndex++) {
            const match = rowPattern.exec(lines[lineIndex])

            if (!match)
                continue

            const entryId = String(match[1]).trim()
            const preview = String(match[2] || "").trim()
            const entryType = String(match[3] || "text").trim().toLowerCase()
            const isImage = entryType === "img"

            parsedEntries.push({
                id: entryId,
                kind: "history",
                type: entryType,
                preview: preview,
                isImage: isImage,
                name: isImage ? "Image" : (preview || "Empty clipboard item"),
                genericName: "ID " + entryId + " · " + (isImage ? "Image" : "Text"),
                comment: isImage ? "Image clipboard item" : "Clipboard text"
            })
        }

        // Keep the newest clipboard entries at the top for every list mode.
        parsedEntries.sort(function(left, right) {
            return Number(right.id) - Number(left.id)
        })

        const paginated = request.mode === "history-initial" || request.mode === "history-more"
        root.showMoreAvailable = paginated && lines.includes("HasMore: yes")

        if (request.mode === "history-more") {
            root.historyEntries = root.historyEntries.concat(parsedEntries)
            root.appendHistoryMoreEntries(parsedEntries)
            return
        }

        root.historyEntries = parsedEntries
        root.rebuildDisplayModel()
        if (!root.commandMode && !root.showActions)
            root.queueSelectionReset()
    }

    function parseImageIndex(output) {
        if (!root.activeRequest)
            return

        // Merge the index produced by the active helper process even if a newer request is queued.
        const nextPaths = Object.assign({}, root.imagePaths)
        const lines = output.split(/\r?\n/)
        const linePattern = /^id\s+(\d+)\s+"(.*)"$/

        for (let index = 0; index < lines.length; index++) {
            const match = linePattern.exec(lines[index].trim())

            if (!match)
                continue

            const entryId = String(match[1])
            const imagePath = String(match[2]).replace(/\\(["\\])/g, "$1")

            if (imagePath.length > 0)
                nextPaths[entryId] = imagePath
        }

        root.imagePaths = nextPaths
    }

    function finishListRequest() {
        if (root.activeRequest && root.activeRequest.mode === "history-more")
            root.isLoadingMore = false

        root.activeRequest = null

        if (root.hasQueuedRequest && root.queuedRequest) {
            const nextRequest = root.queuedRequest
            root.queuedRequest = null
            root.hasQueuedRequest = false
            root.startListRequest(nextRequest)
        }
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
        appList.currentIndex = appList.count > 0 ? 0 : -1
        if (appList.count > 0)
            appList.positionViewAtBeginning()
    }

    function moveSelection(direction) {
        root.resetSelection()
        if (root.confirmingDelete) {
            root.deleteYesSelected = direction > 0
            return
        }

        if (root.showActions) {
            const count = root.actionEntries.length

            if (count <= 0)
                return

            root.actionIndex = (root.actionIndex + direction + count) % count
            return
        }

        if (appList.count <= 0)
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
        if (root.confirmingDelete) {
            root.resolveDeleteConfirmation(root.deleteYesSelected)
            return
        }

        if (root.showActions) {
            root.runSelectedAction()
            return
        }

        if (appList.count <= 0)
            return

        if (appList.pointerMode && appList.effectiveIndex < 0)
            return
        const selectedIndex = appList.effectiveIndex >= 0
            ? appList.effectiveIndex
            : 0

        const entry = root.displayEntryAt(selectedIndex)

        if (entry)
            root.activateEntry(entry)
    }

    function activateEntry(entry) {
        if (!entry)
            return

        if (entry.kind === "show-more") {
            root.loadMore()
            return
        }

        if (entry.kind === "command") {
            root.runCommand(entry)
            return
        }

        root.activeEntry = entry
        root.actionIndex = 0
        root.pointerSelectionActive = false
        root.actionReturnText = search.text
        root.showActions = true
        search.text = ""
        Qt.callLater(function() {
            root.focusSearch()
        })
    }

    function runSelectedAction() {
        if (
            !root.activeEntry
            || root.actionIndex < 0
            || root.actionIndex >= root.actionEntries.length
        ) {
            return
        }

        const action = root.actionEntries[root.actionIndex]
        root.runEntryAction(action, root.activeEntry)
    }

    function runEntryAction(action, entry) {
        if (!root.open || !action || !entry || actionProcess.running)
            return

        if (action.action === "sel") {
            if (root.runHelper(["sel", String(entry.id)], "sel", false))
                root.hide()
            return
        }

        if (action.action === "del") {
            root.deleteYesSelected = false
            root.confirmingDelete = true
            return
        }

        root.runHelper(
            [action.action, String(entry.id)],
            action.action,
            true
        )
    }

    function resolveDeleteConfirmation(confirmed) {
        if (!root.open || !root.confirmingDelete)
            return

        if (confirmed && !root.runHelper(["del", String(root.activeEntry.id)], "del", false))
            return

        root.confirmingDelete = false
        root.focusSearch()
    }

    function runCommand(entry) {
        if (!entry)
            return

        if (entry.action === "delete-range") {
            root.runHelper(
                ["del", "range", String(entry.count)],
                "delete-range",
                true
            )
        }
    }

    function runHelper(args, actionName, closeAfter) {
        if (actionProcess.running) {
            console.warn("Clipboard action is already running:", root.pendingAction)
            return false
        }

        root.pendingAction = actionName
        root.closeAfterAction = closeAfter
        actionProcess.command = ["bash", root.helperPath].concat(args)
        actionProcess.running = true
        return true
    }

    function entryIconSource(entry) {
        if (!entry)
            return root.missingIconSource

        if (entry.kind === "command")
            return entry.icon || root.missingIconSource

        if (entry.kind === "show-more")
            return entry.icon || root.missingIconSource

        if (entry.isImage) {
            const imagePath = root.imagePaths[String(entry.id)]

            if (imagePath)
                return "file://" + imagePath

            return root.missingIconSource
        }

        return Qt.resolvedUrl("../../Icon/clipboard-pen.svg")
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
        enabled: root.open

        onActivated: {
            if (root.confirmingDelete) {
                root.resolveDeleteConfirmation(false)
            } else if (root.showActions) {
                root.pointerSelectionActive = false
                root.showActions = false
                root.activeEntry = null
                root.actionIndex = 0
                search.text = root.actionReturnText
                root.actionReturnText = ""
                root.focusSearch()
            } else {
                root.hide()
            }
        }
    }

    ListModel {
        id: displayModel
    }

    Process {
        id: listProcess
        command: []

        stdout: StdioCollector {
            onStreamFinished: root.parseListOutput(this.text)
        }

        stderr: StdioCollector {
            onStreamFinished: {
                const errorText = this.text.trim()

                if (errorText.length > 0)
                    console.error("Clipboard list error:", errorText)
            }
        }

        onExited: function(exitCode, exitStatus) {
            if (exitCode !== 0) {
                console.error(
                    "Failed to read clipboard history:",
                    exitCode,
                    exitStatus
                )
                root.finishListRequest()
                return
            }

            indexProcess.command = [
                "bash",
                "-c",
                "cat \"${XDG_CACHE_HOME:-$HOME/.cache}/clipboard-data/clipboard-img\" 2>/dev/null || true"
            ]
            indexProcess.running = true
        }
    }

    Process {
        id: indexProcess
        command: []

        stdout: StdioCollector {
            onStreamFinished: root.parseImageIndex(this.text)
        }

        stderr: StdioCollector {
            onStreamFinished: {
                const errorText = this.text.trim()

                if (errorText.length > 0)
                    console.warn("Clipboard image index warning:", errorText)
            }
        }

        onExited: function(exitCode, exitStatus) {
            if (exitCode !== 0)
                console.warn("Failed to read clipboard image index:", exitCode, exitStatus)

            root.finishListRequest()
        }
    }

    Process {
        id: actionProcess
        command: []

        stdout: StdioCollector {
            onStreamFinished: {
                const outputText = this.text.trim()

                if (outputText.length > 0)
                    console.info("Clipboard action:", outputText)
            }
        }

        stderr: StdioCollector {
            onStreamFinished: {
                const errorText = this.text.trim()

                if (errorText.length > 0)
                    console.error("Clipboard action error:", root.pendingAction, errorText)
            }
        }

        onExited: function(exitCode, exitStatus) {
            const completedAction = root.pendingAction

            if (exitCode !== 0) {
                console.error(
                    "Clipboard action failed:",
                    completedAction,
                    exitCode,
                    exitStatus
                )
            } else if (completedAction === "del") {
                root.pointerSelectionActive = false
                root.confirmingDelete = false
                root.showActions = false
                root.activeEntry = null
                root.actionIndex = 0
                root.actionReturnText = ""
                root.lastInputMode = "history"

                root.suppressSearchChanges = true
                search.text = ""
                root.suppressSearchChanges = false

                root.historyEntries = []
                root.imagePaths = ({})
                root.showMoreAvailable = false
                displayModel.clear()

                root.requestInitialHistory()
                Qt.callLater(function() {
                    root.focusSearch()
                })
            } else {
                if (root.closeAfterAction)
                    root.hide()

                refreshTimer.restart()
            }

            root.closeAfterAction = false
            root.pendingAction = ""
        }
    }

    Timer {
        id: searchTimer
        interval: 500
        repeat: false
        onTriggered: root.runSearch()
    }

    Timer {
        id: refreshTimer
        interval: 180
        repeat: false
        onTriggered: {
            root.historyEntries = []
            root.imagePaths = ({})
            displayModel.clear()
            root.requestInitialHistory()
        }
    }

    EdgePanelTransition {
        id: panelTransition
        open: root.open
        fromBottom: true
        originX: root.originX
        leftBleed: clipboardPanelBackground.sideCurve
        rightBleed: clipboardPanelBackground.sideCurve
        bottomBleed: clipboardPanelBackground.edgeBleed

        MouseArea {
            id: pointerSelectionTrigger
            anchors.fill: parent
            z: 2
            enabled: root.open && !root.confirmingDelete
            acceptedButtons: Qt.RightButton
            onClicked: event => {
                root.selectionResetPending = false
                root.pointerSelectionActive = true
                selectionPointer.rememberPosition()
                if (root.showActions) {
                    const point = actionsPanel.mapFromItem(pointerSelectionTrigger, event.x, event.y)
                    const row = actionsPanel.childAt(point.x, point.y)
                    if (row?.index !== undefined)
                        root.actionIndex = row.index
                } else {
                    appList.selectPointerAt(pointerSelectionTrigger.mapToItem(null, event.x, event.y))
                }
            }
        }

        Item {
            id: clipboardPanelBackground

            anchors.fill: parent

            readonly property real sideCurve: 28
            readonly property real edgeBleed: 2

            Canvas {
                id: clipboardBackgroundCanvas

                Connections {
                    target: Theme
                    function onSurfaceContainerChanged() { clipboardBackgroundCanvas.requestPaint() }
                    function onGlassProgressChanged() { clipboardBackgroundCanvas.requestPaint() }
                }

                x: -clipboardPanelBackground.sideCurve
                y: 0
                width: root.width + clipboardPanelBackground.sideCurve * 2
                height: root.height + clipboardPanelBackground.edgeBleed

                antialiasing: true

                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()

                onPaint: {
                    const context = getContext("2d")
                    const left = clipboardPanelBackground.sideCurve
                    const right = left + root.width
                    const bottom = height
                    const topRadius = 24
                    const bottomCurve = clipboardPanelBackground.sideCurve

                    context.clearRect(0, 0, width, height)

                    context.beginPath()
                    context.moveTo(0, bottom)

                    // Bottom-left outward curve.
                    context.quadraticCurveTo(
                        left, bottom,
                        left, bottom - bottomCurve
                    )

                    // Normal top-left and top-right rounded corners.
                    context.lineTo(left, topRadius)
                    context.quadraticCurveTo(
                        left, 0,
                        left + topRadius, 0
                    )

                    context.lineTo(right - topRadius, 0)
                    context.quadraticCurveTo(
                        right, 0,
                        right, topRadius
                    )

                    // Bottom-right outward curve.
                    context.lineTo(right, bottom - bottomCurve)
                    context.quadraticCurveTo(
                        right, bottom,
                        width, bottom
                    )

                    context.closePath()

                    context.fillStyle = Theme.panelPaint(context, height)
                    context.fill()

                    // Draw the outline without a border along the screen edge.
                    context.beginPath()
                    context.moveTo(0, bottom)

                    context.quadraticCurveTo(
                        left, bottom,
                        left, bottom - bottomCurve
                    )

                    context.lineTo(left, topRadius)
                    context.quadraticCurveTo(
                        left, 0,
                        left + topRadius, 0
                    )

                    context.lineTo(right - topRadius, 0)
                    context.quadraticCurveTo(
                        right, 0,
                        right, topRadius
                    )

                    context.lineTo(right, bottom - bottomCurve)
                    context.quadraticCurveTo(
                        right, bottom,
                        width, bottom
                    )

                    context.strokeStyle = Theme.outlineVariant
                    context.lineWidth = 1
                    context.stroke()
                }
            }
        }

        Column {
            id: content
            z: 1

            x: 18
            y: 18

            width: root.width - 36
            spacing: 12

            TextField {
                id: search

                width: parent.width
                height: 50

                placeholderText: {
                    if (root.confirmingDelete)
                        return root.activeEntryLabel
                    if (root.showActions)
                        return "Choose an action..."
                    if (root.commandMode)
                        return "Search clipboard commands..."
                    return root.pinMode ? "Pinned clipboard entries..." : "Search clipboard history..."
                }

                color: Theme.surfaceText
                placeholderTextColor: Theme.surfaceVariantText
                selectionColor: Theme.primary
                selectedTextColor: Theme.primaryText

                font.pixelSize: 16

                selectByMouse: true
                readOnly: root.showActions

                background: Rectangle {
                    radius: 14

                    color: Theme.surfaceHigh

                    border.width: 1

                    border.color: search.activeFocus
                        ? Theme.primary
                        : Theme.outlineVariant

                    Behavior on border.color {
                        ColorAnimation {
                            duration: 220
                            easing.type: Easing.InOutCubic
                        }
                    }
                }

                onTextChanged: {
                    if (root.suppressSearchChanges || root.showActions)
                        return

                    root.invalidatePendingRequests()

                    const nextMode = search.text.trim().startsWith(">")
                        ? "command"
                        : root.currentInputMode()

                    if (nextMode === "command") {
                        searchTimer.stop()
                        root.showMoreAvailable = false
                        root.rebuildDisplayModel()
                    } else {
                        if (
                            nextMode !== root.lastInputMode
                            || nextMode === "pin"
                            || nextMode === "history"
                        ) {
                            displayModel.clear()
                        } else {
                            root.removeTrailingShowMoreEntry()
                        }

                        searchTimer.restart()
                    }

                    root.lastInputMode = nextMode

                    root.queueSelectionReset()
                }

                Keys.priority: Keys.BeforeItem

                Keys.onDownPressed: event => {
                    root.moveSelection(1)
                    event.accepted = true
                }

                Keys.onUpPressed: event => {
                    root.moveSelection(-1)
                    event.accepted = true
                }

                Keys.onLeftPressed: event => {
                    event.accepted = root.confirmingDelete
                    if (event.accepted)
                        root.deleteYesSelected = false
                }

                Keys.onRightPressed: event => {
                    event.accepted = root.confirmingDelete
                    if (event.accepted)
                        root.deleteYesSelected = true
                }

                Keys.onReturnPressed: event => {
                    if (!event.isAutoRepeat)
                        root.launchSelected()
                    event.accepted = true
                }

                Keys.onEnterPressed: event => {
                    if (!event.isAutoRepeat)
                        root.launchSelected()
                    event.accepted = true
                }
            }

            Item {
                id: resultsPanel

                width: parent.width

                height: root.showActions
                    ? 3 * 58 + 2 * 6 + 56
                    : appList.count === 0
                        ? 42
                        : Math.min(appList.count, 6) * 58
                          + (Math.min(appList.count, 6) - 1) * appList.spacing

                Behavior on height {
                    NumberAnimation {
                        duration: 220
                        easing.type: Easing.OutCubic
                    }
                }

                ListView {
                    id: appList

                    anchors.fill: parent

                    model: displayModel

                    spacing: 6
                    clip: true

                    visible: !root.showActions && count > 0

                    boundsBehavior: Flickable.StopAtBounds

                    // Mouse selection is deliberately separate from currentIndex.
                    // Updating currentIndex while a wheel moves the list makes the
                    // native highlight scroll the viewport again (feedback loop).
                    property bool pointerMode: false
                    property bool rebasingKeyboard: false
                    property int pointerIndex: -1
                    property point pointerScenePosition: Qt.point(0, 0)
                    // Store the mouse highlight in viewport coordinates. The
                    // content item's scroll offset is compensated in its y binding.
                    property real pointerTargetY: NaN
                    property real pointerVisualY: 0
                    property real pointerHoverFrom: 0
                    property real pointerHoverElapsed: 0
                    property bool pointerFastMotion: false
                    readonly property real pointerRowHeight: 58
                    readonly property bool pointerScrollActive: moving || scrollQuiet.running || selectionWheel.active
                    readonly property int effectiveIndex: pointerMode ? pointerIndex : currentIndex
                    readonly property bool pointerAllowed: root.open && appList.visible && root.pointerSelectionActive && !root.selectionResetPending
                        && root.transitionProgress >= 0.995

                    function clearPointerSelection() {
                        scrollQuiet.stop()
                        pointerTargetY = NaN
                        pointerFastMotion = false
                        pointerHoverElapsed = 0
                        pointerMode = false
                        pointerIndex = -1
                    }

                    // All history/command rows have the same height. Calculate
                    // the nearest hit band directly, including inter-row gaps;
                    // this does not depend on delegate creation during scrolling.
                    function pointerRowAt(content) {
                        const stride = pointerRowHeight + spacing
                        const offset = content.y - originY
                        if (count <= 0 || content.x < 0 || content.x >= width
                                || offset < 0 || offset >= count * stride - spacing)
                            return -1
                        return Math.min(count - 1, Math.floor((offset + spacing / 2) / stride))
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
                        if (nextIndex < 0) {
                            if (pointerMode) {
                                pointerIndex = -1
                                pointerTargetY = NaN
                            }
                            return
                        }

                        const entering = !pointerMode
                        const targetY = originY + nextIndex * (pointerRowHeight + spacing) - contentY
                        const scrolling = pointerScrollActive || !animate
                        const changed = entering || pointerIndex !== nextIndex
                            || !Number.isFinite(pointerTargetY) || Math.abs(pointerTargetY - targetY) > 0.01

                        // Rebase only when taking over from the keyboard or
                        // re-entering the list. Never snap on each scroll event.
                        if (entering || !Number.isFinite(pointerTargetY)) {
                            const previousY = entering && highlightItem ? highlightItem.y - contentY : targetY
                            pointerVisualY = Math.abs(previousY - targetY) > height ? targetY : previousY
                        }
                        if (!changed) {
                            if (scrolling)
                                pointerFastMotion = true
                            return
                        }

                        if (!scrolling) {
                            pointerHoverFrom = pointerVisualY
                            pointerHoverElapsed = 0
                        }
                        pointerFastMotion = scrolling
                        pointerIndex = nextIndex
                        pointerTargetY = targetY
                        pointerMode = true
                    }

                    // One continuous frame-driven mouse highlight, with no
                    // stop/start loop while wheel events keep moving the target.
                    // Normal hover retains the existing 220 ms OutCubic motion.
                    function advancePointer(seconds) {
                        if (!pointerMode || pointerIndex < 0 || !Number.isFinite(pointerTargetY))
                            return
                        const dt = Math.max(0, Math.min(0.05, seconds))
                        if (pointerFastMotion || pointerScrollActive) {
                            // Frame-rate independent damping; about 54 ms to
                            // converge 95% when the wheel comes to rest.
                            const blend = 1 - Math.exp(-dt / 0.018)
                            pointerVisualY += (pointerTargetY - pointerVisualY) * blend
                        } else {
                            pointerHoverElapsed = Math.min(0.22, pointerHoverElapsed + dt)
                            const t = pointerHoverElapsed / 0.22
                            pointerVisualY = pointerHoverFrom + (pointerTargetY - pointerHoverFrom)
                                * (1 - Math.pow(1 - t, 3))
                        }
                        if (Math.abs(pointerVisualY - pointerTargetY) <= 0.15)
                            pointerVisualY = pointerTargetY
                    }

                    FrameAnimation {
                        running: appList.pointerAllowed && appList.pointerMode
                            && appList.pointerIndex >= 0 && Number.isFinite(appList.pointerTargetY)
                            && Math.abs(appList.pointerVisualY - appList.pointerTargetY) > 0.15
                        onTriggered: appList.advancePointer(frameTime)
                    }

                    Timer {
                        id: scrollQuiet
                        interval: 90
                        onTriggered: if (appList.pointerMode && selectionPointer.hovered)
                            appList.updatePointerRow(false)
                    }

                    // Scroll changes only the target in viewport coordinates;
                    // the rendering frame decides how to advance the highlight.
                    onContentYChanged: {
                        if (pointerMode && (selectionPointer.hovered || selectionWheel.active)) {
                            scrollQuiet.restart()
                            updatePointerRow(false)
                        }
                    }
                    onPointerScrollActiveChanged: {
                        if (pointerScrollActive && pointerMode)
                            pointerFastMotion = true
                    }
                    onMovementEnded: {
                        if (pointerMode && (selectionPointer.hovered || selectionWheel.active))
                            updatePointerRow(false)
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
                        enabled: root.open && appList.visible && root.pointerSelectionActive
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
                        radius: 12

                        color: Theme.secondaryContainer

                        border.width: 1
                        border.color: Theme.primary
                    }

                    // One moving mouse highlight, independent of the native
                    // keyboard highlight. Delegates stay transparent; there
                    // is no competing per-row selection or auto-scroll.
                    property Rectangle pointerHighlight: Rectangle {
                        id: mouseHighlight
                        parent: appList.contentItem
                        z: 0
                        x: 0
                        y: appList.contentY + appList.pointerVisualY
                        width: appList.width
                        height: 58
                        radius: 12
                        antialiasing: true
                        color: Theme.secondaryContainer
                        border.width: 1
                        border.color: Theme.primary
                        opacity: appList.pointerMode && appList.pointerIndex >= 0 ? 1 : 0
                    }

                    onCountChanged: {
                        if (pointerIndex >= count)
                            pointerIndex = -1
                        if (pointerMode)
                            Qt.callLater(appList.updatePointerRow)
                        if (count === 0) {
                            currentIndex = -1
                        } else if (currentIndex >= count) {
                            currentIndex = count - 1
                        } else if (currentIndex < 0) {
                            currentIndex = 0
                        }
                    }

                    delegate: Rectangle {
                        id: appDelegate

                        required property string payload
                        required property string entryKind
                        required property int index

                        property var entryData: JSON.parse(payload)

                        onPayloadChanged: {
                            appIcon.fallbackActive = false
                        }

                        width: appList.width
                        height: 58

                        radius: 12

                        color: "transparent"

                        Row {
                            anchors.fill: parent

                            anchors.leftMargin: 12
                            anchors.rightMargin: 12

                            spacing: 12

                            ThemedIcon {
                                id: appIcon

                                property bool fallbackActive: false
                                property url requestedSource: root.entryIconSource(appDelegate.entryData)

                                onRequestedSourceChanged: {
                                    fallbackActive = false
                                }

                                width: 34
                                height: 34

                                anchors.verticalCenter: parent.verticalCenter

                                artwork: fallbackActive
                                    ? root.missingIconSource
                                    : requestedSource

                                sourceSize.width: 34
                                sourceSize.height: 34

                                fillMode: Image.PreserveAspectFit

                                asynchronous: true
                                cache: true

                                onStatusChanged: {
                                    if (status === Image.Error && !fallbackActive)
                                        fallbackActive = true
                                }
                            }

                            Column {
                                width: parent.width - appIcon.width - 12

                                anchors.verticalCenter: parent.verticalCenter

                                spacing: 3

                                Text {
                                    width: parent.width

                                    text: appDelegate.entryData.kind === "show-more" && root.isLoadingMore
                                        ? "Loading..."
                                        : appDelegate.entryData.name

                                    color: Theme.surfaceText
                                    font.pixelSize: 15

                                    elide: Text.ElideRight
                                    maximumLineCount: 2
                                    wrapMode: Text.WrapAnywhere
                                }

                                Text {
                                    width: parent.width

                                    text: appDelegate.entryData.kind === "show-more" && root.isLoadingMore
                                        ? "Loading the next clipboard range..."
                                        : appDelegate.entryData.genericName
                                            || appDelegate.entryData.comment
                                            || appDelegate.entryData.id

                                    color: Theme.surfaceVariantText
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

                            // Only ListView owns the wheel/flick movement.
                            onWheel: wheel => { wheel.accepted = false }

                            onClicked: {
                                root.selectionResetPending = false
                                if (appDelegate.entryData.kind !== "show-more")
                                    appList.currentIndex = appDelegate.index
                                root.activateEntry(appDelegate.entryData)
                            }
                        }
                    }

                    populate: Transition {
                        ParallelAnimation {
                            NumberAnimation {
                                property: "opacity"
                                from: 0
                                to: 1
                                duration: 180
                                easing.type: Easing.OutCubic
                            }

                            NumberAnimation {
                                property: "scale"
                                from: 0.97
                                to: 1
                                duration: 220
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
                                duration: 170
                                easing.type: Easing.OutCubic
                            }

                            NumberAnimation {
                                property: "scale"
                                from: 0.97
                                to: 1
                                duration: 200
                                easing.type: Easing.OutCubic
                            }
                        }
                    }

                    remove: Transition {
                        ParallelAnimation {
                            NumberAnimation {
                                property: "opacity"
                                to: 0
                                duration: 110
                                easing.type: Easing.InCubic
                            }

                            NumberAnimation {
                                property: "scale"
                                to: 0.96
                                duration: 110
                                easing.type: Easing.InCubic
                            }
                        }
                    }

                    displaced: Transition {
                        NumberAnimation {
                            properties: "y"
                            duration: 200
                            easing.type: Easing.OutCubic
                        }
                    }

                    Component.onCompleted: {
                        currentIndex = count > 0 ? 0 : -1
                    }
                }

                Column {
                    id: actionsPanel

                    anchors.fill: parent
                    visible: root.showActions && !root.confirmingDelete
                    spacing: 6
                    onVisibleChanged: if (visible) actionsReveal.restart()
                    NumberAnimation on opacity {
                        id: actionsReveal
                        running: false
                        from: 0
                        to: 1
                        duration: 190
                        easing.type: Easing.OutCubic
                    }

                    Repeater {
                        model: root.actionEntries

                        delegate: Rectangle {
                            required property var modelData
                            required property int index

                            width: actionsPanel.width
                            height: 58

                            radius: 12

                            color: root.actionIndex === index
                                ? Theme.secondaryContainer
                                : root.pointerSelectionActive && actionMouse.containsMouse
                                    ? Theme.surfaceLow
                                    : "transparent"

                            border.width: 1
                            border.color: root.actionIndex === index
                                ? Theme.primary
                                : Theme.outlineVariant
                            Behavior on color { ColorAnimation { duration: 170; easing.type: Easing.OutCubic } }
                            Behavior on border.color { ColorAnimation { duration: 170; easing.type: Easing.OutCubic } }

                            Row {
                                anchors.fill: parent

                                anchors.leftMargin: 12
                                anchors.rightMargin: 12

                                spacing: 12

                                ThemedIcon {
                                    width: 34
                                    height: 34

                                    anchors.verticalCenter: parent.verticalCenter

                                    artwork: modelData.icon
                                    sourceSize.width: 34
                                    sourceSize.height: 34

                                    fillMode: Image.PreserveAspectFit
                                    asynchronous: true
                                }

                                Column {
                                    width: parent.width - 46

                                    anchors.verticalCenter: parent.verticalCenter

                                    spacing: 3

                                    Text {
                                        width: parent.width
                                        text: modelData.name
                                        color: Theme.surfaceText
                                        font.pixelSize: 15
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        width: parent.width
                                        text: modelData.genericName
                                        color: Theme.surfaceVariantText
                                        font.pixelSize: 12
                                        elide: Text.ElideRight
                                    }
                                }
                            }

                            MouseArea {
                                id: actionMouse

                                anchors.fill: parent

                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor

                                onEntered: if (root.pointerSelectionActive) root.actionIndex = index
                                onClicked: {
                                    root.actionIndex = index
                                    root.runEntryAction(modelData, root.activeEntry)
                                }
                            }
                        }
                    }

                    Text {
                        width: parent.width
                        height: 50

                        text: root.activeEntry
                        ? "Selected: " + root.activeEntryLabel
                            : "No clipboard item selected"

                        color: Theme.surfaceVariantText
                        font.pixelSize: 12

                        elide: Text.ElideRight
                        verticalAlignment: Text.AlignVCenter
                    }
                }

                Column {
                    anchors.centerIn: parent
                    width: Math.min(parent.width, 360)
                    visible: root.confirmingDelete
                    spacing: 16

                    Text {
                        width: parent.width
                        text: "Delete this clipboard entry?"
                        color: Theme.surfaceText
                        font.pixelSize: 16
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                    }

                    Row {
                        width: parent.width
                        spacing: 12

                        ActionButton {
                            width: (parent.width - parent.spacing) / 2
                            text: "No"
                            selected: !root.deleteYesSelected
                            focusPolicy: Qt.NoFocus
                            onClicked: root.resolveDeleteConfirmation(false)
                        }

                        ActionButton {
                            width: (parent.width - parent.spacing) / 2
                            text: "Yes"
                            selected: root.deleteYesSelected
                            focusPolicy: Qt.NoFocus
                            onClicked: root.resolveDeleteConfirmation(true)
                        }
                    }
                }

                Text {
                    anchors.fill: parent

                    visible: !root.showActions && appList.count === 0

                    text: root.commandMode
                        ? (
                            root.searchQuery.length > 0
                                ? "No commands found"
                                : "No commands available"
                        )
                        : root.pinMode
                            ? "No pinned clipboard entries"
                            : search.text.trim().length > 0
                                ? "No clipboard entries found"
                                : "Clipboard history is empty"

                    color: Theme.surfaceVariantText
                    font.pixelSize: 14

                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
            }
        }
    }

}
