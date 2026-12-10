import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Caelestia.Services

// Keeps BudsLink (earbud ANC/battery service) running while any Bluetooth device is connected,
// so the audio popout has its controls ready. Does nothing if BudsLink isn't installed.
Scope {
    Binding {
        target: BudsLink
        property: "active"
        value: (Bluetooth.defaultAdapter?.enabled ?? false) && Bluetooth.devices.values.some(d => d.connected)
    }
}
