pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Services.Mpris
import Caelestia.Services

// Keeps BudsLink (earbud ANC/battery service) running while any Bluetooth device is connected,
// and resumes the player an earbud removal paused once both buds are back in.
// Does nothing if BudsLink isn't installed; ear detection needs BudsLink's logging enabled.
Scope {
    id: root

    // Player paused because a bud came out, resumed when both are back
    property MprisPlayer pausedByBuds: null
    property bool bothInEars: true
    // player -> ms timestamp it last stopped playing; the buds' own pause often lands before BudsLink logs the change
    property var stoppedAt: new Map()

    Binding {
        target: BudsLink
        property: "active"
        value: (Bluetooth.defaultAdapter?.enabled ?? false) && Bluetooth.devices.values.some(d => d.connected)
    }

    Connections {
        function onInEarChanged(): void {
            if (!BudsLink.inEarKnown) {
                root.pausedByBuds = null;
                root.bothInEars = true;
                return;
            }

            const both = BudsLink.leftInEar && BudsLink.rightInEar;
            if (both === root.bothInEars)
                return;
            root.bothInEars = both;

            if (!both) {
                const now = Date.now();
                const players = Mpris.players.values;
                const recent = players.filter(p => now - (root.stoppedAt.get(p) ?? 0) < 2000).sort((a, b) => root.stoppedAt.get(b) - root.stoppedAt.get(a));
                const playing = players.find(p => p.isPlaying && p.canPause);
                if (playing)
                    playing.pause();
                // Only a player we paused, or one the buds' firmware just paused
                root.pausedByBuds = playing ?? recent[0] ?? null;
            } else {
                const player = root.pausedByBuds;
                root.pausedByBuds = null;
                if (player && Mpris.players.values.includes(player) && !player.isPlaying && player.canPlay)
                    player.play();
            }
        }

        target: BudsLink
    }

    Instantiator {
        model: Mpris.players

        Connections {
            id: playerConn

            required property MprisPlayer modelData

            function onIsPlayingChanged(): void {
                if (!playerConn.modelData.isPlaying)
                    root.stoppedAt.set(playerConn.modelData, Date.now());
                else if (!root.bothInEars)
                    root.pausedByBuds = null; // something played while a bud was out: don't resume later
            }

            target: playerConn.modelData
        }
    }
}
