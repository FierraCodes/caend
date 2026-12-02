import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils

// Keeps the login screen's copy of your theme, wallpaper and face current (docs/greeter.md).
// caend-greeter sync does nothing until `sudo caend-greeter install` has made its folder.
Scope {
    id: root

    function queue(): void {
        debounce.restart();
    }

    Timer {
        id: debounce

        interval: 3000
        running: true
        onTriggered: Quickshell.execDetached(["sh", "-c", "command -v caend-greeter > /dev/null && exec caend-greeter sync"])
    }

    Variants {
        model: [`${Paths.state}/scheme.json`, `${Paths.state}/wallpaper/path.txt`, `${Paths.config}/shell.json`, `${Paths.home}/.face`]

        FileView {
            required property string modelData

            path: modelData
            watchChanges: true
            printErrors: false
            onFileChanged: root.queue()
        }
    }
}
