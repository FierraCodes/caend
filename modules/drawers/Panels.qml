import QtQuick
import Quickshell
import Caelestia.Config
import qs.components
import qs.modules.aichat as AiChat
import qs.modules.bar as Bar
import qs.modules.dashboard as Dashboard
import qs.modules.launcher as Launcher
import qs.modules.notifications as Notifications
import qs.modules.osd as Osd
import qs.modules.session as Session
import qs.modules.sidebar as Sidebar
import qs.modules.utilities as Utilities
import qs.modules.bar.popouts as BarPopouts
import qs.modules.utilities.toasts as Toasts

Item {
    id: root

    required property ShellScreen screen
    required property ScreenState screenState
    required property Bar.BarWrapper bar
    required property real borderThickness

    // A bottom bar owns the bottom-right corner, so the right column flips: utilities top-right, notifications bottom-right
    readonly property string notifPos: ["topLeft", "topCenter", "topRight", "bottomLeft", "bottomCenter", "bottomRight"].includes(GlobalConfig.notifs.position) ? GlobalConfig.notifs.position : "auto"
    readonly property bool notifsLeft: notifPos.endsWith("Left")
    readonly property bool notifsCentre: notifPos.endsWith("Center")
    readonly property bool notifsBottom: notifPos === "auto" ? bar.side === "bottom" : notifPos.startsWith("bottom")
    // Notifications head the right column (sidebar hangs off them) unless moved left or floating
    readonly property bool notifsInColumn: !notifsLeft && !notifsCentre && !GlobalConfig.notifs.floating
    // A floating popup keeps clear of the frame by the blob smoothing distance, or the two would melt together
    readonly property real notifsGap: GlobalConfig.notifs.floating ? Config.border.smoothing + Tokens.padding.medium : 0
    readonly property bool rightFlipped: notifsInColumn ? notifsBottom : bar.side === "bottom"
    readonly property alias osd: osd
    readonly property alias osdWrapper: osdWrapper
    readonly property alias notifications: notifications
    readonly property alias session: session
    readonly property alias sessionWrapper: sessionWrapper
    readonly property alias launcher: launcher
    readonly property alias dashboard: dashboard
    readonly property alias popouts: popoutsWrapper.content
    readonly property alias popoutsWrapper: popoutsWrapper
    readonly property alias utilities: utilities
    readonly property alias toasts: toasts
    readonly property alias sidebar: sidebar
    readonly property alias aichat: aichat
    // With a left bar the AI drawer opens at the screen edge and pushes the bar right by this much
    readonly property real aiShift: bar.side === "left" ? aichat.implicitWidth * (1 - aichat.offsetScale) : 0

    anchors.fill: parent
    anchors.margins: borderThickness
    // The bar's side is as deep as the bar; every other side is the border
    anchors.leftMargin: bar.side === "left" ? bar.thickness + aiShift : borderThickness
    anchors.rightMargin: bar.side === "right" ? bar.thickness : borderThickness
    anchors.topMargin: bar.side === "top" ? bar.thickness : borderThickness
    anchors.bottomMargin: bar.side === "bottom" ? bar.thickness : borderThickness

    Item {
        id: osdWrapper

        anchors.verticalCenter: parent.verticalCenter
        anchors.right: parent.right
        anchors.rightMargin: sessionWrapper.anchors.rightMargin + session.width * (1 - session.offsetScale)
        clip: sidebar.visible || session.visible

        implicitWidth: osd.implicitWidth * (1 - osd.offsetScale)
        implicitHeight: osd.implicitHeight

        Osd.Wrapper {
            id: osd

            screen: root.screen
            screenState: root.screenState
            sidebarOrSessionVisible: sidebar.visible || session.visible

            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
        }
    }

    Notifications.Wrapper {
        id: notifications

        screenState: root.screenState
        sidebarPanel: sidebar
        osdPanel: osdWrapper
        sessionPanel: sessionWrapper
        utilitiesPanel: utilities

        inColumn: root.notifsInColumn
        onLeft: root.notifsLeft
        centred: root.notifsCentre
        floating: GlobalConfig.notifs.floating
        fromBottom: root.notifsBottom
        // Swapping anchors live can leave both set for a moment, stretching the panel and keeping that
        // size; x/y bindings can flip sides safely
        x: root.notifsCentre ? (parent.width - width) / 2 : root.notifsLeft ? root.notifsGap : parent.width - width - root.notifsGap
        y: root.notifsBottom ? parent.height - height - anchors.bottomMargin - root.notifsGap - dashboardShift : anchors.topMargin + root.notifsGap + dashboardShift

        // Popups on the dashboard's edge and in its span drop below it (or rise above it) while it is open.
        // The right column is left alone: the sidebar hangs off it.
        readonly property real dashboardShift: {
            const d = dashboard;
            const shown = d.height * (1 - d.offsetScale);
            if (shown <= 0 || root.notifsInColumn || d.fromBottom !== root.notifsBottom || x >= d.x + d.width || x + width <= d.x)
                return 0;
            return shown + Tokens.padding.medium;
        }
    }

    Item {
        id: sessionWrapper

        anchors.verticalCenter: parent.verticalCenter
        anchors.right: parent.right
        anchors.rightMargin: sidebar.width * (1 - sidebar.offsetScale)
        clip: sidebar.visible

        implicitWidth: session.implicitWidth * (1 - session.offsetScale)
        implicitHeight: session.implicitHeight

        Session.Wrapper {
            id: session

            screenState: root.screenState
            sidebarVisible: sidebar.visible

            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
        }
    }

    Launcher.Wrapper {
        id: launcher

        screen: root.screen
        screenState: root.screenState
        panels: root

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: launcher.floating ? undefined : parent.bottom
        y: launcher.floating ? Math.round(parent.height * 0.2) : 0
    }

    Dashboard.Wrapper {
        id: dashboard

        screenState: root.screenState

        // A top bar owns the top edge, so the dashboard rises from the bottom (the left edge is kept for the AI sidebar)
        fromBottom: root.bar.side === "top"
        anchors.horizontalCenter: parent.horizontalCenter
        // Swapping top/bottom anchors live can leave both set for a moment, stretching the panel to the
        // screen height and keeping it that size; a y binding can flip sides safely
        y: fromBottom ? parent.height - height - anchors.bottomMargin : anchors.topMargin
    }

    BarPopouts.ClipWrapper {
        id: popoutsWrapper

        screen: root.screen
        borderThickness: root.borderThickness
    }

    Utilities.Wrapper {
        id: utilities

        screenState: root.screenState
        sidebar: sidebar
        popouts: popoutsWrapper.content

        fromTop: root.rightFlipped
        // Swapping top/bottom anchors live can leave both set for a moment, stretching the panel to the
        // screen height and keeping it that size; a y binding can flip sides safely
        y: root.rightFlipped ? anchors.topMargin : parent.height - height - anchors.bottomMargin
        anchors.right: parent.right
    }

    Toasts.Toasts {
        id: toasts

        // Same anchor-swap problem as above, so the side is picked with y
        y: root.rightFlipped ? (sidebar.visible ? 0 : utilities.y + utilities.height) + Tokens.padding.medium : (sidebar.visible ? parent.height : utilities.y) - height - Tokens.padding.medium
        anchors.right: sidebar.left
        anchors.margins: Tokens.padding.medium
    }

    Sidebar.Wrapper {
        id: sidebar

        screenState: root.screenState

        flipped: root.rightFlipped
        anchors.top: root.rightFlipped ? utilities.bottom : root.notifsInColumn ? notifications.bottom : parent.top
        anchors.bottom: !root.rightFlipped ? utilities.top : root.notifsInColumn ? notifications.top : parent.bottom
        anchors.right: parent.right
        anchors.topMargin: root.rightFlipped || !root.notifsInColumn ? 0 : -notifications.anchors.topMargin
        anchors.bottomMargin: root.rightFlipped && root.notifsInColumn ? -notifications.anchors.bottomMargin : 0
    }

    AiChat.Wrapper {
        id: aichat

        screenState: root.screenState

        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        // Left bar: sit left of the bar at the screen edge (its width is what pushes the bar over)
        anchors.leftMargin: root.bar.side === "left" ? -implicitWidth - root.bar.thickness : (-implicitWidth - 5) * offsetScale
    }
}
