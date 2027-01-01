pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Quickshell
import "../../core"
import "../../ui"

PanelCard {
    id: root

    property string prompt: ""
    property var options: []
    property var settings: ({})
    property bool allowCustom: true
    property bool submitted: false
    property string answer: ""
    property bool selectionResetPending: false
    readonly property bool thumbnailMode: settings.wallpaperThumbnails === true
    property int thumbnailIndex: -1
    property int thumbnailStepDirection: 0
    property bool thumbnailFinishPending: false
    readonly property real transitionProgress: transition.progress
    readonly property int optionHeight: 48
    readonly property real selectionElasticity: Preferences.panelElasticity
    readonly property var modes: (settings.mode || "dmenu").split(",")
    readonly property bool canTypeResponse: !thumbnailMode && allowCustom && (modes.includes("dmenu") || modes.includes("run"))
    readonly property var entries: {
        const rows = []
        for (const mode of modes) {
            if (mode === "drun") {
                const applications = DesktopEntries.applications.values.filter(app => app.name && !app.noDisplay)
                    .map(app => ({
                        label: app.name,
                        search: [app.name, app.genericName, app.comment, app.id,
                            ...app.categories, ...app.keywords]
                            .filter(Boolean).join(" "),
                        application: app
                    })).sort((left, right) => left.label.localeCompare(right.label))
                for (const application of applications)
                    rows.push(application)
            } else {
                for (const value of options) {
                    if (!thumbnailMode) {
                        rows.push({ label: value, search: value, value: value })
                        continue
                    }
                    // Thumbnail requests carry structured rows; plain dmenu
                    // continues treating every line as literal text.
                    try {
                        const entry = JSON.parse(value)
                        if (entry && typeof entry.label === "string" && typeof entry.path === "string"
                            && typeof entry.value === "string")
                            rows.push({ label: entry.label, search: entry.label + " " + entry.path,
                                value: entry.value, path: entry.path })
                    } catch (error) {
                        // Ignore malformed thumbnail rows, never execute them.
                    }
                }
            }
        }
        if (settings.order === "alphabetical")
            rows.sort((left, right) => left.label.localeCompare(right.label))
        return rows
    }
    readonly property var matches: {
        const query = input.text.toLowerCase()
        if (!query || settings.password)
            return entries
        const method = settings.matching || "multi-contains"
        const terms = query.trim().split(/\s+/)
        return entries.filter(entry => matchesQuery(entry.search.toLowerCase(), query, method, terms))
    }
    signal finished(bool accepted, string value)

    onMatchesChanged: queueSelectionReset()

    width: Math.max(1, Math.min(parent.width, panelSize(settings.width, parent.width,
        thumbnailMode ? Math.min(760, parent.width - 40) : Math.min(560, parent.width - 56))))
    height: Math.min(parent.height, panelSize(settings.height, parent.height,
        36 + (prompt ? heading.implicitHeight + 12 : 0) + 52
        + (thumbnailMode ? 12 + Math.max(1, (width - 36 - 16) / 3 * 9 / 16) + 44
            : (entries.length ? 12 + Math.min(entries.length, Number(settings.lines) || 6)
                * (optionHeight + 6) - 6 : 0))))
    anchors.bottom: parent.bottom
    anchors.horizontalCenter: parent.horizontalCenter
    attachToBottom: true
    centeredOnEdge: true
    outlineFrame: false

    onOpenChanged: {
        if (!open) {
            // Keep the thumbnail panel intact until the close animation is done.
            // Otherwise the next effects dmenu can replace it mid-animation.
            if (thumbnailMode && submitted && transitionProgress > 0)
                thumbnailFinishPending = true
            else
                finishRequest()
        }
    }

    onTransitionProgressChanged: {
        if (!open && thumbnailFinishPending && transitionProgress <= 0)
            finishRequest()
    }

    function finishRequest() {
        thumbnailFinishPending = false
        finished(submitted, answer)
        answer = ""
        if (settings.password)
            input.clear()
    }

    function panelSize(value, available, fallback) {
        if (!value)
            return fallback
        return value.endsWith("%") ? available * parseFloat(value) / 100 : Number(value)
    }

    function matchesQuery(text, query, method, terms) {
        if (method === "multi-contains")
            return terms.every(term => text.includes(term))
        if (method === "strict-contains")
            return text.includes(query)
        if (method === "contains")
            return text.includes(query.trim())

        let start = 0
        for (const character of query.trim()) {
            const index = text.indexOf(character, start)
            if (index < 0)
                return false
            start = index + character.length
        }
        return true
    }

    function prepare(request) {
        prompt = request.prompt
        options = request.options
        settings = request.settings
        allowCustom = request.allowCustom
        submitted = false
        answer = ""
        thumbnailFinishPending = false
        thumbnailStepDirection = 0
        input.text = settings.search || ""
        input.cursorPosition = input.length
        selectionPointer.positionKnown = false
        queueSelectionReset()
    }

    function focusPanel() {
        if (open)
            input.forceActiveFocus()
    }

    function queueSelectionReset() {
        selectionResetPending = true
        Qt.callLater(root.resetSelection)
    }

    function resetSelection() {
        if (!selectionResetPending)
            return
        selectionResetPending = false
        if (thumbnailMode) {
            thumbnailStepDirection = 0
            thumbnailIndex = matches.length ? 0 : -1
            return
        }
        choices.forceLayout()
        choices.currentIndex = choices.count ? 0 : -1
        if (choices.count)
            choices.positionViewAtBeginning()
    }

    function moveSelection(step) {
        // Consume a pending search reset before navigating. Its deferred callback
        // must not later overwrite a newer keyboard selection.
        resetSelection()
        if (thumbnailMode) {
            if (matches.length) {
                thumbnailStepDirection = Math.sign(step)
                thumbnailIndex = thumbnailIndex < 0 ? 0
                    : (thumbnailIndex + step + matches.length) % matches.length
            }
            return
        }
        if (!choices.count)
            return
        selectionPointer.rememberPosition()
        if (choices.currentIndex < 0)
            choices.currentIndex = step > 0 ? 0 : choices.count - 1
        else
            choices.currentIndex = (choices.currentIndex + step + choices.count) % choices.count
        choices.positionViewAtIndex(choices.currentIndex, ListView.Contain)
    }

    function submit(value) {
        if (!open)
            return
        answer = value
        submitted = true
        hide()
    }

    function acceptInput(custom) {
        resetSelection()
        if (thumbnailMode) {
            if (matches[thumbnailIndex])
                acceptEntry(matches[thumbnailIndex])
            return
        }
        if (canTypeResponse && (custom || settings.execSearch || choices.currentIndex < 0)) {
            submit(modes.includes("run") ? "run:" + input.text : input.text)
        } else if (choices.currentIndex >= 0) {
            acceptEntry(matches[choices.currentIndex])
        }
    }

    function acceptEntry(entry) {
        if (!open)
            return
        if (entry.application) {
            entry.application.execute()
            submit("")
        } else {
            submit(modes.includes("run") ? "run:" + entry.value : entry.value)
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 18
        spacing: 12

        Text {
            id: heading
            Layout.fillWidth: true
            visible: root.prompt.length > 0
            text: root.prompt
            textFormat: Text.PlainText
            color: Theme.surfaceText
            font.pixelSize: 16
            font.weight: Font.Medium
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            MaterialSearchField {
                id: input
                Layout.fillWidth: true
                Layout.preferredHeight: root.settings.hideSearch ? 0 : 52
                opacity: root.settings.hideSearch ? 0 : 1
                echoMode: root.settings.password ? TextInput.Password : TextInput.Normal
                passwordCharacter: root.settings.password || "*"
                passwordMaskDelay: 0
                inputMethodHints: root.settings.password
                    ? Qt.ImhHiddenText | Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                    : Qt.ImhNone
                font.pixelSize: 16
                placeholderText: !root.entries.length && root.canTypeResponse ? "Type a response…"
                    : root.canTypeResponse ? "Search or type a response…" : "Search options…"
                onTextChanged: root.queueSelectionReset()

                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Up || event.key === Qt.Key_Down
                        || (root.thumbnailMode && (event.key === Qt.Key_Left || event.key === Qt.Key_Right))) {
                        root.moveSelection(event.key === Qt.Key_Up || event.key === Qt.Key_Left ? -1 : 1)
                        event.accepted = true
                    } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                        && !input.inputMethodComposing) {
                        root.acceptInput(!!(event.modifiers & Qt.ShiftModifier))
                        event.accepted = true
                    }
                }
            }

            MaterialIconButton {
                glyph: "check"
                label: "Confirm"
                tonal: true
                enabled: root.thumbnailMode ? root.thumbnailIndex >= 0
                    : root.canTypeResponse || choices.currentIndex >= 0
                onClicked: root.acceptInput(false)
            }

            MaterialIconButton {
                glyph: "close"
                label: "Cancel"
                onClicked: root.hide()
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: root.thumbnailMode || root.entries.length > 0

            // Load the optional carousel only for the lockscreen request.
            // Its failure must not affect the normal shared dmenu/overlays.
            Loader {
                id: wallpaperThumbnails
                anchors.fill: parent
                active: root.thumbnailMode && (root.open || root.transitionProgress > 0)
                visible: root.thumbnailMode
                source: Qt.resolvedUrl("WallpaperThumbnails.qml")
                onLoaded: {
                    item.entries = Qt.binding(function() { return root.matches })
                    item.stepDirection = Qt.binding(function() { return root.thumbnailStepDirection })
                    item.selection = Qt.binding(function() { return root.thumbnailIndex })
                }
                Connections {
                    target: wallpaperThumbnails.item
                    function onStepRequested(delta) { root.moveSelection(delta) }
                    function onChosen(index) {
                        if (root.matches[index])
                            root.acceptEntry(root.matches[index])
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                visible: root.thumbnailMode && wallpaperThumbnails.status === Loader.Error
                text: "Wallpaper previews failed to load. Check the Quickshell log."
                color: Theme.error
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
            }

            ListView {
                id: choices
                anchors.fill: parent
                clip: true
                spacing: 6
                model: root.thumbnailMode ? [] : root.matches
                visible: !root.thumbnailMode
                keyNavigationEnabled: false
                boundsBehavior: Flickable.StopAtBounds
                highlightFollowsCurrentItem: false
                ScrollBar.vertical: ScrollBar {
                    policy: root.settings.hideScroll !== false ? ScrollBar.AlwaysOff : ScrollBar.AsNeeded
                }

                highlight: Item {
                    id: selection

                    readonly property real rowY: choices.currentItem?.y ?? 0
                    width: choices.width
                    height: root.optionHeight
                    y: rowY
                    visible: !!choices.currentItem

                    Behavior on y {
                        id: selectionMotion
                        enabled: root.open && root.transitionProgress >= 0.995
                            && Math.abs(selectionMotion.targetValue - selection.y) <= selection.height * 3

                        NumberAnimation {
                            duration: 150 + Math.round(110 * root.selectionElasticity)
                            easing.type: root.selectionElasticity > 0 ? Easing.OutBack : Easing.OutCubic
                            easing.overshoot: 1.8 * root.selectionElasticity
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: 18
                        color: Theme.secondaryContainer
                        transform: Scale {
                            origin.y: selection.height / 2
                            yScale: 1 + root.selectionElasticity * Math.min(0.18,
                                Math.abs(selection.rowY - selection.y) / 270)
                        }
                    }
                }

                delegate: Item {
                    id: option
                    required property var modelData
                    width: choices.width
                    height: root.optionHeight
                    Accessible.role: Accessible.ListItem
                    Accessible.name: modelData.label
                    Accessible.onPressAction: root.acceptEntry(modelData)

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 10
                        transformOrigin: Item.Left
                        scale: optionTap.pressed ? 0.97 : 1

                        Image {
                            visible: status === Image.Ready
                            Layout.preferredWidth: 24
                            Layout.preferredHeight: 24
                            sourceSize: Qt.size(24, 24)
                            source: {
                                const icon = option.modelData.application?.icon
                                if (!root.settings.showIcons || !icon)
                                    return ""
                                return icon.startsWith("/") ? "file://" + icon : Quickshell.iconPath(icon, true)
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: option.modelData.label
                            textFormat: Text.PlainText
                            color: option.ListView.isCurrentItem ? Theme.secondaryContainerText : Theme.surfaceText
                            font.pixelSize: 15
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                        }

                        Behavior on scale {
                            NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
                        }
                    }

                    TapHandler {
                        id: optionTap
                        onTapped: root.acceptEntry(option.modelData)
                    }
                }
            }

            HoverHandler {
                id: selectionPointer
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                // Track the cursor during opening too, but do not select until
                // the panel is settled. Ignore synthetic hover from re-layout.
                enabled: root.open && !root.thumbnailMode
                property bool positionKnown: false
                property point lastScenePosition: Qt.point(0, 0)

                function rememberPosition() {
                    if (hovered) {
                        lastScenePosition = point.scenePosition
                        positionKnown = true
                    }
                }

                onPointChanged: {
                    const position = selectionPointer.point.scenePosition
                    const moved = positionKnown && (position.x !== lastScenePosition.x
                        || position.y !== lastScenePosition.y)
                    lastScenePosition = position
                    positionKnown = true
                    if (!moved || !selectionPointer.hovered || choices.moving
                        || root.transitionProgress < 0.995 || root.selectionResetPending)
                        return
                    const index = choices.indexAt(selectionPointer.point.position.x + choices.contentX,
                        selectionPointer.point.position.y + choices.contentY)
                    if (index >= 0)
                        choices.currentIndex = index
                }
            }

            Text {
                anchors.fill: parent
                verticalAlignment: Text.AlignVCenter
                horizontalAlignment: Text.AlignHCenter
                visible: !root.thumbnailMode && choices.count === 0
                text: "No matching options"
                color: Theme.surfaceVariantText
                font.pixelSize: 14
            }
        }
    }
}
