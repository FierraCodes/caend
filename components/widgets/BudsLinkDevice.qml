pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Services
import qs.components
import qs.components.controls
import qs.services

// One earbud's BudsLink widget data: batteries, noise control, the visible options box
ColumnLayout {
    id: root

    required property var modelData
    readonly property var config: modelData.config
    readonly property var props: modelData.state
    readonly property int box: props.optionsBoxVisible ?? 0

    readonly property string batteryText: {
        const dual = !!config.battery2Icon;
        const labels = [dual ? Tr.trCtx("L", "left earbud") : "", dual ? Tr.trCtx("R", "right earbud") : "", Tr.trCtx("Case", "earbud case")];
        const parts = [];
        for (let i = 1; i <= 3; i++) {
            const level = props[`battery${i}Level`] ?? 0;
            const status = props[`battery${i}Status`] ?? "";
            // Absent or unknown batteries are "disconnected" / "not-reported"; 0% is still a real reading
            if (status !== "charging" && status !== "discharging")
                continue;
            parts.push(`${labels[i - 1]} ${level}%${status === "charging" ? "+" : ""}`.trim());
        }
        return parts.join(" · ");
    }

    function act(action: string, value: int): void {
        BudsLink.uiAction(modelData.path, action, value);
    }

    // BudsLink's own bbm-*-symbolic icon names mapped to Material Symbols; "" falls back to text buttons
    function materialIcon(name: string): string {
        const map = {
            "bbm-anc-off-symbolic": "noise_control_off",
            "bbm-anc-on-symbolic": "noise_control_on",
            "bbm-transperancy-symbolic": "hearing",
            "bbm-adaptive-symbolic": "noise_aware",
            "bbm-anc-wind-symbolic": "air",
            "bbm-ca-on-symbolic": "record_voice_over",
            "bbm-ca-off-symbolic": "voice_over_off",
            "bbm-spatial-off-symbolic": "spatial_audio_off",
            "bbm-spatial-still-symbolic": "spatial_audio",
            "bbm-spatial-motion-symbolic": "spatial_tracking",
            "bbm-eq-symbolic": "equalizer",
            "bbm-mode-aware-symbolic": "noise_aware",
            "bbm-mode-commute-symbolic": "commute",
            "bbm-mode-focus-symbolic": "center_focus_strong",
            "bbm-mode-home-symbolic": "home",
            "bbm-mode-immersion-symbolic": "surround_sound",
            "bbm-mode-music-symbolic": "music_note",
            "bbm-mode-outdoor-symbolic": "park",
            "bbm-mode-quiet-symbolic": "volume_off",
            "bbm-mode-relax-symbolic": "spa",
            "bbm-mode-run-symbolic": "directions_run",
            "bbm-mode-walk-symbolic": "directions_walk",
            "bbm-mode-work-symbolic": "work",
            "bbm-mode-workout-symbolic": "fitness_center"
        };
        return map[name] ?? "";
    }

    // config[prefix + "1" + suffix] .. [prefix + "4" + suffix], "" where unset
    function names(prefix: string, suffix: string): list<string> {
        const out = [];
        for (let i = 1; i <= 4; i++)
            out.push(config[`${prefix}${i}${suffix}`] ?? "");
        return out;
    }

    spacing: Tokens.spacing.small

    RowLayout {
        spacing: Tokens.spacing.small

        StyledText {
            Layout.fillWidth: true
            text: root.modelData.alias
            elide: Text.ElideRight
            font: Tokens.font.body.builders.medium.weight(Font.Medium).build()
        }

        StyledText {
            text: root.batteryText
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.body.small
        }
    }

    Choice {
        title: root.config.toggle1Title ?? ""
        options: root.names("toggle1Button", "Name")
        icons: root.names("toggle1Button", "Icon").map(i => root.materialIcon(i))
        current: root.props.toggle1State ?? 0
        visible: !!root.props.toggle1Visible
        onPicked: i => root.act("toggle1State", i)
    }

    Choice {
        title: root.config.toggle2Title ?? ""
        options: root.names("toggle2Button", "Name")
        icons: root.names("toggle2Button", "Icon").map(i => root.materialIcon(i))
        current: root.props.toggle2State ?? 0
        visible: !!root.props.toggle2Visible
        onPicked: i => root.act("toggle2State", i)
    }

    Repeater {
        model: root.box > 0 ? root.config[`optionsBox${root.box}`] ?? [] : []

        Loader {
            id: widget

            required property string modelData
            readonly property string key: `box${root.box}`

            Layout.fillWidth: true
            sourceComponent: modelData === "slider" ? slider : modelData === "check-button" ? checks : modelData === "radio-button" ? radios : null

            Component {
                id: slider

                ColumnLayout {
                    spacing: Tokens.spacing.extraSmall

                    StyledText {
                        text: root.config[`${widget.key}SliderTitle`] ?? ""
                        color: Colours.palette.m3onSurfaceVariant
                        font: Tokens.font.body.small
                    }

                    StyledSlider {
                        Layout.fillWidth: true
                        implicitHeight: Tokens.padding.medium * 3
                        interactionOnMove: false
                        value: (root.props[`${widget.key}SliderValue`] ?? 0) / 100
                        onInteraction: v => root.act(`${widget.key}SliderValue`, Math.round(v * 100))
                    }
                }
            }

            Component {
                id: checks

                ColumnLayout {
                    spacing: Tokens.spacing.small

                    Repeater {
                        model: root.config[`${widget.key}CheckButton`] ?? []

                        RowLayout {
                            id: check

                            required property string modelData
                            required property int index
                            readonly property string action: `${widget.key}CheckButton${index + 1}State`

                            StyledText {
                                Layout.fillWidth: true
                                text: check.modelData
                                elide: Text.ElideRight
                            }

                            StyledSwitch {
                                checked: root.props[check.action] === 1
                                onToggled: root.act(check.action, checked ? 1 : 0)
                            }
                        }
                    }
                }
            }

            Component {
                id: radios

                Choice {
                    title: root.config[`${widget.key}RadioTitle`] ?? ""
                    options: root.config[`${widget.key}RadioButton`] ?? []
                    current: root.props[`${widget.key}RadioButtonState`] ?? 0
                    onPicked: i => root.act(`${widget.key}RadioButtonState`, i)
                }
            }
        }
    }

    // Title plus one button per non-empty option; current and picked are 1-based like BudsLink's state.
    // Icon buttons when every option has a known icon, with the selected option's name in the title.
    component Choice: ColumnLayout {
        id: choice

        property string title
        property list<string> options
        property list<string> icons
        property int current
        readonly property bool iconOnly: options.some(o => o !== "") && options.every((o, i) => o === "" || (icons[i] ?? "") !== "")

        signal picked(index: int)

        Layout.fillWidth: true
        spacing: Tokens.spacing.extraSmall

        StyledText {
            readonly property string selected: choice.iconOnly ? choice.options[choice.current - 1] ?? "" : ""

            visible: text !== ""
            text: [choice.title, selected].filter(t => t !== "").join(" · ")
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.body.small
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            Repeater {
                model: choice.iconOnly ? [] : choice.options

                TextButton {
                    required property string modelData
                    required property int index

                    Layout.fillWidth: true
                    visible: modelData !== ""
                    type: TextButton.Tonal
                    checked: choice.current === index + 1
                    text: modelData
                    label.elide: Text.ElideRight
                    label.width: Math.min(label.implicitWidth, width - horizontalPadding * 2)
                    onClicked: choice.picked(index + 1)
                }
            }

            Repeater {
                model: choice.iconOnly ? choice.options : []

                IconButton {
                    required property string modelData
                    required property int index

                    Layout.fillWidth: true
                    visible: modelData !== ""
                    type: IconButton.Tonal
                    checked: choice.current === index + 1
                    icon: choice.icons[index]
                    onClicked: choice.picked(index + 1)

                    Accessible.role: Accessible.Button
                    Accessible.name: modelData
                    ToolTip.visible: hovered
                    ToolTip.text: modelData
                }
            }
        }
    }
}
