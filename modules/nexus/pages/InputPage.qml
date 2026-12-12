import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property list<MenuItem> accelItems: [
        MenuItem {
            text: Tr.trCtx("Default", "pointer acceleration")
            value: ""
        },
        MenuItem {
            text: Tr.tr("Adaptive")
            value: "adaptive"
        },
        MenuItem {
            text: Tr.tr("Flat")
            value: "flat"
        }
    ]

    // One for each value of Hyprland's input:follow_mouse
    readonly property list<MenuItem> focusItems: [
        MenuItem {
            text: Tr.tr("Click to focus")
            value: 0
        },
        MenuItem {
            text: Tr.tr("Follow mouse")
            value: 1
        },
        MenuItem {
            text: Tr.tr("Hover, keyboard on click")
            value: 2
        },
        MenuItem {
            text: Tr.tr("Separate")
            value: 3
        }
    ]

    title: Tr.tr("Input")

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        StyledText {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.padding.large
            visible: !HyprInput.supported
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: Tr.tr("Input settings are only available on Hyprland")
            color: Colours.palette.m3outline
            font: Tokens.font.body.medium
        }

        ColumnLayout {
            Layout.fillWidth: true
            visible: HyprInput.supported
            spacing: Tokens.spacing.extraSmall / 2

            // Keyboard
            SectionHeader {
                first: true
                text: Tr.tr("Keyboard")
            }

            TextFieldRow {
                first: true
                label: Tr.tr("Layouts")
                subtext: Tr.tr("XKB layouts, comma separated (e.g. us,de)")
                value: HyprInput.getString("input:kb_layout")
                placeholderText: "us"
                onEditingFinished: value => HyprInput.set("input:kb_layout", value)
            }

            TextFieldRow {
                label: Tr.tr("Variants")
                subtext: Tr.tr("One per layout, comma separated (e.g. ,nodeadkeys)")
                value: HyprInput.getString("input:kb_variant")
                onEditingFinished: value => HyprInput.set("input:kb_variant", value)
            }

            TextFieldRow {
                label: Tr.tr("Options")
                subtext: Tr.tr("XKB options (e.g. grp:alt_shift_toggle,caps:escape)")
                value: HyprInput.getString("input:kb_options")
                onEditingFinished: value => HyprInput.set("input:kb_options", value)
            }

            StepperRow {
                label: Tr.tr("Repeat rate")
                subtext: Tr.tr("Repeats per second while a key is held")
                value: HyprInput.getNumber("input:repeat_rate", 25)
                from: 1
                to: 200
                stepSize: 5
                onMoved: v => HyprInput.set("input:repeat_rate", Math.round(v))
            }

            StepperRow {
                label: Tr.tr("Repeat delay")
                // TRANSLATORS: ms is the millisecond unit, leave it untranslated
                subtext: Tr.tr("Time before a held key starts repeating (ms)")
                value: HyprInput.getNumber("input:repeat_delay", 600)
                from: 100
                to: 2000
                stepSize: 50
                onMoved: v => HyprInput.set("input:repeat_delay", Math.round(v))
            }

            ToggleRow {
                last: true
                text: Tr.tr("Num Lock on start")
                subtext: Tr.tr("Turn Num Lock on when you log in")
                checked: HyprInput.getBool("input:numlock_by_default")
                onToggled: HyprInput.set("input:numlock_by_default", checked)
            }

            // Mouse
            SectionHeader {
                text: Tr.tr("Mouse")
            }

            StepperRow {
                first: true
                label: Tr.tr("Sensitivity")
                subtext: Tr.tr("Pointer speed, from -1 (slowest) to 1 (fastest)")
                value: HyprInput.getNumber("input:sensitivity", 0)
                from: -1
                to: 1
                stepSize: 0.1
                onMoved: v => HyprInput.set("input:sensitivity", v)
            }

            SelectRow {
                label: Tr.tr("Acceleration")
                subtext: Tr.tr("How pointer speed scales with movement")
                menuItems: root.accelItems
                active: root.accelItems.find(i => i.value === HyprInput.getString("input:accel_profile")) ?? root.accelItems[0]
                onSelected: item => {
                    // Hyprland rejects an empty profile, so Default means dropping our override
                    if (item.value)
                        HyprInput.set("input:accel_profile", item.value);
                    else
                        HyprInput.unset("input:accel_profile");
                }
            }

            StepperRow {
                label: Tr.tr("Scroll speed")
                subtext: Tr.tr("Scroll multiplier for mice")
                value: HyprInput.getNumber("input:scroll_factor", 1)
                from: 0.1
                to: 10
                stepSize: 0.1
                onMoved: v => HyprInput.set("input:scroll_factor", v)
            }

            ToggleRow {
                text: Tr.tr("Natural scrolling")
                subtext: Tr.tr("Content follows the wheel, like a touchscreen")
                checked: HyprInput.getBool("input:natural_scroll")
                onToggled: HyprInput.set("input:natural_scroll", checked)
            }

            ToggleRow {
                text: Tr.tr("Left-handed")
                subtext: Tr.tr("Swap the left and right buttons")
                checked: HyprInput.getBool("input:left_handed")
                onToggled: HyprInput.set("input:left_handed", checked)
            }

            SelectRow {
                last: true
                label: Tr.tr("Window focus")
                subtext: Tr.tr("How moving the pointer focuses windows")
                menuItems: root.focusItems
                active: root.focusItems.find(i => i.value === HyprInput.getNumber("input:follow_mouse", 1)) ?? null
                onSelected: item => HyprInput.set("input:follow_mouse", item.value)
            }

            // Touchpad
            SectionHeader {
                text: Tr.tr("Touchpad")
            }

            ToggleRow {
                first: true
                text: Tr.tr("Tap to click")
                subtext: Tr.tr("Tap with 1, 2 or 3 fingers for left, right or middle click")
                checked: HyprInput.getBool("input:touchpad:tap-to-click")
                onToggled: HyprInput.set("input:touchpad:tap-to-click", checked)
            }

            ToggleRow {
                text: Tr.tr("Tap and drag")
                subtext: Tr.tr("Double tap and hold to drag")
                checked: HyprInput.getBool("input:touchpad:tap-and-drag")
                onToggled: HyprInput.set("input:touchpad:tap-and-drag", checked)
            }

            ToggleRow {
                text: Tr.tr("Natural scrolling")
                subtext: Tr.tr("Content follows your fingers")
                checked: HyprInput.getBool("input:touchpad:natural_scroll")
                onToggled: HyprInput.set("input:touchpad:natural_scroll", checked)
            }

            StepperRow {
                label: Tr.tr("Scroll speed")
                subtext: Tr.tr("Scroll multiplier for the touchpad")
                value: HyprInput.getNumber("input:touchpad:scroll_factor", 1)
                from: 0.1
                to: 10
                stepSize: 0.1
                onMoved: v => HyprInput.set("input:touchpad:scroll_factor", v)
            }

            ToggleRow {
                text: Tr.tr("Disable while typing")
                subtext: Tr.tr("Ignore the touchpad while you type")
                checked: HyprInput.getBool("input:touchpad:disable_while_typing")
                onToggled: HyprInput.set("input:touchpad:disable_while_typing", checked)
            }

            ToggleRow {
                text: Tr.tr("Click with fingers")
                subtext: Tr.tr("Press with 1, 2 or 3 fingers for left, right or middle click")
                checked: HyprInput.getBool("input:touchpad:clickfinger_behavior")
                onToggled: HyprInput.set("input:touchpad:clickfinger_behavior", checked)
            }

            ToggleRow {
                last: true
                text: Tr.tr("Middle click emulation")
                subtext: Tr.tr("Press left and right together for a middle click")
                checked: HyprInput.getBool("input:touchpad:middle_button_emulation")
                onToggled: HyprInput.set("input:touchpad:middle_button_emulation", checked)
            }

            SectionHeader {
                text: Tr.tr("Reset")
            }

            RowButton {
                first: true
                last: true
                icon: "restart_alt"
                text: Tr.tr("Reset to defaults")
                subtext: Tr.tr("Drop the changes made here and reload the Hyprland config")
                disabled: !Object.keys(HyprInput.saved).length
                onClicked: HyprInput.reset()
            }
        }
    }
}
