pragma Singleton

import Quickshell

// Walker is caend's spotlight (walker/setup.sh); this opens it, or says how to get it when it is missing
Singleton {
    // Walker closes itself when opened again (close_when_open), so this toggles
    function open(provider: string): void {
        const script = 'command -v walker >/dev/null || exec notify-send -a caend -i dialog-warning "Walker is not installed" "Install walker and elephant, then run walker/setup.sh (see README)"; exec walker "$@"';
        Quickshell.execDetached(["sh", "-c", script, "walker", ...(provider ? ["-m", provider] : [])]);
    }
}
