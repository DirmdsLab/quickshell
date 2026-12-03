import QtQuick
import Quickshell.Wayland

ScreencopyView {
    property var windowHandle: null

    captureSource: windowHandle
    visible: hasContent
    live: false
    paintCursor: false
}
