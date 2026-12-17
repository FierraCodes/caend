import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia
import Caelestia.Config
import Caelestia.Services
import qs.components.misc
import qs.services
import qs.modules.nexus

Scope {
    id: root

    property bool launcherInterrupted
    // Walker is the spotlight when installed; otherwise the shell's own launcher (checked once at startup)
    property bool hasWalker
    readonly property bool hasFullscreen: Compositor.focusedHasFullscreen

    // Launcher modes Walker serves, as its Elephant provider names; the rest stay in the shell launcher
    readonly property var walkerProviders: ({
            clipboard: "clipboard",
            emoji: "symbols",
            symbol: "symbols",
            apps: "desktopapplications",
            math: "calc",
            web: "websearch",
            shell: "runner"
        })

    // Walker closes itself when opened again (close_when_open); the shell launcher must not stay open beside it
    function openWalker(provider: string): void {
        const screenState = ShellState.forActive();
        if (screenState)
            screenState.launcher = false;
        Quickshell.execDetached(provider ? ["walker", "-m", provider] : ["walker"]);
    }

    function toggleShellLauncher(): void {
        const screenState = ShellState.forActive();
        screenState.launcher = !screenState.launcher;
    }

    // Opens the launcher in a spotlight mode (e.g. "clipboard", "emoji"); pressing it again closes it
    function toggleLauncherMode(mode: string): void {
        if (hasFullscreen)
            return;
        const conf = GlobalConfig.launcher;
        const prefixes = {
            clipboard: conf.clipboardPrefix,
            emoji: conf.emojiPrefix,
            symbol: conf.symbolPrefix,
            keybind: conf.keybindPrefix,
            web: conf.webPrefix,
            shell: conf.shellPrefix,
            math: conf.mathPrefix,
            apps: conf.appPrefix,
            actions: conf.actionPrefix
        };
        if (!(mode in prefixes)) {
            console.warn(lc, `Launcher mode "${mode}" does not exist`);
            return;
        }
        if (hasWalker && mode in walkerProviders) {
            openWalker(walkerProviders[mode]);
            return;
        }
        const screenState = ShellState.forActive();
        if (screenState.launcher && screenState.launcherQuery === prefixes[mode]) {
            screenState.launcher = false;
            return;
        }
        screenState.launcherQuery = prefixes[mode];
        screenState.launcher = true;
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "nexus"
        description: "Open nexus"
        onPressed: WindowFactory.create()
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "sleep"
        description: "Suspend (then hibernate when available)"
        onPressed: SessionManager.suspendThenHibernate()
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "showall"
        description: "Toggle dashboard, utilities and osd (and the launcher when it is docked)"
        onPressed: {
            if (root.hasFullscreen)
                return;
            const v = ShellState.forActive();
            // A floating launcher would sit over the dashboard, so it is left out (and closed first, as
            // closing it hides hover-opened panels)
            const floating = GlobalConfig.launcher.floating;
            const show = !((v.launcher && !floating) || v.dashboard || v.osd || v.utilities);
            v.launcher = show && !floating;
            v.dashboard = v.osd = v.utilities = show;
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "dashboard"
        description: "Toggle dashboard"
        onPressed: {
            if (root.hasFullscreen)
                return;
            const screenState = ShellState.forActive();
            screenState.dashboard = !screenState.dashboard;
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "session"
        description: "Toggle session menu"
        onPressed: {
            if (root.hasFullscreen)
                return;
            const screenState = ShellState.forActive();
            screenState.session = !screenState.session;
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "launcher"
        description: "Toggle launcher"
        onPressed: {
            root.launcherInterrupted = false;
            if (Keybinds.open)
                Keybinds.superHeld = true;
        }
        onReleased: {
            if (Keybinds.open) {
                Keybinds.superHeld = false; // SUPER is a cheatsheet layer key while it is open
                return;
            }
            if (!root.launcherInterrupted && !root.hasFullscreen) {
                if (root.hasWalker)
                    root.openWalker("");
                else
                    root.toggleShellLauncher();
            }
            root.launcherInterrupted = false;
        }
    }

    // The shell's own launcher (wallpapers, schemes, actions), also when Walker is the spotlight
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "shellLauncher"
        description: "Toggle the shell launcher"
        onPressed: {
            if (!root.hasFullscreen)
                root.toggleShellLauncher();
        }
    }

    Process {
        running: true
        command: ["sh", "-c", "command -v walker"]
        onExited: code => root.hasWalker = code === 0
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "cheatsheet"
        description: "Toggle keybind cheatsheet"
        onPressed: Keybinds.open = !Keybinds.open
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "clipboard"
        description: "Toggle clipboard history in the launcher"
        onPressed: root.toggleLauncherMode("clipboard")
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "emoji"
        description: "Toggle emoji picker in the launcher"
        onPressed: root.toggleLauncherMode("emoji")
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "launcherInterrupt"
        description: "Interrupt launcher keybind"
        onPressed: root.launcherInterrupted = true
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "sidebar"
        description: "Toggle sidebar"
        onPressed: {
            if (root.hasFullscreen)
                return;
            const screenState = ShellState.forActive();
            if (!screenState || !Config.forScreen(screenState.modelData.name).sidebar.enabled)
                return;
            screenState.sidebar = !screenState.sidebar;
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "aichat"
        description: "Toggle AI chat"
        onPressed: {
            if (root.hasFullscreen || !GlobalConfig.ai.enabled)
                return;
            const screenState = ShellState.forActive();
            screenState.aichat = !screenState.aichat;
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "utilities"
        description: "Toggle utilities"
        onPressed: {
            if (root.hasFullscreen)
                return;
            const screenState = ShellState.forActive();
            screenState.utilities = !screenState.utilities;
        }
    }

    IpcHandler {
        function toggle(drawer: string): void {
            if (list().split("\n").includes(drawer)) {
                if (root.hasFullscreen && ["launcher", "session", "dashboard"].includes(drawer))
                    return;
                const screenState = ShellState.forActive();
                screenState[drawer] = !screenState[drawer];
            } else {
                console.warn(lc, `Drawer "${drawer}" does not exist`);
            }
        }

        function list(): string {
            const screenState = ShellState.forActive();
            return Object.keys(screenState).filter(k => typeof screenState[k] === "boolean").join("\n");
        }

        function isOpen(drawer: string): string {
            const screenState = ShellState.forActive();
            if (typeof screenState[drawer] !== "boolean")
                return "unknown";
            return screenState[drawer] ? "1" : "0";
        }

        target: "drawers"
    }

    IpcHandler {
        function toggle(mode: string): void {
            root.toggleLauncherMode(mode);
        }

        target: "launcher"
    }

    IpcHandler {
        function open(): void {
            WindowFactory.create();
        }

        target: "nexus"
    }

    IpcHandler {
        function sleep(): void {
            SessionManager.suspendThenHibernate();
        }

        target: "session"
    }

    IpcHandler {
        function info(title: string, message: string, icon: string): void {
            Toaster.toast(title, message, icon, Toast.Info);
        }

        function success(title: string, message: string, icon: string): void {
            Toaster.toast(title, message, icon, Toast.Success);
        }

        function warn(title: string, message: string, icon: string): void {
            Toaster.toast(title, message, icon, Toast.Warning);
        }

        function error(title: string, message: string, icon: string): void {
            Toaster.toast(title, message, icon, Toast.Error);
        }

        target: "toaster"
    }

    LoggingCategory {
        id: lc

        name: "caelestia.qml.shortcuts"
        defaultLogLevel: LoggingCategory.Info
    }
}
