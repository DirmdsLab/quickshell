import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "../core"

Control {
    id: root

    required property string label
    property string detail: ""
    default property alias actions: buttons.data

    implicitWidth: 400
    implicitHeight: Math.max(60, contentItem.implicitHeight + topPadding + bottomPadding)
    padding: 11
    leftPadding: 16
    rightPadding: 13

    background: Rectangle {
        radius: 18
        color: Theme.surfaceContainer
    }

    contentItem: RowLayout {
        spacing: 8

        ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: 3

            PanelLabel {
                Layout.fillWidth: true
                text: root.label
                font.weight: Font.DemiBold
                wrapMode: Text.Wrap
            }

            PanelLabel {
                Layout.fillWidth: true
                visible: text.length > 0
                text: root.detail
                muted: true
                wrapMode: Text.Wrap
            }
        }

        RowLayout {
            id: buttons
            spacing: 5
        }
    }
}
