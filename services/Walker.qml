pragma Singleton

import Quickshell
import Quickshell.Io

// Walker is caend's spotlight (walker/setup.sh); this opens it, or says how to get it when it is missing
Singleton {
    id: root

    property bool reachedService

    // Walker closes itself when opened again (close_when_open), so this toggles
    function open(provider: string): void {
        if (provider) {
            run(provider);
            return;
        }
        // Fast path: poking the service's socket opens Walker without starting a client process.
        // No service (or a stale socket) errors before connecting, and onError falls back to the client.
        reachedService = false;
        socket.connected = false;
        socket.connected = true;
    }

    function run(provider: string): void {
        const script = 'command -v walker >/dev/null || exec notify-send -a caend -i dialog-warning "Walker is not installed" "Install walker and elephant, then run walker/setup.sh (see README)"; exec walker "$@"';
        Quickshell.execDetached(["sh", "-c", script, "walker", ...(provider ? ["-m", provider] : [])]);
    }

    Socket {
        id: socket

        path: `${Quickshell.env("XDG_RUNTIME_DIR")}/walker/walker.sock`
        onConnectionStateChanged: {
            if (connected)
                root.reachedService = true;
        }
        // Walker drops the stream once it has opened, which also reports an error: only a failed connect falls back
        onError: {
            if (!root.reachedService)
                root.run("");
        }
    }
}
