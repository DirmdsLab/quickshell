pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "Lyrics.js" as Lyrics

Scope {
    id: root

    readonly property string directory: Quickshell.cachePath("lyrics")
    readonly property bool saving: pendingKey !== ""
    property int revision: 0
    property string pendingKey: ""
    property string pendingText: ""
    signal saveFailed(string key)

    function pathFor(key) {
        return directory + "/" + Qt.md5(key) + ".json"
    }

    function read(key) {
        if (!key)
            return null
        const path = pathFor(key)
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
            writer.path = root.pathFor(root.pendingKey)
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
