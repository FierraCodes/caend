pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Multimedia
import qs.components
import qs.components.containers
import qs.components.controls
import qs.services
import qs.modules.lock

StyledWindow {
    id: root

    required property GreeterAuth auth
    // Every screen shows the card (same state), only this one takes the keyboard
    required property bool primary

    // The lock components read these from their `lock`
    readonly property GreeterAuth pam: auth
    readonly property bool unlocking: auth.launching
    // Lay the lock's center out at full size; the card is scaled down as a whole to fit short screens instead,
    // since shrinking the center's width alone clips the password placeholder
    readonly property real centerScale: 1
    // Shown by the lock's Center between the picture and the password field
    readonly property Component userPicker: Component {
        ColumnLayout {
            spacing: 0

            StyledText {
                Layout.alignment: Qt.AlignHCenter
                visible: root.auth.users.length === 0
                text: Tr.tr("No users")
                color: Colours.palette.m3onSurface
                font: Tokens.font.title.builders.large.weight(Font.DemiBold).build()
            }

            // User picker: a dropdown of the accounts (even a lone one, so it's clear who logs in)
            SplitButton {
                id: userPicker

                Layout.alignment: Qt.AlignHCenter
                visible: root.auth.users.length > 0

                type: SplitButton.Tonal
                active: menuItems[root.auth.userIndex] ?? null
                menu.onItemSelected: item => root.auth.selectUser((item as UserItem).index)
                menuItems: userList.instances
                stateLayer.disabled: true
                // The menu sits on the window over the layered card and wallpaper: drawn on its own (Menu drops its
                // layer once fully open) it vanished behind them on the login screen, so keep it layered and on top
                menu.layer.enabled: true
                menu.z: 1

                // Menu writes `active` on a click, replacing the binding above; follow later index changes too
                Connections {
                    function onUserIndexChanged(): void {
                        userPicker.active = userPicker.menuItems[root.auth.userIndex] ?? null;
                    }

                    target: root.auth
                }

                Variants {
                    id: userList

                    model: root.auth.users

                    UserItem {}
                }
            }
        }
    }

    name: "greeter"
    anchors.top: true
    anchors.bottom: true
    anchors.left: true
    anchors.right: true
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: primary ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    color: Colours.palette.m3surface

    Item {
        anchors.fill: parent

        layer.enabled: true
        layer.effect: MultiEffect {
            autoPaddingEnabled: false
            blurEnabled: true
            blur: 1
            blurMax: 64
            blurMultiplier: 1
        }

        Visual {
            anchors.fill: parent
            source: Wallpapers.current
            playing: true
        }
    }

    StyledRect {
        id: card

        anchors.centerIn: parent
        implicitWidth: column.implicitWidth + Tokens.padding.extraLargeIncreased * 2
        implicitHeight: column.implicitHeight + Tokens.padding.extraLargeIncreased * 2

        color: Colours.tPalette.m3surface
        radius: Tokens.rounding.extraLarge * 1.5
        opacity: root.auth.launching ? 0 : 1
        scale: Math.min(1, root.height * 0.85 / implicitHeight) * (root.auth.launching ? 0.8 : 1)

        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            blurMax: 15
            shadowColor: Qt.alpha(Colours.palette.m3shadow, 0.7)
        }

        Behavior on opacity {
            Anim {
                type: Anim.StandardLarge
            }
        }

        Behavior on scale {
            Anim {
                type: Anim.StandardLarge
            }
        }

        ColumnLayout {
            id: column

            anchors.centerIn: parent
            spacing: Tokens.spacing.large

            Center {
                Layout.fillHeight: false
                lock: root
            }

            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: Tokens.spacing.medium

                IconTextButton {
                    type: IconButton.Tonal
                    icon: "desktop_windows"
                    text: root.auth.session?.name ?? Tr.tr("No sessions")
                    onClicked: root.auth.cycleSession()
                }

                // Armed by a click, run after the next successful login (password or face); click again to cancel
                IconButton {
                    type: IconButton.Tonal
                    internalChecked: root.auth.pendingPowerName === Tr.tr("restart")
                    icon: Config.session.icons.reboot
                    onClicked: root.auth.armPower(["systemctl", "reboot"], Tr.tr("restart"))
                }

                IconButton {
                    type: IconButton.Tonal
                    internalChecked: root.auth.pendingPowerName === Tr.tr("shut down")
                    icon: Config.session.icons.shutdown
                    onClicked: root.auth.armPower(["systemctl", "poweroff"], Tr.tr("shut down"))
                }
            }
        }
    }

    component UserItem: MenuItem {
        required property var modelData
        readonly property int index: root.auth.users.indexOf(modelData)

        icon: index === root.auth.userIndex ? "check" : ""
        activeIcon: "person"
        text: modelData.displayName
    }
}
