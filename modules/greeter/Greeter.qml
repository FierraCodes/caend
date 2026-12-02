pragma ComponentBehavior: Bound

import Quickshell

// caend login screen (greeter.qml, launched by caend-greeter under greetd). See docs/greeter.md
Scope {
    GreeterAuth {
        id: auth
    }

    Variants {
        model: Quickshell.screens

        GreeterSurface {
            required property ShellScreen modelData

            screen: modelData
            primary: modelData === Quickshell.screens[0]
            auth: auth
        }
    }
}
