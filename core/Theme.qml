pragma Singleton

import QtQuick

QtObject {
    readonly property bool dark: Preferences.mode === "dark"

    readonly property color surface: dark ? "#101418" : "#F8F9FF"
    readonly property color surfaceLow: dark ? "#181C20" : "#F0F3FA"
    readonly property color surfaceContainer: dark ? "#1C2025" : "#EAEEF6"
    readonly property color surfaceHigh: dark ? "#272B30" : "#E4E8F0"
    readonly property color surfaceHighest: dark ? "#32353A" : "#DEE3EB"
    readonly property color surfaceText: dark ? "#E0E3EB" : "#181C20"
    readonly property color surfaceVariantText: dark ? "#C1C7D1" : "#414750"
    readonly property color outline: dark ? "#8B919B" : "#717782"
    readonly property color outlineVariant: dark ? "#414750" : "#C1C7D1"
    readonly property color primary: dark ? "#ADC8FF" : "#365E9D"
    readonly property color primaryText: dark ? "#092F64" : "#FFFFFF"
    readonly property color primaryContainer: dark ? "#244579" : "#D8E3FF"
    readonly property color primaryContainerText: dark ? "#D8E3FF" : "#102F60"
    readonly property color secondaryContainer: dark ? "#3C475C" : "#DAE3F8"
    readonly property color secondaryContainerText: dark ? "#DAE3F8" : "#151F32"
    readonly property color error: dark ? "#FFB4AB" : "#BA1A1A"
    readonly property color errorContainer: dark ? "#93000A" : "#FFDAD6"
    readonly property color errorContainerText: dark ? "#FFDAD6" : "#410002"
    readonly property color scrim: "#99000000"
}
