pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils

// Writes the current colour scheme as a Sonora theme file. Sonora watches its themes folder,
// so the "caend" theme (Settings > Appearance) follows every scheme change live.
// Sonora skips symlinks there, which is why this copies instead of using a CLI template.
Scope {
    id: root

    readonly property string configHome: Quickshell.env("XDG_CONFIG_HOME") || `${Paths.home}/.config`

    function build(text: string): string {
        const c = JSON.parse(text).colours;
        const h = (name, alpha) => `#${c[name]}${alpha ?? ""}`;
        return JSON.stringify({
            name: "caend",
            author: "caend",
            version: 1,
            theme: {
                background: h("surface"),
                foreground: h("onSurface"),
                border: h("outlineVariant", "66"),
                muted: h("surfaceContainerHighest"),
                overlay: h("scrim", "8c"),
                overlay_foreground: h("onSurface"),
                muted_foreground: h("onSurfaceVariant"),
                secondary: h("surfaceContainerHigh"),
                secondary_hover: h("surfaceContainerHighest", "b3"),
                secondary_active: h("outlineVariant", "66"),
                primary: h("primary"),
                primary_foreground: h("onPrimary"),
                primary_hover: h("primary", "b3"),
                danger: h("error"),
                danger_foreground: h("onError"),
                danger_hover: h("error", "b3"),
                popover: h("surfaceContainer"),
                popover_foreground: h("onSurface"),
                progress_bar: h("primary"),
                selection: h("primary"),
                sidebar: h("surfaceContainerLow"),
                sidebar_accent: h("secondaryContainer"),
                sidebar_border: h("surfaceContainer"),
                title_bar_border: h("surfaceContainer"),
                table_head: h("surfaceContainerLow", "e6"),
                table_head_foreground: h("outline"),
                table_row_border: h("surfaceContainer", "b3"),
                table_hover: h("surfaceContainerHighest", "66"),
                table_active: h("primary", "33"),
                table_active_border: h("primary")
            }
        }, null, 2);
    }

    FileView {
        path: `${Paths.state}/scheme.json`
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                out.setText(root.build(text()));
            } catch (e) {
                console.warn("SonoraSync: cannot build theme:", e);
            }
        }
    }

    FileView {
        id: out

        path: `${root.configHome}/sonora/themes/caend.json`
        printErrors: false
    }
}
