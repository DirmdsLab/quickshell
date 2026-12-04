pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../../core"
import "../../ui"

FloatingWindow {
    id: root

    property string sourceId: ""
    property var matches: new Map()
    property real nextRequestTime: 0

    title: "UwU Lyrics"
    implicitWidth: 920
    implicitHeight: 590
    minimumSize: Qt.size(660, 445)
    color: Theme.surfaceContainer
    visible: false

    function openFor(selectedSource, currentSource) {
        if (!visible) {
            sourceId = selectedSource || currentSource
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

    Shortcut {
        sequence: "Escape"
        context: Qt.WindowShortcut
        enabled: root.visible && !root.minimized
        onActivated: root.visible = false
    }

    Loader {
        anchors.fill: parent
        anchors.margins: 18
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
                        glyph: "close"
                        label: "Close Lyrics"
                        onClicked: root.visible = false
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 18

                    ScrollView {
                        id: mediaScroll
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredWidth: 360
                        Layout.maximumWidth: 420
                        clip: true
                        contentWidth: availableWidth
                        contentHeight: media.implicitHeight
                        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

                        MediaPage {
                            id: media
                            width: mediaScroll.availableWidth
                            lyricsView: true
                            maximumPreviewSize: Math.max(115, Math.min(360, mediaScroll.availableHeight - 183))
                            active: root.visible && !root.minimized
                            sourceId: root.sourceId
                            onSourceRequested: busName => { root.sourceId = busName }
                        }
                    }

                    Rectangle {
                        Layout.fillHeight: true
                        Layout.preferredWidth: 1
                        color: Theme.outlineVariant
                        opacity: 0.55
                    }

                    LyricsPane {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredWidth: 480
                        active: root.visible && !root.minimized
                        player: media.player
                        positionSeconds: media.elapsed
                        duration: media.duration
                        requestState: root
                    }
                }
            }
        }
    }
}
