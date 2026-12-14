pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.services

// Mic / camera / screen share in use; each icon slides in only while active
GridLayout {
    id: root

    required property int parentSpacing
    readonly property bool horizontal: Config.bar.position === "top" || Config.bar.position === "bottom"
    readonly property int shown: [Privacy.micActive, Privacy.cameraActive, Privacy.screenActive].filter(a => a).length

    property real gap: shown > 1 ? parentSpacing : 0

    flow: horizontal ? GridLayout.LeftToRight : GridLayout.TopToBottom
    rowSpacing: Math.round(gap)
    columnSpacing: Math.round(gap)

    Behavior on gap {
        Anim {
            type: Anim.SlowEffects
        }
    }

    PrivacyIcon {
        active: Privacy.micActive
        icon: "mic"
    }

    PrivacyIcon {
        active: Privacy.cameraActive
        icon: "videocam"
    }

    PrivacyIcon {
        active: Privacy.screenActive
        icon: "screen_share"
    }

    component PrivacyIcon: Item {
        id: entry

        required property bool active
        required property string icon
        // Size along the bar; animated so icons slide in and out
        property real size: active ? (root.horizontal ? glyph.implicitWidth : glyph.implicitHeight) : 0

        implicitWidth: root.horizontal ? Math.round(size) : glyph.implicitWidth
        implicitHeight: root.horizontal ? glyph.implicitHeight : Math.round(size)

        Behavior on size {
            Anim {
                type: Anim.SlowEffects
            }
        }

        MaterialIcon {
            id: glyph

            anchors.centerIn: parent

            scale: entry.active ? 1 : 0.5
            opacity: entry.active ? 1 : 0

            text: entry.icon
            color: Colours.palette.m3error
            fill: 1
            grade: 25

            Behavior on opacity {
                Anim {
                    type: Anim.DefaultEffects
                }
            }

            Behavior on scale {
                Anim {}
            }
        }
    }
}
