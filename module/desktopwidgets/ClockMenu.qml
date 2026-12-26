pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import "../../core"
import "../../ui"

Rectangle {
    id: root

    required property var settings
    required property real availableHeight
    property string page: ""
    readonly property bool colorPage: page === "Change Color"
    readonly property var animationOptions: [
        { label: "None", value: "none" },
        { label: "Fade", value: "fade" },
        { label: "Slide", value: "slide" },
        { label: "Zoom", value: "zoom" }
    ]
    readonly property var directionOptions: [
        { label: "Left", value: "left" }, { label: "Right", value: "right" },
        { label: "Top", value: "top" }, { label: "Bottom", value: "bottom" }
    ]
    readonly property var options: {
        switch (page) {
        case "Change Font":
            return Array.from(Qt.fontFamilies()).sort((left, right) => left.localeCompare(right))
                .map(family => ({ label: family, value: family }))
        case "Change Color":
            return []
        case "Appearance Animation":
        case "Disappearance Animation":
            return animationOptions.concat([{ label: "Slide Direction", value: "direction" }])
        case "Enter Direction":
        case "Exit Direction":
            return directionOptions
        case "Extra Text":
            return [
                { label: settings.showExtraText ? "Turn Extra Text Off" : "Turn Extra Text On", value: "toggle-text" },
                { label: "Text Alignment", value: "text-alignment" },
                { label: "Edit Text in Settings", value: "edit-text" }
            ]
        case "Text Alignment":
            return Preferences.desktopClockTextAlignments
        case "Style Settings":
            return [
                { label: "Default", value: "default" }, { label: "iPhone-inspired", value: "iphone" },
                { label: "Compact", value: "compact" },
                { label: settings.background ? "Turn Background Off" : "Turn Background On", value: "background" }
            ]
        default:
            return ["Move", "Resize", "Change Font", "Change Color", "Style Settings",
                "Appearance Animation", "Disappearance Animation", "Extra Text", "Turn Off Widget"]
                .map(label => ({ label, value: label }))
        }
    }
    readonly property string selection: {
        switch (page) {
        case "Change Font": return settings.fontFamily
        case "Style Settings": return settings.style
        case "Appearance Animation": return settings.enterAnimation
        case "Disappearance Animation": return settings.exitAnimation
        case "Enter Direction": return settings.enterDirection
        case "Exit Direction": return settings.exitDirection
        case "Text Alignment": return settings.extraTextAlignment
        default: return ""
        }
    }

    signal editRequested(string mode)
    signal adjusted(var changes)
    signal closeRequested()
    signal settingsRequested()

    implicitWidth: colorPage ? 304 : 244
    implicitHeight: Math.min(availableHeight, colorPage ? 57 + clockPalette.implicitHeight : 58 + options.length * 32)
    radius: 16
    color: Theme.surfaceContainer
    border.color: Theme.outlineVariant
    border.width: 1

    function choose(value) {
        switch (page) {
        case "Change Font": adjusted({ fontFamily: value }); break
        case "Appearance Animation":
            if (value === "direction")
                page = "Enter Direction"
            else
                adjusted({ enterAnimation: value })
            break
        case "Disappearance Animation":
            if (value === "direction")
                page = "Exit Direction"
            else
                adjusted({ exitAnimation: value })
            break
        case "Enter Direction": adjusted({ enterAnimation: "slide", enterDirection: value }); break
        case "Exit Direction": adjusted({ exitAnimation: "slide", exitDirection: value }); break
        case "Extra Text":
            if (value === "edit-text")
                settingsRequested()
            else if (value === "text-alignment")
                page = "Text Alignment"
            else
                adjusted({ showExtraText: !settings.showExtraText })
            break
        case "Text Alignment": adjusted({ extraTextAlignment: value }); break
        case "Style Settings":
            adjusted(value === "background" ? { background: !settings.background }
                : { style: value, background: value === "iphone" })
            break
        default:
            if (value === "Move" || value === "Resize")
                editRequested(value.toLowerCase())
            else if (value === "Turn Off Widget")
                Preferences.apply("desktopWidgetsVisible", false)
            else
                page = value
        }
    }

    onPageChanged: {
        if (colorPage)
            colorScroll.contentY = 0
        else
            choices.positionViewAtBeginning()
    }
    onVisibleChanged: if (visible) page = ""

    ActionButton {
        id: navigation

        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 7
        height: 36
        text: root.page ? "Back" : "Close"
        flat: true
        onClicked: {
            if (root.page === "Enter Direction")
                root.page = "Appearance Animation"
            else if (root.page === "Exit Direction")
                root.page = "Disappearance Animation"
            else if (root.page === "Text Alignment")
                root.page = "Extra Text"
            else if (root.page)
                root.page = ""
            else
                root.closeRequested()
        }
    }

    ListView {
        id: choices

        anchors.top: navigation.bottom
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 7
        visible: !root.colorPage
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.visible ? root.options : []

        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        delegate: ActionButton {
            required property var modelData

            width: choices.width - (choices.contentHeight > choices.height ? 10 : 0)
            height: 32
            text: modelData.label
            font.family: root.page === "Change Font" ? modelData.value : ""
            flat: true
            selected: modelData.value === root.selection
            onClicked: root.choose(modelData.value)
        }
    }

    Flickable {
        id: colorScroll

        anchors.top: navigation.bottom
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 7
        visible: root.colorPage
        clip: true
        contentWidth: width
        contentHeight: clockPalette.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height

        ColorPicker {
            id: clockPalette

            width: colorScroll.width
            label: "Clock color"
            value: root.settings.textColor
            onSelected: color => root.adjusted({ textColor: color })
        }
    }
}
