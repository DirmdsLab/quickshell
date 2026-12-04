pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "../../core"
import "../../ui"

Popup {
    id: root

    property url photoSource
    property real horizontalPosition: 0.5
    property real verticalPosition: 0.5
    readonly property bool busy: Preferences.profilePhotoBusy

    parent: Overlay.overlay
    anchors.centerIn: parent
    width: parent ? Math.min(344, parent.width - 28) : 344
    padding: 16
    modal: true
    focus: true
    closePolicy: busy ? Popup.NoAutoClose : Popup.CloseOnEscape

    function choose(url) {
        horizontalPosition = 0.5
        verticalPosition = 0.5
        Preferences.profilePhotoError = ""
        photoSource = url
        open()
    }

    onClosed: photoSource = ""

    background: Rectangle {
        radius: 24
        color: Theme.surfaceContainer
    }

    Overlay.modal: Rectangle { color: Theme.scrim }

    Connections {
        target: Preferences

        function onProfilePhotoRevisionChanged() {
            if (root.opened && Preferences.hasProfilePhoto)
                root.close()
        }
    }

    contentItem: ColumnLayout {
        spacing: 10

        PanelLabel {
            text: "Crop profile photo"
            font.pixelSize: 21
            font.weight: Font.Medium
        }

        Item {
            id: cropFrame
            readonly property real photoRatio: picture.implicitHeight > 0 ? picture.implicitWidth / picture.implicitHeight : 1
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: Math.min(250, root.availableWidth)
            Layout.preferredHeight: Layout.preferredWidth
            clip: true

            Image {
                id: picture
                width: Math.max(cropFrame.width, cropFrame.height * cropFrame.photoRatio)
                height: Math.max(cropFrame.height, cropFrame.width / Math.max(0.001, cropFrame.photoRatio))
                x: (cropFrame.width - width) * root.horizontalPosition
                y: (cropFrame.height - height) * root.verticalPosition
                source: root.photoSource
                sourceSize: Qt.size(1600, 1600)
                fillMode: Image.Stretch
                autoTransform: true
                asynchronous: true
            }

            DragHandler {
                id: cropDrag
                target: null
                enabled: !root.busy && picture.status === Image.Ready
                property real startX: 0.5
                property real startY: 0.5

                onActiveChanged: {
                    if (active) {
                        startX = root.horizontalPosition
                        startY = root.verticalPosition
                    }
                }

                onActiveTranslationChanged: {
                    if (!active)
                        return
                    const horizontalOverflow = picture.width - cropFrame.width
                    const verticalOverflow = picture.height - cropFrame.height
                    if (horizontalOverflow > 0)
                        root.horizontalPosition = Math.min(1, Math.max(0, startX - activeTranslation.x / horizontalOverflow))
                    if (verticalOverflow > 0)
                        root.verticalPosition = Math.min(1, Math.max(0, startY - activeTranslation.y / verticalOverflow))
                }
            }
        }

        PanelLabel {
            Layout.fillWidth: true
            text: Preferences.profilePhotoError || (picture.status === Image.Error
                ? "The selected image could not be opened." : "Drag to position the photo in the square.")
            color: Preferences.profilePhotoError || picture.status === Image.Error ? Theme.error : Theme.surfaceVariantText
            wrapMode: Text.WordWrap
        }

        RowLayout {
            Layout.alignment: Qt.AlignRight

            ActionButton {
                text: "Cancel"
                flat: true
                enabled: !root.busy
                onClicked: root.close()
            }

            ActionButton {
                text: root.busy ? "Saving…" : "Save photo"
                primaryAction: true
                enabled: !root.busy && picture.status === Image.Ready
                onClicked: Preferences.saveProfilePhoto(cropFrame)
            }
        }
    }
}
