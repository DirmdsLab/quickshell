import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root

    readonly property string directory: Quickshell.shellPath("user-data")
    readonly property string filePath: directory + "/calendar-data.json"
    property var days: ({})
    property bool directoryReady: false
    property bool writePending: false
    property int counter: 0

    function keyFor(date) {
        return Qt.formatDate(date, "yyyy-MM-dd")
    }

    function entry(key) {
        const value = days[key]
        return value ? value : { note: "", agendas: [] }
    }

    function hasEntry(key) {
        const value = days[key]
        return !!value && (!!value.note || (value.agendas ? value.agendas.length : 0) > 0)
    }

    function sanitize(parsed) {
        const result = {}
        const source = parsed && typeof parsed.days === "object" && parsed.days ? parsed.days : {}
        for (const key of Object.keys(source)) {
            if (!/^\d{4}-\d{2}-\d{2}$/.test(key))
                continue
            const value = source[key] || {}
            const agendas = []
            for (const item of Array.isArray(value.agendas) ? value.agendas : []) {
                if (item && typeof item.title === "string" && item.title.length > 0)
                    agendas.push({
                        id: String(item.id ?? (Date.now() + "-" + (counter++))),
                        time: typeof item.time === "string" ? item.time : "",
                        title: item.title
                    })
            }
            const note = typeof value.note === "string" ? value.note : ""
            if (note || agendas.length > 0)
                result[key] = { note: note, agendas: agendas }
        }
        return result
    }

    function change(key, mutate) {
        const next = JSON.parse(JSON.stringify(days))
        const value = next[key] || { note: "", agendas: [] }
        mutate(value)
        value.agendas.sort((a, b) => {
            if (a.time === b.time)
                return 0
            if (!a.time)
                return 1
            if (!b.time)
                return -1
            return a.time < b.time ? -1 : 1
        })
        if (value.note || value.agendas.length > 0)
            next[key] = value
        else
            delete next[key]
        days = next
        saveTimer.restart()
    }

    function setNote(key, note) {
        if (entry(key).note === note)
            return
        change(key, value => { value.note = note })
    }

    function addAgenda(key, time, title) {
        change(key, value => {
            value.agendas.push({ id: Date.now() + "-" + (counter++), time: time, title: title })
        })
    }

    function removeAgenda(key, id) {
        change(key, value => { value.agendas = value.agendas.filter(item => item.id !== id) })
    }

    function flush() {
        saveTimer.stop()
        if (!directoryReady) {
            writePending = true
            return
        }
        file.setText(JSON.stringify({ version: 1, days: days }, null, 2) + "\n")
    }

    Component.onCompleted: {
        makeDirectory.exec(["mkdir", "-p", "--", directory])
        if (file.loaded) {
            try {
                days = sanitize(JSON.parse(file.text()))
            } catch (error) {
                days = ({})
            }
        }
    }

    Component.onDestruction: if (saveTimer.running) flush()

    Timer {
        id: saveTimer
        interval: 500
        onTriggered: root.flush()
    }

    Process {
        id: makeDirectory
        onExited: (code, status) => {
            root.directoryReady = code === 0 && status === 0
            if (root.directoryReady && root.writePending) {
                root.writePending = false
                root.flush()
            }
        }
    }

    FileView {
        id: file
        path: root.filePath
        blockLoading: true
        blockWrites: true
        atomicWrites: true
        printErrors: false
    }
}
