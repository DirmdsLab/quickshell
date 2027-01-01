pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../../core"

// A selection-only version of the workspace wallpaper carousel. Never apply
// wallpaper or change desktop state: return the chosen entry to dmenu instead.
Item {
    id: root

    property var entries: []
    property int selection: -1
    property var thumbnailCache: ({})
    readonly property string helper: Quickshell.shellPath("scripts/wallpaper-helper")
    readonly property int gap: 8
    readonly property real cardWidth: Math.max(1, Math.floor((width - 2 * gap) / 3))
    readonly property real cardHeight: Math.max(1, Math.min(cardWidth * 9 / 16, height - 44))
    readonly property int selectedIndex: entries.length ? Math.max(0, Math.min(selection, entries.length - 1)) : -1
    readonly property real cardStride: cardWidth + gap
    property int carouselAnchor: -1
    property int targetIndex: -1
    property real carouselOffset: 0
    property int stepDirection: 0
    property bool initialized: false
    signal stepRequested(int delta)
    signal chosen(int index)

    function wrap(index) {
        return entries.length ? ((index % entries.length) + entries.length) % entries.length : -1
    }

    function settleCarousel(index) {
        if (!initialized)
            return
        slide.stop()
        carouselAnchor = index
        targetIndex = index
        carouselOffset = 0
    }

    function syncSelection() {
        if (!initialized)
            return
        const next = selectedIndex
        const previous = targetIndex
        if (next === previous)
            return
        settleCarousel(previous)
        targetIndex = next
        if (previous < 0 || next < 0 || entries.length < 2) {
            settleCarousel(next)
            return
        }
        const direction = stepDirection && next === wrap(previous + stepDirection) ? stepDirection : 0
        if (!direction) {
            settleCarousel(next)
            return
        }
        slide.to = -direction * cardStride
        slide.start()
    }

    onSelectedIndexChanged: syncSelection()
    onEntriesChanged: settleCarousel(selectedIndex)
    onCardStrideChanged: settleCarousel(selectedIndex)
    Component.onCompleted: {
        initialized = true
        settleCarousel(selectedIndex)
    }

    NumberAnimation {
        id: slide
        target: root
        property: "carouselOffset"
        from: 0
        duration: 175
        easing.type: Easing.OutCubic
        onFinished: root.settleCarousel(root.selectedIndex)
    }

    function fileUrl(path) {
        return "file://" + path.split("/").map(encodeURIComponent).join("/")
    }

    Item {
        id: carousel
        anchors.top: parent.top
        width: parent.width
        height: root.cardHeight
        clip: true

        Repeater {
            model: root.entries.length ? 5 : 0

            delegate: Rectangle {
                id: card

                required property int index
                readonly property int slot: index - 2
                readonly property int entryIndex: root.carouselAnchor < 0 ? -1 : root.wrap(root.carouselAnchor + slot)
                readonly property bool selected: slot === (slide.running ? -Math.sign(slide.to) : 0)
                readonly property var entry: root.entries[entryIndex]
                readonly property string previewPath: entry?.path || ""
                readonly property string thumbnailPath: root.thumbnailCache[previewPath] || ""
                property string requestedPath: ""

                x: (carousel.width - root.cardWidth) / 2 + slot * root.cardStride + root.carouselOffset
                width: root.cardWidth
                height: root.cardHeight
                visible: root.entries.length > 1 || slot === 0
                radius: 10
                color: Theme.surfaceHigh
                clip: true

                function requestThumbnail() {
                    if (!visible || !previewPath || previewPath in root.thumbnailCache || thumbnailJob.running)
                        return
                    requestedPath = previewPath
                    thumbnailJob.command = [root.helper, "thumbnail", requestedPath]
                    thumbnailJob.running = true
                }

                Component.onCompleted: Qt.callLater(requestThumbnail)
                onPreviewPathChanged: Qt.callLater(requestThumbnail)
                onVisibleChanged: if (visible) Qt.callLater(requestThumbnail)

                Process {
                    id: thumbnailJob
                    stdout: StdioCollector { id: thumbnailResult }
                    onExited: (code, status) => {
                        root.thumbnailCache = Object.assign({}, root.thumbnailCache, {
                            [card.requestedPath]: code === 0 && status === 0 ? thumbnailResult.text.trim() : ""
                        })
                        Qt.callLater(card.requestThumbnail)
                    }
                }

                Image {
                    id: preview
                    anchors.fill: parent
                    asynchronous: true
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: 480
                    source: card.thumbnailPath ? root.fileUrl(card.thumbnailPath) : ""
                    visible: status === Image.Ready
                }

                Text {
                    anchors.centerIn: parent
                    width: Math.max(1, parent.width - 16)
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideMiddle
                    text: card.entry?.label || "Video"
                    textFormat: Text.PlainText
                    color: Theme.surfaceVariantText
                    visible: !preview.visible
                    font.pixelSize: 12
                }

                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    color: "transparent"
                    border.width: card.selected ? 3 : 1
                    border.color: card.selected ? Theme.primary : Theme.outlineVariant
                }

                TapHandler { onTapped: root.chosen(card.entryIndex) }
            }
        }

        Text {
            anchors.centerIn: parent
            visible: !root.entries.length
            text: "No matching wallpapers"
            color: Theme.surfaceVariantText
        }

        WheelHandler {
            property real distance: 0
            onWheel: event => {
                distance += event.angleDelta.x || event.angleDelta.y
                if (Math.abs(distance) >= 120) {
                    root.stepRequested(distance > 0 ? -1 : 1)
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
                    root.stepRequested(translation.x > 0 ? -1 : 1)
            }
        }
    }

    Text {
        id: selectedLabel
        anchors.top: carousel.bottom
        anchors.topMargin: 6
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideMiddle
        text: root.entries[root.selectedIndex]?.label || ""
        textFormat: Text.PlainText
        color: Theme.surfaceText
        font.pixelSize: 13
    }

    Text {
        anchors.top: selectedLabel.bottom
        anchors.topMargin: 4
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        text: "\u2190 \u2192 / \u2191 \u2193  Select     Enter  Confirm     Esc  Close"
        color: Theme.surfaceVariantText
        font.pixelSize: 11
    }
}
