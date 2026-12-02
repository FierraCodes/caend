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
    readonly property string flatpakConfig: `${Paths.home}/.var/app/io.github.nolight132.sonora/config/sonora`
    property string theme
    property bool flatpak

    function write(): void {
        if (!theme)
            return;
        out.setText(theme);
        if (flatpak)
            flatpakOut.setText(theme);
    }

    onThemeChanged: write()
    onFlatpakChanged: write()

    function build(text: string): string {
        const c = JSON.parse(text).colours;
        const h = (name, alpha) => `#${c[name]}${alpha ?? ""}`;
        // `base` with `amount` of `tint` mixed in, so surfaces carry the scheme's hue
        const mix = (base, tint, amount) => {
            const ch = (s, i) => parseInt(s.slice(i, i + 2), 16);
            const out = [0, 2, 4].map(i => Math.round(ch(c[base], i) * (1 - amount) + ch(c[tint], i) * amount));
            return `#${out.map(v => v.toString(16).padStart(2, "0")).join("")}`;
        };
        return JSON.stringify({
            name: "caend",
            author: "caend",
            version: 1,
            theme: {
                background: mix("surface", "tertiary_paletteKeyColor", 0.1),
                foreground: h("onSurface"),
                border: h("outlineVariant", "99"),
                muted: h("secondaryContainer"),
                overlay: h("scrim", "8c"),
                overlay_foreground: h("onSurface"),
                muted_foreground: h("onSurfaceVariant"),
                secondary: h("secondaryContainer"),
                secondary_hover: h("primaryContainer", "b3"),
                secondary_active: h("primaryContainer"),
                primary: h("primary"),
                primary_foreground: h("onPrimary"),
                primary_hover: h("primary", "cc"),
                danger: h("error"),
                danger_foreground: h("onError"),
                danger_hover: h("error", "cc"),
                popover: mix("surfaceContainerHigh", "primary", 0.08),
                popover_foreground: h("onSurface"),
                progress_bar: h("primary"),
                selection: h("tertiary"),
                sidebar: mix("surfaceContainer", "primary", 0.08),
                sidebar_accent: h("primaryContainer"),
                sidebar_border: h("outlineVariant", "66"),
                title_bar_border: h("outlineVariant", "66"),
                table_head: `${mix("surfaceContainer", "primary", 0.08)}e6`,
                table_head_foreground: h("tertiary"),
                table_row_border: h("outlineVariant", "66"),
                table_hover: h("secondaryContainer", "99"),
                table_active: h("primaryContainer"),
                table_active_border: h("primary"),
                status_error: h("error"),
                status_success: h("success"),
                status_warning: h("tertiary"),
                status_info: h("secondary")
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
                root.theme = root.build(text());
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

    // The Flatpak build keeps its config in its sandbox. Only write there once it has run,
    // so non-Flatpak setups don't get an empty ~/.var/app folder.
    // shortcut: a Flatpak first run after shell start is only seen on the next shell restart.
    FileView {
        path: `${root.flatpakConfig}/settings.json`
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.flatpak = true
    }

    FileView {
        id: flatpakOut

        path: `${root.flatpakConfig}/themes/caend.json`
        printErrors: false
    }
}
