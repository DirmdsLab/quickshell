pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../ui"

RowLayout {
    id: root

    required property int pageIndex
    required property int pageCount
    signal pageRequested(int index)

    Layout.minimumHeight: 30
    Layout.preferredHeight: 30
    Layout.maximumHeight: 30
    spacing: 8

    Item { Layout.fillWidth: true }

    MaterialIconButton {
        glyph: "back"
        label: "Previous page"
        implicitWidth: 30
        implicitHeight: 30
        enabled: root.pageIndex > 0
        onClicked: root.pageRequested(root.pageIndex - 1)
    }

    PanelLabel {
        text: (root.pageIndex + 1) + " / " + root.pageCount
        muted: true
        horizontalAlignment: Text.AlignHCenter
        Layout.minimumWidth: 54
    }

    MaterialIconButton {
        glyph: "forward"
        label: "Next page"
        implicitWidth: 30
        implicitHeight: 30
        enabled: root.pageIndex + 1 < root.pageCount
        onClicked: root.pageRequested(root.pageIndex + 1)
    }

    Item { Layout.fillWidth: true }
}
