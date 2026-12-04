pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

Item {
    id: root

    required property var entries
    property bool tracking: true
    property var presented: []
    property var finished: new Set()
    readonly property var liveIds: new Set(entries.map(entry => entry.id))
    readonly property alias model: rowModel

    function sync() {
        if (!tracking) {
            presented = []
            finished.clear()
            return
        }

        const next = entries.slice()
        for (let index = 0; index < presented.length; index++) {
            const entry = presented[index]
            if (!liveIds.has(entry.id) && !finished.has(entry.id))
                next.splice(Math.min(index, next.length), 0, entry)
        }
        presented = next
    }

    function complete(id) {
        finished.add(id)
        Qt.callLater(root.prune)
    }

    function prune() {
        presented = presented.filter(entry => !finished.has(entry.id) || liveIds.has(entry.id))
        finished.clear()
    }

    // Keep removed rows in place until their visual exit finishes.
    onLiveIdsChanged: sync()
    onTrackingChanged: sync()
    Component.onCompleted: sync()

    ScriptModel {
        id: rowModel
        objectProp: "id"
        values: root.presented
    }
}
