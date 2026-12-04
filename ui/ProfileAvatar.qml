pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import "../core"

Rectangle {
    id: root

    required property string initials
    readonly property bool photoFailed: portrait.status === Image.Error

    radius: Math.min(width, height) / 2
    color: Theme.primaryContainer

    PanelLabel {
        anchors.centerIn: parent
        visible: portrait.status !== Image.Ready
        text: root.initials
        color: Theme.primaryContainerText
        font.pixelSize: root.width * 0.30
        font.weight: Font.DemiBold
    }

    Rectangle {
        id: mask
        anchors.fill: parent
        radius: root.radius
        layer.enabled: true
        visible: false
    }

    Image {
        id: portrait
        anchors.fill: parent
        source: Preferences.hasProfilePhoto ? Preferences.profilePhotoUrl : ""
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(384, 384)
        autoTransform: true
        asynchronous: true
        cache: false
        layer.enabled: true
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: mask
        }
    }

    Connections {
        target: Preferences

        function onProfilePhotoRevisionChanged() {
            portrait.source = ""
            portrait.source = Qt.binding(() => Preferences.hasProfilePhoto ? Preferences.profilePhotoUrl : "")
        }
    }
}
