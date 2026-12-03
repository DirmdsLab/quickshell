import QtQuick
import "../core"

FocusScope {
    id: root

    property bool open: false
    property real progress: open ? 1 : 0
    property int cornerRadius: 30
    readonly property bool hovered: pointer.hovered

    visible: open || progress > 0
    opacity: progress

    function show() { open = true }
    function hide() { open = false }
    function toggle() { open ? hide() : show() }
    function focusPanel() {
        if (open)
            forceActiveFocus()
    }

    Behavior on progress {
        NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
    }

    Rectangle {
        anchors.fill: parent
        radius: root.cornerRadius
        color: Theme.surfaceContainer
    }

    HoverHandler {
        id: pointer
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    }

    Shortcut {
        sequence: "Escape"
        context: Qt.WindowShortcut
        enabled: root.open
        onActivated: root.hide()
    }
}
