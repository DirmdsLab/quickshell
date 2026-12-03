pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root
    visible: false

    property string mode: "dark"
    property bool edgeHover: true
    property bool doNotDisturb: false
    property bool keepHistory: true
    property bool notificationSound: false
    property int screenTimeout: 0
    property var mutedApps: []
    property string saveError: ""
    readonly property var timeoutOptions: [0, 60, 180, 300, 600, 900]

    function apply(key, value) {
        root[key] = value
        file.setText(JSON.stringify({
            mode: mode,
            edgeHover: edgeHover,
            doNotDisturb: doNotDisturb,
            keepHistory: keepHistory,
            notificationSound: notificationSound,
            screenTimeout: screenTimeout,
            mutedApps: mutedApps
        }, null, 2) + "\n")
    }

    function toggleApp(app) {
        const next = mutedApps.slice()
        const index = next.indexOf(app)
        if (index < 0)
            next.push(app)
        else
            next.splice(index, 1)
        apply("mutedApps", next)
    }

    FileView {
        id: file
        path: Quickshell.statePath("preferences.json")
        printErrors: false
        atomicWrites: true
        blockLoading: true

        onSaved: root.saveError = ""
        onSaveFailed: error => {
            root.saveError = "Preferences could not be saved: " + error
            console.warn(root.saveError)
        }
    }

    Component.onCompleted: {
        const text = file.text()
        if (!text)
            return
        try {
            const saved = JSON.parse(text)
            mode = saved.mode === "light" ? "light" : "dark"
            if (typeof saved.edgeHover === "boolean")
                edgeHover = saved.edgeHover
            doNotDisturb = saved.doNotDisturb === true
            if (typeof saved.keepHistory === "boolean")
                keepHistory = saved.keepHistory
            notificationSound = saved.notificationSound === true
            if (timeoutOptions.includes(saved.screenTimeout))
                screenTimeout = saved.screenTimeout
            if (Array.isArray(saved.mutedApps))
                mutedApps = saved.mutedApps.filter(app => typeof app === "string")
        } catch (error) {
            root.saveError = "Preferences could not be read: " + error
            console.warn(root.saveError)
        }
    }
}
