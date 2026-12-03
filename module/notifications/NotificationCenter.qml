import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import "../../core"

Item {
    id: root
    visible: false

    property var current: null
    property var queue: []
    property var history: []
    property var knownApps: []
    signal toastRequested()

    function clearHistory() { history = [] }

    function receive(notification) {
        const app = notification.appName || "Unknown app"
        if (!knownApps.includes(app))
            knownApps = knownApps.concat([app])

        if (Preferences.keepHistory && !notification.transient) {
            const entry = {
                id: notification.id,
                app: app,
                title: notification.summary,
                body: notification.body,
                time: new Date()
            }
            history = [entry].concat(history.filter(item => item.id !== entry.id)).slice(0, 60)
        }

        notification.tracked = true
        if (blocked(notification)) {
            Qt.callLater(notification.expire)
            return
        }

        if (current === notification) {
            timeout.restart()
            return
        }
        if (queue.includes(notification))
            return

        queue = queue.concat([notification])
        showNext()
    }

    function blocked(notification) {
        return Preferences.mutedApps.includes(notification.appName || "Unknown app")
            || (Preferences.doNotDisturb && notification.urgency !== NotificationUrgency.Critical)
    }

    function showNext() {
        if (current || queue.length === 0)
            return
        const notification = queue[0]
        queue = queue.slice(1)
        if (!notification) {
            Qt.callLater(showNext)
            return
        }
        if (blocked(notification)) {
            notification.expire()
            Qt.callLater(showNext)
            return
        }
        toastRequested()
        current = notification
        if (Preferences.notificationSound && SystemState.status.sound === "yes")
            Quickshell.execDetached(["canberra-gtk-play", "--id=message-new-instant"])
    }

    property bool hovered: false

    NotificationServer {
        bodySupported: true
        actionsSupported: true
        bodyMarkupSupported: false
        keepOnReload: false
        onNotification: notification => root.receive(notification)
    }

    Connections {
        target: root.current
        function onClosed() {
            root.current = null
            Qt.callLater(root.showNext)
        }
    }

    Connections {
        target: Preferences
        function onKeepHistoryChanged() {
            if (!Preferences.keepHistory)
                root.clearHistory()
        }
        function onDoNotDisturbChanged() {
            if (root.current && root.blocked(root.current))
                root.current.expire()
        }
        function onMutedAppsChanged() {
            if (root.current && root.blocked(root.current))
                root.current.expire()
        }
    }

    Timer {
        id: timeout
        interval: root.current && root.current.expireTimeout > 0 ? root.current.expireTimeout : 5500
        running: !!root.current && root.current.expireTimeout !== 0 && !root.hovered
        onTriggered: {
            if (root.current)
                root.current.expire()
        }
    }
}
