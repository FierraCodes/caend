pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Services.UPower
import Caelestia.Config
import Caelestia.Services
import Caelestia.I18n
import qs.components
import qs.services
import qs.utils

Column {
    id: root

    function formatSeconds(s: int): string {
        const day = Math.floor(s / 86400);
        const hr = Math.floor(s / 3600) % 24;
        const min = Math.floor(s / 60) % 60;

        let comps = [];
        if (day > 0)
            comps.push(Tr.trN("%n day", "%n days", day));
        if (hr > 0)
            comps.push(Tr.trN("%n hour", "%n hours", hr));
        if (min > 0)
            comps.push(Tr.trN("%n min", "%n mins", min));

        return comps.join(Tr.trCtx(", ", "duration component separator"));
    }

    function powerProfileToString(p: int): string {
        switch (p) {
        case PowerProfile.Balanced:
            return Tr.trCtx("Balanced", "power profile");
        case PowerProfile.Performance:
            return Tr.trCtx("Performance", "power profile");
        case PowerProfile.PowerSaver:
            return Tr.trCtx("Power saver", "power profile");
        default:
            return Tr.trCtx("Unknown", "power profile");
        }
    }

    function perfDegradationToString(p: int): string {
        switch (p) {
        case PerformanceDegradationReason.HighTemperature:
            return Tr.tr("The device is too hot");
        case PerformanceDegradationReason.LapDetected:
            return Tr.tr("The device is on a lap");
        default:
            return Tr.tr("Unknown reason");
        }
    }

    function deviceIcon(type: int): string {
        switch (type) {
        case UPowerDeviceType.Mouse:
            return "mouse";
        case UPowerDeviceType.Keyboard:
            return "keyboard";
        case UPowerDeviceType.Headset:
        case UPowerDeviceType.Headphones:
            return "headphones";
        case UPowerDeviceType.GamingInput:
            return "sports_esports";
        case UPowerDeviceType.Phone:
            return "smartphone";
        case UPowerDeviceType.Tablet:
            return "tablet";
        case UPowerDeviceType.Pen:
            return "stylus";
        case UPowerDeviceType.Speakers:
            return "speaker";
        case UPowerDeviceType.Wearable:
            return "watch";
        default:
            return "devices_other";
        }
    }

    // Peripherals UPower knows (Bluetooth/BLE, Logitech receivers...) plus the hidraw ones.
    // Called from the Repeater's binding, so it re-runs when any device or reading changes.
    function peripherals(): var {
        const rows = [];
        for (const d of UPower.devices.values) {
            if (d.powerSupply || !d.isPresent || d.type === UPowerDeviceType.LinePower)
                continue;
            rows.push({
                icon: root.deviceIcon(d.type),
                name: d.model || UPowerDeviceType.toString(d.type),
                percent: Math.round(d.percentage * 100),
                charging: d.state === UPowerDeviceState.Charging,
                wired: false
            });
        }
        for (const d of HidBattery.devices) {
            rows.push({
                icon: "mouse",
                name: Tr.tr("Mouse"),
                percent: d.percent,
                charging: d.charging,
                wired: d.wired
            });
        }
        return rows;
    }

    spacing: Tokens.spacing.medium
    width: Tokens.sizes.bar.batteryWidth

    Row {
        id: laptop

        spacing: Tokens.spacing.small

        MaterialIcon {
            id: laptopIcon

            anchors.verticalCenter: parent.verticalCenter
            text: UPower.displayDevice.isLaptopBattery ? "laptop" : "desktop_windows"
        }

        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, root.width - laptopIcon.implicitWidth - laptopBattery.implicitWidth - laptop.spacing * 2)
            elide: Text.ElideRight
            text: UPower.displayDevice.isLaptopBattery ? Tr.trCtx("Remaining: %1%", "battery remaining").arg(Math.round(UPower.displayDevice.percentage * 100)) : Tr.tr("No battery detected")
        }

        MaterialIcon {
            id: laptopBattery

            readonly property int percent: Math.round(UPower.displayDevice.percentage * 100)

            anchors.verticalCenter: parent.verticalCenter
            visible: UPower.displayDevice.isLaptopBattery
            text: Icons.getBatteryIcon(percent / 100, !UPower.onBattery)
            color: UPower.onBattery && percent <= 20 ? Colours.palette.m3error : Colours.palette.m3onSurfaceVariant
        }
    }

    Row {
        id: status

        spacing: Tokens.spacing.small

        MaterialIcon {
            id: statusIcon

            anchors.verticalCenter: parent.verticalCenter
            text: {
                const dev = UPower.displayDevice;
                if (!dev.isLaptopBattery)
                    return "speed";
                if (UPower.onBattery)
                    return "schedule";
                if (dev.timeToFull <= 0 && Math.round(dev.percentage * 100) === 100)
                    return "check_circle";
                return "bolt";
            }
        }

        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            width: root.width - statusIcon.implicitWidth - status.spacing
            wrapMode: Text.WordWrap

            text: {
                const dev = UPower.displayDevice;
                if (!dev.isLaptopBattery)
                    return Tr.tr("Power profile: %1").arg(root.powerProfileToString(PowerProfiles.profile));

                if (UPower.onBattery) {
                    const time = root.formatSeconds(dev.timeToEmpty);
                    if (time)
                        return Tr.tr("Time remaining: %1").arg(time);
                    return Tr.tr("Calculating remaining battery life...");
                }

                if (dev.timeToFull > 0)
                    return Tr.tr("Time until charged: %1").arg(root.formatSeconds(dev.timeToFull));
                if (Math.round(dev.percentage * 100) === 100)
                    return Tr.tr("Fully charged!");
                return Tr.tr("Calculating time until charged...");
            }
        }
    }

    // ATK mouse over hidraw, read each time the popout opens (UPower can't see it)
    ServiceRef {
        service: HidBattery
    }

    Repeater {
        model: root.peripherals()

        Row {
            id: peripheral

            required property var modelData

            spacing: Tokens.spacing.small

            MaterialIcon {
                id: kindIcon

                anchors.verticalCenter: parent.verticalCenter
                text: peripheral.modelData.icon
            }

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                // Long Bluetooth names would push past the popout
                width: Math.min(implicitWidth, root.width - kindIcon.implicitWidth - batteryIcon.implicitWidth - peripheral.spacing * 2)
                elide: Text.ElideRight
                text: {
                    const d = peripheral.modelData;
                    const state = d.charging ? Tr.trCtx(" (charging)", "peripheral battery") : d.wired ? Tr.trCtx(" (wired)", "peripheral battery") : "";
                    return Tr.trCtx("%1: %2%", "peripheral battery: name, percent").arg(d.name).arg(d.percent) + state;
                }
            }

            MaterialIcon {
                id: batteryIcon

                anchors.verticalCenter: parent.verticalCenter
                text: Icons.getBatteryIcon(peripheral.modelData.percent / 100, peripheral.modelData.charging)
                color: !peripheral.modelData.charging && peripheral.modelData.percent <= 20 ? Colours.palette.m3error : Colours.palette.m3onSurfaceVariant
            }
        }
    }

    Loader {
        asynchronous: true
        anchors.horizontalCenter: parent.horizontalCenter

        active: PowerProfiles.degradationReason !== PerformanceDegradationReason.None

        height: active ? ((item as Item)?.implicitHeight ?? 0) : 0

        sourceComponent: StyledRect {
            implicitWidth: child.implicitWidth + Tokens.padding.medium * 2
            implicitHeight: child.implicitHeight + Tokens.padding.large

            color: Colours.palette.m3error
            radius: Tokens.rounding.large

            Column {
                id: child

                anchors.centerIn: parent

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: Tokens.spacing.small

                    MaterialIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.verticalCenterOffset: -font.pointSize / 10

                        text: "warning"
                        color: Colours.palette.m3onError
                    }

                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        // TRANSLATORS: charger or thermal warning: the battery cannot draw full power
                        text: Tr.tr("Performance degraded")
                        color: Colours.palette.m3onError
                        font: Tokens.font.title.small
                    }

                    MaterialIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.verticalCenterOffset: -font.pointSize / 10

                        text: "warning"
                        color: Colours.palette.m3onError
                    }
                }

                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter

                    text: root.perfDegradationToString(PowerProfiles.degradationReason)
                    color: Colours.palette.m3onError
                }
            }
        }
    }

    StyledRect {
        id: profiles

        property string current: {
            const p = PowerProfiles.profile;
            if (p === PowerProfile.PowerSaver)
                return saver.icon;
            if (p === PowerProfile.Performance)
                return perf.icon;
            return balance.icon;
        }

        anchors.horizontalCenter: parent.horizontalCenter

        implicitWidth: saver.implicitHeight + balance.implicitHeight + perf.implicitHeight + Tokens.padding.medium * 2 + Tokens.spacing.largeIncreased * 2
        implicitHeight: Math.max(saver.implicitHeight, balance.implicitHeight, perf.implicitHeight) + Tokens.padding.small

        color: Colours.tPalette.m3surfaceContainer
        radius: Tokens.rounding.full

        StyledRect {
            id: indicator

            color: Colours.palette.m3primary
            radius: Tokens.rounding.full
            state: profiles.current

            states: [
                State {
                    name: saver.icon

                    Fill {
                        item: saver
                    }
                },
                State {
                    name: balance.icon

                    Fill {
                        item: balance
                    }
                },
                State {
                    name: perf.icon

                    Fill {
                        item: perf
                    }
                }
            ]

            transitions: Transition {
                AnchorAnim {}
            }
        }

        Profile {
            id: saver

            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.leftMargin: Tokens.padding.extraSmall

            profile: PowerProfile.PowerSaver
            icon: "energy_savings_leaf"
        }

        Profile {
            id: balance

            anchors.centerIn: parent

            profile: PowerProfile.Balanced
            icon: "balance"
        }

        Profile {
            id: perf

            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
            anchors.rightMargin: Tokens.padding.extraSmall

            profile: PowerProfile.Performance
            icon: "rocket_launch"
        }
    }

    component Fill: AnchorChanges {
        required property Item item

        target: indicator
        anchors.left: item.left
        anchors.right: item.right
        anchors.top: item.top
        anchors.bottom: item.bottom
    }

    component Profile: Item {
        required property string icon
        required property int profile

        implicitWidth: icon.implicitHeight + Tokens.padding.small
        implicitHeight: icon.implicitHeight + Tokens.padding.small

        StateLayer {
            radius: Tokens.rounding.full
            color: profiles.current === parent.icon ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
            onClicked: PowerProfiles.profile = parent.profile
        }

        MaterialIcon {
            id: icon

            anchors.centerIn: parent

            text: parent.icon
            fontStyle: Tokens.font.icon.large
            color: profiles.current === text ? Colours.palette.m3onPrimary : Colours.palette.m3onSurfaceVariant
            fill: profiles.current === text ? 1 : 0

            Behavior on fill {
                Anim {
                    type: Anim.DefaultEffects
                }
            }
        }
    }
}
