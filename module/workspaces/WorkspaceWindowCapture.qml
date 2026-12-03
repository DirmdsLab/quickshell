import QtQuick
import Quickshell.Wayland

ScreencopyView {
    property var windowHandle: null

    captureSource: windowHandle
    visible: hasContent
    live: true
    paintCursor: false
}
