pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Saves the image on the Wayland clipboard to a file (wl-paste), for pasting images into notes and AI chat
Singleton {
    id: root

    property var pending: null // callback of the running paste

    // Writes the clipboard image to `${base}.<ext>` and calls callback(path), or callback("") when the
    // clipboard holds no image. A paste started while another runs is ignored.
    function save(base: string, callback: var): void {
        if (pending)
            return;
        pending = callback;
        proc.command = ["sh", "-c", "t=$(wl-paste --list-types 2>/dev/null | grep -m1 '^image/') || exit 0; e=${t#image/}; e=${e%%+*}; mkdir -p \"$(dirname \"$1\")\" && wl-paste --no-newline --type \"$t\" > \"$1.$e\" && printf '%s' \"$1.$e\"", "sh", base];
        proc.running = true;
    }

    Process {
        id: proc

        stdout: StdioCollector {
            onStreamFinished: {
                const cb = root.pending;
                root.pending = null;
                cb?.(text.trim());
            }
        }
    }
}
