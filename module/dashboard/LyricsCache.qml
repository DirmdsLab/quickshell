pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "Lyrics.js" as Lyrics

Scope {
    id: root

    readonly property string homeCache: {
        const configured = Quickshell.env("XDG_CACHE_HOME") || ""
        const home = Quickshell.env("HOME") || ""
        return configured.startsWith("/") ? configured : home.startsWith("/") ? home + "/.cache" : Quickshell.cacheDir
    }
    readonly property string directory: homeCache.replace(/\/$/, "") + "/lyrics-cache"
    readonly property bool saving: pendingKey !== ""
    property int revision: 0
    property string pendingKey: ""
    property string pendingText: ""
    signal saveFailed(string key)

    function fileName(key) {
        return Qt.md5(key) + ".json"
    }

    function read(key) {
        if (!key)
            return null
        const name = fileName(key)
        return readPath(directory + "/" + name, key) || readPath(Quickshell.cachePath("lyrics/" + name), key)
    }

    function readPath(path, key) {
        if (reader.path === path)
            reader.reload()
        else
            reader.path = path

        const text = reader.text()
        if (!reader.loaded || !text)
            return null
        try {
            const entry = JSON.parse(text)
            return entry?.key === key && Lyrics.hasLyrics(entry.record) ? entry.record : null
        } catch (error) {
            return null
        }
    }

    function save(key, record) {
        if (saving || !key || !Lyrics.hasLyrics(record))
            return
        pendingText = JSON.stringify({ key: key, record: record }) + "\n"
        pendingKey = key
        makeDirectory.exec(["mkdir", "-p", "--", directory])
    }

    function finish(success) {
        const key = pendingKey
        pendingKey = ""
        pendingText = ""
        if (success)
            revision += 1
        else
            saveFailed(key)
    }

    Process {
        id: makeDirectory
        onExited: (code, status) => {
            if (code !== 0 || status !== 0) {
                root.finish(false)
                return
            }
            writer.path = root.directory + "/" + root.fileName(root.pendingKey)
            writer.setText(root.pendingText)
        }
    }

    FileView {
        id: reader
        printErrors: false
        preload: false
        blockAllReads: true
    }

    FileView {
        id: writer
        printErrors: false
        preload: false
        atomicWrites: true
        onSaved: root.finish(true)
        onSaveFailed: root.finish(false)
    }
}
