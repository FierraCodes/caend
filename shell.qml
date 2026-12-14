//@ pragma Env QS_CRASHREPORT_URL=https://github.com/caelestia-dots/shell/issues/new?template=crash.yml
//@ pragma DefaultEnv QS_NO_RELOAD_POPUP=1
//@ pragma DefaultEnv QS_DROP_EXPENSIVE_FONTS=1
//@ pragma DefaultEnv QSG_RENDER_LOOP=threaded
//@ pragma DefaultEnv QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000
//@ pragma DefaultEnv QT_IM_MODULES=wayland;fcitx
// Pin Qt's FFmpeg hw codecs: by default it probes every type (CUDA first), which loads the NVIDIA driver
// into the shell and keeps a hybrid laptop's dGPU awake. VAAPI is tried first, CUDA stays as a fallback.
//@ pragma DefaultEnv QT_FFMPEG_DECODING_HW_DEVICE_TYPES=vaapi,cuda
//@ pragma DefaultEnv QT_FFMPEG_ENCODING_HW_DEVICE_TYPES=vaapi,cuda

import QtQuick
import Quickshell
import Caelestia.Config
import qs.services
import qs.modules.areapicker
import qs.modules.background
import qs.modules.cheatsheet
import qs.modules.drawers
import qs.modules.lock
import qs.modules.lockosd
import qs.modules.networkprompt
import qs.modules.polkit
import qs.daemons

ShellRoot {
    id: root

    settings.watchFiles: true

    Component.onCompleted: {
        // Force certain singletons to load on shell init instead of lazily
        Notifs;
        Players;
        Brightness;
        SpecialApps; // Registers its IPC handler
        Fcitx; // Registers its IPC handler
        Weather.reload();

        if (GlobalConfig.utilities.vpn.enabled)
            VPN;
        if (Compositor.isHyprland || Compositor.isNiri)
            Monitors; // Restores saved output layouts on start and hotplug
    }

    FontLoader {
        source: Quickshell.shellPath("assets/google-sans-flex/GoogleSansFlex-VariableFont_GRAD,ROND,opsz,slnt,wdth,wght.ttf")
    }

    Binding {
        target: ShellState
        property: "shellRoot"
        value: root
    }

    // Modules
    Background {}
    Drawers {}
    AreaPicker {}
    LockOsd {}

    Loader {
        active: GlobalConfig.lock.enabled
        sourceComponent: Lock {}
    }
    Polkit {}
    NetworkPrompt {}
    Cheatsheet {}

    // Daemons
    Shortcuts {}
    BatteryMonitor {}
    GameMode {}
    AntiFlashbang {}
    GreeterSync {}
    SonoraSync {}
    BudsLinkHold {}
    IdleInhibit {}
    IdleMonitors {}
}
