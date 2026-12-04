pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import "../../core"

Item {
    id: root
    visible: false

    property var entries: []
    property var history: []
    property var knownApps: []
    property bool paused: false
    signal toastRequested()
    signal toastStacked()
    signal toastClosing(int notificationId, var snapshot, real swipeOffset)

    function clearHistory() { history = [] }

    function removeFromHistory(notificationId) {
        history = history.filter(item => item.id !== notificationId)
    }

    function receive(notification) {
        const app = notification.appName || "Unknown app"
        if (!knownApps.includes(app))
            knownApps = knownApps.concat([app])

        if (Preferences.keepHistory && !notification.transient) {
            const detail = {
                id: notification.id,
                app: app,
                title: notification.summary,
                body: notification.body,
                time: new Date()
            }
            history = [detail].concat(history.filter(item => item.id !== detail.id)).slice(0, 60)
        }

        notification.tracked = true
        if (blocked(notification)) {
            Qt.callLater(() => { if (notification) notification.expire() })
            return
        }

        const lifetime = lifetimeComponent.createObject(root, {
            notification: notification,
            notificationId: notification.id
        })
        if (!lifetime) {
            Qt.callLater(() => { if (notification) notification.expire() })
            return
        }

        const startingStack = entries.length === 0
        if (startingStack)
            toastRequested()
        entries = [{
            id: notification.id,
            notice: notification,
            lifetime: lifetime,
            snapshot: toastSnapshot(notification),
            swipeOffset: 0
        }].concat(entries)
        if (!startingStack)
            toastStacked()

        if (entries.length > 20)
            entries[entries.length - 1].notice.expire()

        if (Preferences.notificationSound && SystemState.status.sound === "yes")
            Quickshell.execDetached(["canberra-gtk-play", "--id=message-new-instant"])
    }

    function blocked(notification) {
        return Preferences.overlaysPaused || Preferences.mutedApps.includes(notification.appName || "Unknown app")
            || (Preferences.doNotDisturb && notification.urgency !== NotificationUrgency.Critical)
    }

    function toastSnapshot(notification) {
        return {
            appName: notification.appName,
            summary: notification.summary,
            body: notification.body,
            urgency: notification.urgency,
            actions: Array.from(notification.actions || [], action => ({ text: action.text }))
        }
    }

    function hideToast(notificationId, offset) {
        const entry = entries.find(item => item.id === notificationId)
        if (entry?.notice) {
            entry.swipeOffset = offset
            entry.notice.dismiss()
        }
    }

    function remove(notificationId) {
        const entry = entries.find(item => item.id === notificationId)
        if (!entry)
            return
        const snapshot = entry.notice ? toastSnapshot(entry.notice) : entry.snapshot
        toastClosing(notificationId, snapshot, entry.swipeOffset)
        entries = entries.filter(item => item.id !== notificationId)
        entry.lifetime.destroy()
    }

    function expireBlocked() {
        for (const entry of entries.slice()) {
            if (entry.notice && blocked(entry.notice))
                entry.notice.expire()
        }
    }

    NotificationServer {
        bodySupported: true
        actionsSupported: true
        bodyMarkupSupported: false
        keepOnReload: false
        onNotification: notification => root.receive(notification)
    }

    Connections {
        target: Preferences
        function onKeepHistoryChanged() {
            if (!Preferences.keepHistory)
                root.clearHistory()
        }
        function onDoNotDisturbChanged() { root.expireBlocked() }
        function onMutedAppsChanged() { root.expireBlocked() }
        function onOverlaysPausedChanged() {
            if (Preferences.overlaysPaused)
                root.expireBlocked()
        }
    }

    Component {
        id: lifetimeComponent

        Timer {
            id: lifetime
            required property var notification
            required property int notificationId

            interval: notification && notification.expireTimeout > 0 ? notification.expireTimeout : 5500
            running: !!notification && notification.expireTimeout !== 0 && !root.paused

            property Connections watcher: Connections {
                target: lifetime.notification
                function onClosed() { root.remove(lifetime.notificationId) }
            }

            onTriggered: {
                if (notification)
                    notification.expire()
            }
        }
    }
}
