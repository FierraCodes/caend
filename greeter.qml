//@ pragma DefaultEnv QS_NO_RELOAD_POPUP=1
//@ pragma DefaultEnv QS_DROP_EXPENSIVE_FONTS=1
//@ pragma DefaultEnv QSG_RENDER_LOOP=threaded

// caend login screen entry point: `qs -p <shell dir>/greeter.qml`, run by caend-greeter under greetd
import QtQuick
import Quickshell
import qs.modules.greeter

ShellRoot {
    settings.watchFiles: false

    FontLoader {
        source: Quickshell.shellPath("assets/google-sans-flex/GoogleSansFlex-VariableFont_GRAD,ROND,opsz,slnt,wdth,wght.ttf")
    }

    Greeter {}
}
