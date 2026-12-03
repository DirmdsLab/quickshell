import QtQuick
import Quickshell.Wayland

Item {
    id: root

    property var windowHandle: null
    property bool preserveAspect: false
    readonly property alias hasContent: capture.hasContent

    ScreencopyView {
        id: capture
        anchors.centerIn: parent
        constraintSize: Qt.size(root.width, root.height)
        width: root.preserveAspect ? implicitWidth : root.width
        height: root.preserveAspect ? implicitHeight : root.height
        captureSource: root.windowHandle
        visible: hasContent
        live: false
        paintCursor: false
    }
}
