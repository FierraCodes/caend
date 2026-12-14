pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import Caelestia.State
import qs.components.misc
import qs.services
import qs.utils

Singleton {
    id: root

    property list<NotifData> list: []
    // Popup-only notifications (shell messages, screenshots): never saved or shown in the tray
    property list<NotifData> oneTime: []
    readonly property list<NotifData> notClosed: list.filter(n => !n.closed)
    readonly property list<NotifData> popups: [...oneTime, ...list].filter(n => n.popup).sort((a, b) => b.time - a.time)

    property bool loaded
    property bool toastsLoaded // Gates onToastAdded so a toast is never taken from both the backlog and the signal

    function hasFullscreen(): bool {
        return Compositor.anyFullscreen();
    }

    // Shell messages pass ignoreDnd, as toasts did: the "Do not disturb enabled" one has to show
    function shouldShowPopup(ignoreDnd = false): bool {
        if ((PersistentState.doNotDisturb && !ignoreDnd) || ShellState.anySidebarOpen())
            return false;
        if (GlobalConfig.notifs.fullscreen === NotifsFullscreen.Off && hasFullscreen())
            return false;
        return true;
    }

    function isScreenshot(notif: Notification): bool {
        // caend's area picker tags its own; the caelestia CLI (Print) sends "Screenshot taken"/"Screenshot saved"
        return notif.hints.category === "caend.screenshot" || (notif.appName === "caelestia-cli" && notif.summary.startsWith("Screenshot"));
    }

    function addToast(toast: Toast): void {
        const oneTime = !GlobalConfig.notifs.systemInTray;
        const popup = shouldShowPopup(true);
        if (oneTime && !popup)
            return;

        const comp = notifComp.createObject(root, {
            popup,
            oneTime,
            summary: toast.title,
            body: toast.message,
            appName: "caend",
            materialIcon: toast.icon,
            expireTimeout: toast.timeout,
            urgency: toast.type === Toast.Error ? NotificationUrgency.Critical : NotificationUrgency.Normal
        });
        if (oneTime)
            root.oneTime = [comp, ...root.oneTime];
        else
            root.list = [comp, ...root.list];
    }

    // Toasts raised before this singleton loaded (e.g. "Config loaded") are still in the toaster
    Component.onCompleted: {
        const toasts = Toaster.toasts;
        for (let i = toasts.length - 1; i >= 0; i--)
            if (!toasts[i].closed)
                addToast(toasts[i]);
        toastsLoaded = true;
    }

    onListChanged: {
        if (loaded)
            saveTimer.restart();
    }

    Connections {
        function onDoNotDisturbChanged(): void {
            if (!GlobalConfig.utilities.toasts.dndChanged)
                return;

            if (PersistentState.doNotDisturb)
                Toaster.toast(Tr.tr("Do not disturb enabled"), Tr.tr("Popup notifications are now disabled"), "do_not_disturb_on");
            else
                Toaster.toast(Tr.tr("Do not disturb disabled"), Tr.tr("Popup notifications are now enabled"), "do_not_disturb_off");
        }

        target: PersistentState
    }

    Connections {
        function onToastAdded(toast: Toast): void {
            root.addToast(toast);
        }

        target: Toaster
        enabled: root.toastsLoaded
    }

    Timer {
        id: saveTimer

        interval: 1000
        onTriggered: storage.setText(JSON.stringify(root.notClosed.map(n => ({
                    time: n.time,
                    id: n.id,
                    summary: n.summary,
                    body: n.body,
                    appIcon: n.appIcon,
                    appName: n.appName,
                    image: n.image,
                    expireTimeout: n.expireTimeout,
                    urgency: n.urgency,
                    resident: n.resident,
                    hasActionIcons: n.hasActionIcons,
                    materialIcon: n.materialIcon,
                    actions: n.actions
                }))))
    }

    NotificationServer {
        id: server

        keepOnReload: false
        actionsSupported: true
        bodyHyperlinksSupported: true
        bodyImagesSupported: true
        bodyMarkupSupported: true
        imageSupported: true
        persistenceSupported: true

        onNotification: notif => {
            const oneTime = !GlobalConfig.notifs.screenshotsInTray && root.isScreenshot(notif);
            const popup = root.shouldShowPopup();
            if (oneTime && !popup)
                return; // Left untracked, so it is dropped (and a waiting notify-send returns)

            notif.tracked = true;

            const comp = notifComp.createObject(root, {
                popup,
                oneTime,
                notification: notif
            });
            if (oneTime)
                root.oneTime = [comp, ...root.oneTime];
            else
                root.list = [comp, ...root.list];
        }
    }

    FileView {
        id: storage

        printErrors: false
        path: `${Paths.state}/notifs.json`
        onLoaded: {
            const data = JSON.parse(text());
            for (const notif of data) {
                const properties = Object.assign({}, notif);

                // Backwards compatibility for old notifications
                if (properties.notificationId === undefined && properties.id !== undefined)
                    properties.notificationId = properties.id;

                delete properties.id;
                root.list.push(notifComp.createObject(root, properties));
            }
            root.list.sort((a, b) => b.time - a.time);
            root.loaded = true;
        }
        onLoadFailed: err => {
            if (err === FileViewError.FileNotFound) {
                root.loaded = true;
                Qt.callLater(() => setText("[]"));
            }
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "clearNotifs"
        description: "Clear all notifications"
        onPressed: {
            for (const notif of [...root.list, ...root.oneTime])
                notif.close();
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "toggleDnd"
        description: "Toggle do not disturb"
        onPressed: {
            PersistentState.doNotDisturb = !PersistentState.doNotDisturb;
        }
    }

    IpcHandler {
        function clear(): void {
            for (const notif of [...root.list, ...root.oneTime])
                notif.close();
        }

        function isDndEnabled(): bool {
            return PersistentState.doNotDisturb;
        }

        function toggleDnd(): void {
            PersistentState.doNotDisturb = !PersistentState.doNotDisturb;
        }

        function enableDnd(): void {
            PersistentState.doNotDisturb = true;
        }

        function disableDnd(): void {
            PersistentState.doNotDisturb = false;
        }

        target: "notifs"
    }

    Component {
        id: notifComp

        NotifData {}
    }
}
