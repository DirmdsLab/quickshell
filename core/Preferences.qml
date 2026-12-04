pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root
    visible: false

    property string mode: "dark"
    property bool edgeHover: true
    property bool compizEnabled: true
    property int compizElasticity: 100
    readonly property real panelElasticity: compizEnabled ? compizElasticity / 100 : 0
    property int workspaceOpacity: 63
    property int workspaceBlur: 0
    property string workspaceBlue: "azure"
    readonly property var workspaceBlues: ["sky", "azure", "indigo", "blue"]
    property bool doNotDisturb: false
    property bool keepHistory: true
    property bool notificationSound: false
    property int screenTimeout: 0
    property var mutedApps: []
    property string saveError: ""
    property bool hasProfilePhoto: false
    property int profilePhotoRevision: 0
    property string profilePhotoError: ""
    property string mediaArtwork: ""
    readonly property bool profilePhotoBusy: photoOperation.running
    readonly property string profilePhotoPath: Quickshell.statePath("profile-photo")
    readonly property url profilePhotoUrl: Qt.resolvedUrl(profilePhotoPath)
    readonly property var timeoutOptions: [0, 60, 180, 300, 600, 900]

    function apply(key, value) {
        root[key] = value
        file.setText(JSON.stringify({
            mode: mode,
            edgeHover: edgeHover,
            compizEnabled: compizEnabled,
            compizElasticity: compizElasticity,
            workspaceOpacity: workspaceOpacity,
            workspaceBlur: workspaceBlur,
            workspaceBlue: workspaceBlue,
            doNotDisturb: doNotDisturb,
            keepHistory: keepHistory,
            notificationSound: notificationSound,
            screenTimeout: screenTimeout,
            mutedApps: mutedApps,
            hasProfilePhoto: hasProfilePhoto,
            mediaArtwork: mediaArtwork
        }, null, 2) + "\n")
    }

    function setWorkspaceOpacity(value) {
        if (Number.isFinite(value))
            apply("workspaceOpacity", Math.max(0, Math.min(100, Math.round(value))))
    }

    function setCompizElasticity(value) {
        if (Number.isFinite(value))
            apply("compizElasticity", Math.max(0, Math.min(100, Math.round(value))))
    }

    function setWorkspaceBlur(value) {
        if (Number.isFinite(value))
            apply("workspaceBlur", Math.max(0, Math.min(100, Math.round(value))))
    }

    function setWorkspaceBlue(value) {
        if (workspaceBlues.includes(value))
            apply("workspaceBlue", value)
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

    function setProfilePhoto(url) {
        const source = url.toString()
        if (!source.startsWith("file:///") || photoOperation.running)
            return
        profilePhotoError = ""
        photoOperation.addingPhoto = true
        photoOperation.exec([Quickshell.shellPath("scripts/system-controls"), "profile-photo-set",
            decodeURIComponent(source.slice(7)), profilePhotoPath])
    }

    function removeProfilePhoto() {
        if (photoOperation.running)
            return
        profilePhotoError = ""
        photoOperation.addingPhoto = false
        photoOperation.exec([Quickshell.shellPath("scripts/system-controls"), "profile-photo-remove", profilePhotoPath])
    }

    Process {
        id: photoOperation
        property bool addingPhoto: false
        stderr: StdioCollector { id: photoError }

        onExited: (code, status) => {
            if (code !== 0 || status !== 0) {
                root.profilePhotoError = photoError.text.trim() || "The profile photo could not be updated."
                return
            }
            root.apply("hasProfilePhoto", addingPhoto)
            root.profilePhotoRevision += 1
        }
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
            if (typeof saved.compizEnabled === "boolean")
                compizEnabled = saved.compizEnabled
            if (Number.isFinite(saved.compizElasticity))
                compizElasticity = Math.max(0, Math.min(100, Math.round(saved.compizElasticity)))
            if (Number.isFinite(saved.workspaceOpacity))
                workspaceOpacity = Math.max(0, Math.min(100, Math.round(saved.workspaceOpacity)))
            if (Number.isFinite(saved.workspaceBlur))
                workspaceBlur = Math.max(0, Math.min(100, Math.round(saved.workspaceBlur)))
            if (workspaceBlues.includes(saved.workspaceBlue))
                workspaceBlue = saved.workspaceBlue
            doNotDisturb = saved.doNotDisturb === true
            if (typeof saved.keepHistory === "boolean")
                keepHistory = saved.keepHistory
            notificationSound = saved.notificationSound === true
            hasProfilePhoto = saved.hasProfilePhoto === true
            if (typeof saved.mediaArtwork === "string" && saved.mediaArtwork.startsWith("file:///"))
                mediaArtwork = saved.mediaArtwork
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
