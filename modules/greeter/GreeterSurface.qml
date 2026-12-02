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
    // Only one screen takes the keyboard; the others just show the wallpaper
    required property bool primary

    // The lock components read these from their `lock`
    readonly property GreeterAuth pam: auth
    readonly property bool unlocking: auth.launching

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

        visible: root.primary
        color: Colours.tPalette.m3surface
        radius: Tokens.rounding.extraLarge * 1.5
        opacity: root.auth.launching ? 0 : 1
        scale: root.auth.launching ? 0.8 : 1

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

            StyledText {
                Layout.alignment: Qt.AlignHCenter
                text: root.auth.user?.displayName ?? Tr.tr("No users")
                color: Colours.palette.m3onSurface
                font: Tokens.font.title.builders.large.weight(Font.DemiBold).build()
            }

            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: Tokens.spacing.medium

                IconTextButton {
                    visible: root.auth.users.length > 1
                    type: IconButton.Tonal
                    icon: "person"
                    text: Tr.tr("Switch user")
                    onClicked: root.auth.cycleUser()
                }

                IconTextButton {
                    type: IconButton.Tonal
                    icon: "desktop_windows"
                    text: root.auth.session?.name ?? Tr.tr("No sessions")
                    onClicked: root.auth.cycleSession()
                }

                IconButton {
                    type: IconButton.Tonal
                    icon: Config.session.icons.reboot
                    onClicked: Quickshell.execDetached(["systemctl", "reboot"])
                }

                IconButton {
                    type: IconButton.Tonal
                    icon: Config.session.icons.shutdown
                    onClicked: Quickshell.execDetached(["systemctl", "poweroff"])
                }
            }
        }
    }
}
