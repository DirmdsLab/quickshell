pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "../../core"
import "../../ui"
import "Lyrics.js" as Lyrics

ColumnLayout {
    id: root

    required property bool active
    required property var player
    required property bool firefox
    required property bool positionAvailable
    required property real positionSeconds
    required property real duration
    required property var requestState
    required property LyricsCache cache
    property var request: null
    property var results: []
    property var selectedRecord: null
    property var savedRecord: null
    property bool picking: false
    property bool resumeLookup: false
    property bool awaitingTimingMatch: false
    property bool autoScroll: Preferences.lyricsAutoFollow
    property string message: ""
    property string lastTrack: ""

    readonly property var details: Lyrics.trackDetails(player?.trackTitle, player?.trackArtist, firefox)
    readonly property string lookupKey: Lyrics.lookupKey(details, player?.trackAlbum)
    readonly property string cacheKey: Lyrics.titleKey(details.title || selectedRecord?.trackName || selectedRecord?.name)
    readonly property bool alreadySaved: !!selectedRecord && !!savedRecord && selectedRecord.id === savedRecord.id
        && selectedRecord.syncedLyrics === savedRecord.syncedLyrics && selectedRecord.plainLyrics === savedRecord.plainLyrics
    readonly property string trackSignature: JSON.stringify([player?.dbusName, player?.uniqueId, lookupKey])
    readonly property var lyrics: Lyrics.parse(selectedRecord)
    readonly property real referenceDuration: selectedRecord && lastTrack === trackSignature
        && Lyrics.titleKey(selectedRecord.trackName || selectedRecord.name) === Lyrics.titleKey(details.title)
        && Number.isFinite(Number(selectedRecord.duration)) ? Math.max(0, Number(selectedRecord.duration)) : 0
    readonly property string style: Preferences.lyricsStyle
    readonly property int highlightedLine: lyrics.timed && positionAvailable
        ? Lyrics.lineAt(lyrics.lines, positionSeconds - Preferences.lyricsDelayMs / 1000) : -1

    spacing: 9

    function cancelRequest() {
        if (!request)
            return
        const pending = request
        request = null
        timeout.stop()
        pending.onreadystatechange = null
        pending.abort()
    }

    function prepareTrack() {
        if (!active || trackSignature === lastTrack)
            return
        lastTrack = trackSignature
        cancelRequest()
        lookup.stop()
        resumeLookup = false
        awaitingTimingMatch = false
        results = []
        selectedRecord = null
        picking = false
        autoScroll = Preferences.lyricsAutoFollow
        query.text = firefox ? details.title : [details.artist, details.title].filter(Boolean).join(" ")
        if (!details.title) {
            message = "Play a track or search for lyrics."
            return
        }
        if (savedRecord) {
            select(savedRecord, false)
        } else if (requestState.matches.has(lookupKey)) {
            select(requestState.matches.get(lookupKey), false)
        } else {
            message = "Looking for lyrics…"
            lookup.restart()
        }
    }

    function select(record, remember) {
        awaitingTimingMatch = false
        selectedRecord = record
        picking = false
        autoScroll = Preferences.lyricsAutoFollow
        message = record.instrumental ? "Instrumental track." : ""
        if (remember && details.title) {
            const cache = requestState.matches
            cache.delete(lookupKey)
            cache.set(lookupKey, record)
            if (cache.size > 24)
                cache.delete(cache.keys().next().value)
        }
        Qt.callLater(root.centerCurrentLine)
    }

    function centerCurrentLine() {
        if (autoScroll && !picking && highlightedLine >= 0)
            lyricsList.positionViewAtIndex(highlightedLine, ListView.Center)
        else if (!lyrics.timed || highlightedLine < 0)
            lyricsList.positionViewAtBeginning()
    }

    function findAutomaticMatch() {
        return firefox ? Lyrics.browserMatch(results, details, player?.trackAlbum, duration)
            : Lyrics.bestMatch(results, details, player?.trackAlbum, duration)
    }

    function search(automatic) {
        const terms = Lyrics.stripMediaExtension(query.text)
        if (!active || !terms)
            return
        query.text = terms
        lookup.stop()
        cancelRequest()
        resumeLookup = false
        awaitingTimingMatch = false
        picking = !automatic
        const now = Date.now()
        if (now < requestState.nextRequestTime) {
            message = "LRCLIB is busy. Try again in " + Math.ceil((requestState.nextRequestTime - now) / 1000) + " s."
            return
        }

        results = []
        message = "Searching LRCLIB…"
        const xhr = new XMLHttpRequest()
        const searchedTrack = trackSignature
        request = xhr
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE || root.request !== xhr)
                return
            root.request = null
            timeout.stop()
            if (!root.active || searchedTrack !== root.trackSignature)
                return
            const status = xhr.status
            if (status === 429 || status === 503) {
                const retryAfter = xhr.getResponseHeader("Retry-After")
                const seconds = Number(retryAfter)
                const delay = retryAfter && Number.isFinite(seconds) ? seconds * 1000 : Date.parse(retryAfter) - Date.now()
                root.requestState.nextRequestTime = Date.now()
                    + (Number.isFinite(delay) ? Math.max(1000, delay) : status === 429 ? 30000 : 3000)
                root.message = "LRCLIB is busy. Try again shortly."
                return
            }
            if (status !== 200) {
                root.message = "Could not reach LRCLIB."
                return
            }

            let records
            try {
                records = JSON.parse(xhr.responseText)
            } catch (error) {
                root.message = "LRCLIB returned an unreadable response."
                return
            }
            if (!Array.isArray(records)) {
                root.message = "LRCLIB returned an unreadable response."
                return
            }

            root.results = records.filter(record => Lyrics.hasLyrics(record))
            if (!root.results.length) {
                root.message = "No matches. Try a different title or artist."
                return
            }
            const match = automatic ? root.findAutomaticMatch() : null
            if (match) {
                root.select(match, true)
            } else {
                root.picking = true
                root.awaitingTimingMatch = automatic && root.firefox
                root.message = ""
            }
        }

        try {
            xhr.open("GET", "https://lrclib.net/api/search?q=" + encodeURIComponent(terms.slice(0, 240)))
            xhr.setRequestHeader("Lrclib-Client", "UwU Shell v34 (Quickshell 0.3.2; https://quickshell.org/)")
            xhr.setRequestHeader("Accept", "application/json")
            timeout.restart()
            xhr.send()
        } catch (error) {
            cancelRequest()
            message = "Could not start the lyrics search."
        }
    }

    function useCurrentTrack() {
        lastTrack = ""
        prepareTrack()
    }

    onTrackSignatureChanged: Qt.callLater(root.prepareTrack)
    onDurationChanged: {
        if (active && awaitingTimingMatch && lastTrack === trackSignature && duration > 0) {
            const match = findAutomaticMatch()
            if (match)
                select(match, true)
        }
    }
    onCacheKeyChanged: savedRecord = cache?.read(cacheKey) ?? null
    onHighlightedLineChanged: if (autoScroll && !picking) Qt.callLater(root.centerCurrentLine)
    onVisibleChanged: if (visible && autoScroll) Qt.callLater(root.centerCurrentLine)
    onActiveChanged: {
        if (active) {
            if (trackSignature !== lastTrack)
                Qt.callLater(root.prepareTrack)
            else if (resumeLookup)
                lookup.restart()
        } else {
            resumeLookup = lookup.running || (!!request && !picking)
            if (request && picking)
                message = "Search paused. Press Enter to retry."
            lookup.stop()
            cancelRequest()
        }
    }

    Component.onCompleted: {
        if (cacheKey && !savedRecord)
            savedRecord = cache.read(cacheKey)
        Qt.callLater(root.prepareTrack)
    }
    Component.onDestruction: {
        if (request) {
            request.onreadystatechange = null
            request.abort()
        }
    }

    Connections {
        target: Preferences
        function onLyricsAutoFollowChanged() {
            root.autoScroll = Preferences.lyricsAutoFollow
            if (root.autoScroll)
                Qt.callLater(root.centerCurrentLine)
        }
        function onLyricsTextSizeChanged() {
            if (root.autoScroll)
                Qt.callLater(root.centerCurrentLine)
        }
    }

    Connections {
        target: root.cache
        function onSaveFailed(key) {
            if (key === root.cacheKey)
                root.message = "Could not save lyrics to the cache."
        }
        function onRevisionChanged() {
            root.savedRecord = root.cache.read(root.cacheKey)
        }
    }

    Timer { id: lookup; interval: 500; onTriggered: root.search(true) }

    Timer {
        id: timeout
        interval: 10000
        onTriggered: {
            root.cancelRequest()
            root.message = "The lyrics request timed out."
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        MaterialSearchField {
            id: query
            Layout.fillWidth: true
            Layout.minimumWidth: 50
            placeholderText: "Search title or artist"
            onTextEdited: {
                lookup.stop()
                root.awaitingTimingMatch = false
                if (root.request) {
                    root.cancelRequest()
                    root.message = ""
                }
                root.resumeLookup = false
            }
            onAccepted: root.search(false)
        }

        MaterialIconButton {
            glyph: "search"
            label: "Search LRCLIB"
            tonal: true
            enabled: query.text.trim().length > 0 && !root.request
            onClicked: root.search(false)
        }

        MaterialIconButton {
            id: download
            glyph: root.alreadySaved ? "check" : "download"
            label: root.alreadySaved ? "Saved in cache" : root.cache.saving ? "Saving lyrics" : "Download lyrics"
            tonal: true
            selected: root.alreadySaved
            enabled: !!root.selectedRecord && !!root.cacheKey && !root.picking && !root.alreadySaved && !root.cache.saving
            ToolTip.text: download.label
            ToolTip.delay: 400
            ToolTip.visible: download.hovered
            onClicked: {
                if (root.message === "Could not save lyrics to the cache.")
                    root.message = ""
                root.cache.save(root.cacheKey, root.selectedRecord)
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        ActionButton {
            text: "Current track"
            flat: true
            enabled: !!root.details.title
            onClicked: root.useCurrentTrack()
        }

        ActionButton {
            text: root.picking ? "Show lyrics" : "Matches"
            flat: true
            enabled: root.picking ? !!root.selectedRecord : root.results.length > 0
            onClicked: {
                root.picking = !root.picking
                if (!root.picking) {
                    root.message = ""
                    Qt.callLater(root.centerCurrentLine)
                }
            }
        }

        Item { Layout.fillWidth: true }

        ActionButton {
            visible: !root.picking && root.lyrics.timed && root.positionAvailable
            text: "Follow"
            flat: true
            selected: root.autoScroll
            onClicked: {
                root.autoScroll = !root.autoScroll
                if (root.autoScroll)
                    root.centerCurrentLine()
            }
        }
    }

    PanelLabel {
        Layout.fillWidth: true
        Layout.leftMargin: 4
        visible: !!root.message
        text: root.message
        color: Theme.surfaceVariantText
        wrapMode: Text.WordWrap
    }

    PanelLabel {
        Layout.fillWidth: true
        Layout.leftMargin: 4
        visible: !!root.selectedRecord && !root.picking
        text: [root.selectedRecord?.trackName || root.selectedRecord?.name, root.selectedRecord?.artistName]
            .filter(Boolean).join(" · ")
        elide: Text.ElideRight
        color: Theme.surfaceVariantText
        font.pixelSize: 12
    }

    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true

        ListView {
            id: resultList
            anchors.fill: parent
            visible: root.picking
            clip: true
            spacing: 3
            model: root.results
            ScrollBar.vertical: ScrollBar {}

            delegate: ActionButton {
                id: result
                required property var modelData
                width: Math.max(1, resultList.width - 10)
                height: 56
                flat: true
                text: modelData.trackName || modelData.name || "Untitled"
                selected: modelData.id === root.selectedRecord?.id

                contentItem: ColumnLayout {
                    spacing: 2

                    PanelLabel {
                        Layout.fillWidth: true
                        text: result.text
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                    }

                    PanelLabel {
                        Layout.fillWidth: true
                        text: [result.modelData.artistName, result.modelData.albumName,
                            result.modelData.instrumental ? "Instrumental" : result.modelData.syncedLyrics ? "Synced" : "Plain"]
                            .filter(Boolean).join(" · ")
                        muted: true
                        elide: Text.ElideRight
                    }
                }

                onClicked: root.select(modelData, true)
            }
        }

        ListView {
            id: lyricsList
            anchors.fill: parent
            visible: !root.picking
            clip: true
            model: root.lyrics.lines
            spacing: 5
            ScrollBar.vertical: ScrollBar {}
            onDragStarted: root.autoScroll = false

            delegate: Item {
                id: lyric

                required property var modelData
                required property int index
                readonly property bool highlighted: index === root.highlightedLine && !!modelData.words

                width: Math.max(1, lyricsList.width - 10)
                height: modelData.words ? words.implicitHeight + 14 : 10

                Rectangle {
                    anchors.fill: parent
                    visible: lyric.highlighted && root.style === "highlight"
                    radius: 12
                    color: Theme.primaryContainer
                }

                Text {
                    id: words
                    x: 10
                    y: 7
                    width: Math.max(1, parent.width - 20)
                    text: lyric.modelData.words
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    color: {
                        if (root.style === "spotlight" && root.lyrics.timed && root.highlightedLine >= 0)
                            return lyric.highlighted ? Theme.primary : Theme.surfaceVariantText
                        return lyric.highlighted && root.style === "highlight"
                            ? Theme.primaryContainerText : Theme.surfaceText
                    }
                    font.pixelSize: Preferences.lyricsTextSize
                    font.weight: lyric.highlighted && root.style !== "plain" ? Font.DemiBold : Font.Normal
                }
            }
        }
    }
}
