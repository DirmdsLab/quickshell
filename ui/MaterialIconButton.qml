import QtQuick
import QtQuick.Controls.Basic
import "../core"

Button {
    id: root

    required property string glyph
    required property string label
    property bool selected: false
    property bool tonal: false
    property string alternateGlyph: ""
    property real alternateProgress: 0
    property string thirdGlyph: ""
    property real thirdProgress: 0
    readonly property real thirdBlend: thirdGlyph === "" ? 0 : Math.max(0, Math.min(1, thirdProgress))
    readonly property real glyphBlend: alternateGlyph === "" ? 0 : Math.max(0, Math.min(1, alternateProgress))

    Accessible.name: label
    implicitWidth: 40
    implicitHeight: 40
    padding: 0
    hoverEnabled: true

    contentItem: Item {
        MaterialIcon {
            anchors.centerIn: parent
            glyph: root.glyph
            tint: root.selected ? Theme.secondaryContainerText : Theme.surfaceText
            opacity: (root.enabled ? 1 : 0.38) * (1 - root.glyphBlend) * (1 - root.thirdBlend)
            rotation: -24 * root.glyphBlend
            scale: 1 - 0.14 * root.glyphBlend
        }

        Loader {
            anchors.centerIn: parent
            active: root.alternateGlyph !== ""
            sourceComponent: MaterialIcon {
                glyph: root.alternateGlyph
                tint: root.selected ? Theme.secondaryContainerText : Theme.surfaceText
                opacity: (root.enabled ? 1 : 0.38) * root.glyphBlend * (1 - root.thirdBlend)
                rotation: 24 * (1 - root.glyphBlend)
                scale: 0.86 + 0.14 * root.glyphBlend
            }
        }

        Loader {
            anchors.centerIn: parent
            active: root.thirdGlyph !== ""
            sourceComponent: MaterialIcon {
                glyph: root.thirdGlyph
                tint: root.selected ? Theme.secondaryContainerText : Theme.surfaceText
                opacity: (root.enabled ? 1 : 0.38) * root.thirdBlend
                rotation: 24 * (1 - root.thirdBlend)
                scale: 0.86 + 0.14 * root.thirdBlend
            }
        }
    }

    background: Rectangle {
        radius: root.selected ? 15 : height / 2
        color: root.selected ? Theme.secondaryContainer : root.tonal ? Theme.surfaceHigh : "transparent"
        border.width: root.visualFocus ? 2 : 0
        border.color: Theme.primary

        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: Theme.surfaceText
            opacity: !root.enabled ? 0 : root.down ? 0.14 : root.hovered ? 0.08 : 0
        }
    }
}
