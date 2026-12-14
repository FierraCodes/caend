pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Caelestia.Config
import Caelestia.Services
import qs.components.misc
import qs.services

Scope {
    Component.onCompleted: {
        // Hyprland-only: niri has no session lock restore
        if (!Compositor.isHyprland)
            return;
        Hypr.extras.batchRequest(["j/getoption misc:allow_session_lock_restore", "j/locked"], (allowRestore, locked) => {
            if (allowRestore.bool && locked.locked)
                SessionManager.lockRequested();
        });
    }

    WlSessionLock {
        id: lock

        signal unlock

        onSecureChanged: SessionManager.locked = secure

        LockSurface {
            lock: lock
            pam: pam
        }
    }

    Pam {
        id: pam

        lock: lock
    }

    Connections {
        function onLockRequested(): void {
            lock.locked = true;
            Qt.callLater(() => SessionManager.locked = lock.locked);
        }

        function onUnlockRequested(): void {
            if (lock.locked)
                lock.unlock();
        }

        target: SessionManager
    }

    Loader {
        asynchronous: true
        active: true
        onLoaded: active = false

        // Force a load of a screencopy so the one in the lock works
        // My guess is the ICC backend loads async on first request, which if the lock is
        // the first request it fails to capture (because it's async and the compositor
        // refuses capture when locked)
        sourceComponent: ScreencopyView {
            captureSource: Quickshell.screens[0]
        }
    }

    // end4's lock.launchOnStartup. Delayed so the screencopy preload above can finish first
    Timer {
        running: true
        interval: 1000
        onTriggered: {
            if (GlobalConfig.lock.lockOnStartup)
                SessionManager.lockRequested();
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "lock"
        description: "Lock the current session"
        onPressed: SessionManager.lockRequested()
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "unlock"
        description: "Unlock the current session"
        onPressed: SessionManager.unlockRequested()
    }

    IpcHandler {
        function lock(): void {
            SessionManager.lockRequested();
        }

        function unlock(): void {
            SessionManager.unlockRequested();
        }

        function isLocked(): bool {
            return SessionManager.locked;
        }

        target: "lock"
    }
}
