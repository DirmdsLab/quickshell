pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../../core"
import "../../ui"
import "../settings"

FloatingWindow {
    id: root

    property string sourceId: ""
    property var matches: new Map()
    property real nextRequestTime: 0
    property bool showingPreferences: false

    title: "UwU Lyrics"
    implicitWidth: 920
    implicitHeight: 590
    minimumSize: Qt.size(660, 445)
    color: Theme.surfaceContainer
    visible: false

    function openFor(selectedSource, currentSource) {
        if (!Preferences.lyricsOverlayEnabled)
            return
        if (!visible) {
            sourceId = selectedSource || currentSource
            showingPreferences = false
            visible = true
        }
        if (minimized)
            minimized = false
        Qt.callLater(root.focusWindow)
    }

    function focusWindow() {
        if (!visible)
            return
        const toplevel = Array.from(ToplevelManager.toplevels.values).find(window => window.title === root.title)
        if (toplevel)
            toplevel.activate()
        else
            contentItem.Window.window?.requestActivate()
    }

    Connections {
        target: Preferences
        function onLyricsOverlayEnabledChanged() {
            if (!Preferences.lyricsOverlayEnabled)
                root.visible = false
        }
    }

    Shortcut {
        sequence: "Escape"
        context: Qt.WindowShortcut
        enabled: root.visible && !root.minimized
        onActivated: {
            if (root.showingPreferences)
                root.showingPreferences = false
            else
                root.visible = false
        }
    }

    LyricsCache { id: lyricsCache }

    Loader {
        anchors.fill: parent
        anchors.margins: 18
        anchors.bottomMargin: 0
        active: root.visible
        sourceComponent: Component {
            ColumnLayout {
                spacing: 13

                RowLayout {
                    Layout.fillWidth: true

                    PanelLabel {
                        text: "Lyrics"
                        color: Theme.surfaceText
                        font.pixelSize: 25
                        font.weight: Font.Medium
                    }

                    Item { Layout.fillWidth: true }

                    MaterialIconButton {
                        glyph: "settings"
                        label: root.showingPreferences ? "Back to lyrics" : "Lyrics settings"
                        selected: root.showingPreferences
                        onClicked: root.showingPreferences = !root.showingPreferences
                    }

                    MaterialIconButton {
                        glyph: "close"
                        label: "Close Lyrics"
                        onClicked: root.visible = false
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 18

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredWidth: 360
                        Layout.maximumWidth: 420
                        spacing: 4

                        ScrollView {
                            id: mediaScroll
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            contentWidth: availableWidth
                            contentHeight: media.implicitHeight
                            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

                            MediaPage {
                                id: media
                                width: mediaScroll.availableWidth
                                lyricsView: true
                                lyricsDuration: lyricsPane.referenceDuration
                                maximumPreviewSize: Math.max(115, Math.min(360, mediaScroll.availableHeight - 198))
                                active: root.visible && !root.minimized
                                sourceId: root.sourceId
                                onSourceRequested: busName => { root.sourceId = busName }
                            }
                        }

                        Item {
                            id: visualizer
                            Layout.fillWidth: true
                            Layout.preferredHeight: Preferences.lyricsVisualizer ? Preferences.lyricsVisualizerHeight : 13
                            clip: true
                            readonly property real stride: width / 32

                            Repeater {
                                model: Preferences.lyricsVisualizer ? 32 : 0
                                delegate: Rectangle {
                                    id: bar
                                    required property int index
                                    readonly property real level: media.showSpectrum
                                        ? Math.max(0, Math.min(1, (media.bands[index] || 0) / 100)) : 0
                                    x: index * visualizer.stride
                                    anchors.bottom: parent.bottom
                                    width: Math.max(1, visualizer.stride - 3)
                                    height: level * visualizer.height
                                    topLeftRadius: width / 2
                                    topRightRadius: width / 2
                                    bottomLeftRadius: 0
                                    bottomRightRadius: 0
                                    color: Theme.primary
                                    opacity: 0.56
                                    Behavior on height { NumberAnimation { duration: 75; easing.type: Easing.OutQuad } }
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillHeight: true
                        Layout.preferredWidth: 1
                        Layout.bottomMargin: 18
                        color: Theme.outlineVariant
                        opacity: 0.55
                    }

                    StackLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredWidth: 480
                        Layout.bottomMargin: 18
                        currentIndex: root.showingPreferences ? 1 : 0

                        LyricsPane {
                            id: lyricsPane
                            active: root.visible && !root.minimized
                            player: media.player
                            firefox: media.firefox
                            positionAvailable: media.positionAvailable
                            positionSeconds: media.elapsed
                            duration: media.reportedDuration
                            requestState: root
                            cache: lyricsCache
                        }

                        ScrollView {
                            id: preferencesScroll
                            clip: true
                            contentWidth: availableWidth
                            contentHeight: preferences.implicitHeight
                            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

                            LyricsPreferences {
                                id: preferences
                                width: preferencesScroll.availableWidth
                            }
                        }
                    }
                }
            }
        }
    }
}
