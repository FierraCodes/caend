import QtQuick
import QtQuick.Controls
import Quickshell
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.modules.bar as Bar
import qs.modules.bar.popouts as BarPopouts
import "../../utils/scripts/aim.js" as Aim

CustomMouseArea {
    id: root

    required property ShellScreen screen
    required property BarPopouts.Wrapper popouts
    required property ScreenState screenState
    required property Panels panels
    required property Bar.BarWrapper bar
    required property real borderThickness
    required property bool fullscreen

    property point dragStart
    property bool dashboardShortcutActive
    property bool osdShortcutActive
    property bool utilitiesShortcutActive
    property bool sidebarShortcutActive

    // Hover intent ("safe triangle"): a cursor heading from the bar towards the open popout keeps it,
    // even when it crosses other bar items or the gap beside the card on the way
    property point lastPos
    property bool aimingAtPopout

    // Where edge panels meet their edge: the screen edge, or the bar when it is on that side
    readonly property real rightEdge: bar.side === "right" ? width - bar.thickness : width
    readonly property real topEdge: bar.side === "top" ? bar.thickness : 0
    readonly property real bottomEdge: bar.side === "bottom" ? height - bar.thickness : height

    function inBarDepth(x: real, y: real, depth: real): bool {
        switch (bar.side) {
        case "right":
            return x > width - depth;
        case "top":
            return y < depth;
        case "bottom":
            return y > height - depth;
        default:
            return x >= bar.x && x < bar.x + depth; // bar.x > 0 while the AI drawer pushes a left bar over
        }
    }

    function inBar(x: real, y: real): bool {
        return inBarDepth(x, y, bar.thickness);
    }

    function inBarEdge(x: real, y: real): bool {
        return inBarDepth(x, y, bar.clampedThickness);
    }

    // Coordinate along the bar, in the bar's own coordinates
    function barPos(x: real, y: real): real {
        return bar.horizontal ? x : y;
    }

    function withinPanelHeight(panel: Item, x: real, y: real): bool {
        const panelY = panels.y + panel.y;
        return y >= panelY - Config.border.rounding && y <= panelY + panel.height + Config.border.rounding;
    }

    function withinPanelWidth(panel: Item, x: real, y: real): bool {
        const panelX = panels.x + panel.x;
        return x >= panelX - Config.border.rounding && x <= panelX + panel.width + Config.border.rounding;
    }

    // Panels attached to the bar (popouts), on whichever side the bar is
    function inBarSidePanel(panel: Item, x: real, y: real): bool {
        switch (bar.side) {
        case "right":
            return x > panels.x + panel.x && withinPanelHeight(panel, x, y);
        case "top":
            return y < panels.y + panel.y + panel.height && withinPanelWidth(panel, x, y);
        case "bottom":
            return y > panels.y + panel.y && withinPanelWidth(panel, x, y);
        default:
            return x < panels.x + panel.x + panel.width && withinPanelHeight(panel, x, y);
        }
    }

    function inRightPanel(panel: Item, x: real, y: real): bool {
        return x > Math.min(rightEdge - Config.border.minThickness, panels.x + panel.x) && x <= rightEdge && withinPanelHeight(panel, x, y);
    }

    function inTopPanel(panel: Item, x: real, y: real): bool {
        const panelHeight = panel.height * (1 - (panel.offsetScale ?? 0)); // qmllint disable missing-property
        return y >= topEdge && y < topEdge + Math.max(Config.border.minThickness, Config.border.thickness + panelHeight) && withinPanelWidth(panel, x, y);
    }

    // The dashboard drops from the top, or rises from the bottom when the bar is on top
    function inDashboard(x: real, y: real): bool {
        return panels.dashboard.fromBottom ? inBottomPanel(panels.dashboard, x, y) : inTopPanel(panels.dashboard, x, y);
    }

    // Utilities sit in the bottom-right corner, or the top-right one when the bar is at the bottom
    function inUtilities(x: real, y: real): bool {
        return panels.rightFlipped ? inTopPanel(panels.utilities, x, y) || (y < topEdge + Config.border.rounding && withinPanelWidth(panels.utilities, x, y)) : inBottomPanel(panels.utilities, x, y, true);
    }

    function inBottomPanel(panel: Item, x: real, y: real, isCorner = false): bool {
        const panelHeight = panel.height * (1 - (panel.offsetScale ?? 0)); // qmllint disable missing-property
        return y <= bottomEdge && y > bottomEdge - Math.max(Config.border.minThickness, Config.border.thickness + panelHeight) - (isCorner ? Config.border.rounding : 0) && withinPanelWidth(panel, x, y);
    }

    // A tray menu with an open submenu stays put until it is dismissed
    function popoutPinned(): bool {
        return popouts.currentName.startsWith("traymenu") && ((popouts.current as StackView)?.depth ?? 0) > 1;
    }

    function closePopout(): void {
        if (popoutPinned())
            return;
        popouts.hasCurrent = false;
        bar.closeTray();
    }

    function updatePopout(x: real, y: real): void {
        if (inBar(x, y))
            bar.checkPopout(barPos(x, y));
        else if (!inBarSidePanel(panels.popoutsWrapper, x, y))
            closePopout();
    }

    // Is the move from `from` to (x, y) heading for the open card's bar-facing edge?
    function aimsAtPopout(from: point, x: real, y: real): bool {
        if (!popouts.hasCurrent || popouts.isDetached)
            return false;

        const p = panels.popoutsWrapper;
        const l = panels.x + p.x;
        const t = panels.y + p.y;
        const r = l + p.width;
        const b = t + p.height;
        const pad = Config.border.rounding;
        const edge = {
            left: [Qt.point(l, t - pad), Qt.point(l, b + pad)],
            right: [Qt.point(r, t - pad), Qt.point(r, b + pad)],
            top: [Qt.point(l - pad, t), Qt.point(r + pad, t)],
            bottom: [Qt.point(l - pad, b), Qt.point(r + pad, b)]
        }[bar.side];
        return Aim.towards(from, Qt.point(x, y), edge[0], edge[1]);
    }

    function onWheel(event: WheelEvent): void {
        if (fullscreen)
            return;
        if (inBar(event.x, event.y)) {
            bar.handleWheel(barPos(event.x, event.y), event.angleDelta);
        }
    }

    anchors.fill: parent
    acceptedButtons: fullscreen ? Qt.NoButton : Qt.AllButtons
    hoverEnabled: true

    onPressed: event => dragStart = Qt.point(event.x, event.y)
    onContainsMouseChanged: {
        if (!containsMouse) {
            // Only hide if not activated by shortcut
            if (!osdShortcutActive) {
                screenState.osd = false;
                root.panels.osd.hovered = false;
            }

            if (!dashboardShortcutActive)
                screenState.dashboard = false;

            if (!utilitiesShortcutActive)
                screenState.utilities = false;

            // Left the window heading for the card (e.g. through the gap beside it): give it a moment to arrive
            if (aimingAtPopout)
                popoutIntent.restart();
            else
                closePopout();

            if (Config.bar.showOnHover)
                bar.isHovered = false;

            if (Config.sidebar.showOnHover && !sidebarShortcutActive)
                screenState.sidebar = false;
        }
    }

    onPositionChanged: event => {
        if (popouts.isDetached)
            return;

        const x = event.x;
        const y = event.y;
        const dragX = x - dragStart.x;
        const dragY = y - dragStart.y;

        if (fullscreen) {
            root.panels.osd.hovered = inRightPanel(panels.osdWrapper, x, y);
            return;
        }

        // Show bar in non-exclusive mode on hover
        if (!screenState.bar && Config.bar.showOnHover && inBarEdge(x, y))
            bar.isHovered = true;

        // Show/hide bar on drag
        if (pressed && inBarEdge(dragStart.x, dragStart.y)) {
            // Dragging away from the bar's edge opens it
            const barDrag = {
                left: dragX,
                right: -dragX,
                top: dragY,
                bottom: -dragY
            }[bar.side];
            if (barDrag > Config.bar.dragThreshold)
                screenState.bar = true;
            else if (barDrag < -Config.bar.dragThreshold)
                screenState.bar = false;
        }

        if (panels.sidebar.offsetScale === 1) {
            // Show osd on hover
            const inOsdArea = inRightPanel(panels.osdWrapper, x, y);
            const showOsd = inOsdArea && (Config.osd.showOnHover || screenState.osd);

            // Always update visibility based on hover if not in shortcut mode
            if (!osdShortcutActive) {
                screenState.osd = showOsd;
                root.panels.osd.hovered = showOsd;
            } else if (inOsdArea) {
                // If hovering over OSD area while in shortcut mode, transition to hover control
                osdShortcutActive = false;
                root.panels.osd.hovered = true;
            }

            const showSidebar = pressed && dragStart.x > Math.min(rightEdge - Config.border.minThickness, panels.x + panels.sidebar.x) && dragStart.x <= rightEdge;

            // Show sidebar on hover (top-right corner, bounded by notification panel height)
            if (Config.sidebar.showOnHover && Config.sidebar.enabled) {
                const sidebarTriggerY = panels.notifsInColumn ? Math.max(Config.sidebar.minHoverThreshold, panels.notifications.y + panels.notifications.height + borderThickness) : Config.sidebar.minHoverThreshold;
                // Flipped column: the sidebar trigger is the bottom-right stretch, up to the notification popups
                const flippedTriggerY = panels.notifsInColumn ? Math.min(bottomEdge - Config.sidebar.minHoverThreshold, panels.notifications.y - borderThickness) : bottomEdge - Config.sidebar.minHoverThreshold;
                const showSidebarHover = x > Math.min(rightEdge - Config.border.minThickness, panels.x + panels.sidebar.x) && x <= rightEdge && (panels.rightFlipped ? y >= flippedTriggerY : y <= sidebarTriggerY);
                if (showSidebarHover && !screenState.sidebar)
                    screenState.sidebar = true;
            }

            // Show/hide session on drag
            if (pressed && inRightPanel(panels.sessionWrapper, dragStart.x, dragStart.y) && withinPanelHeight(panels.sessionWrapper, x, y)) {
                if (dragX < -Config.session.dragThreshold)
                    screenState.session = true;
                else if (dragX > Config.session.dragThreshold)
                    screenState.session = false;

                // Show sidebar on drag if in session area and session is nearly fully visible
                if (showSidebar && panels.session.offsetScale <= 0 && dragX < -Config.sidebar.dragThreshold)
                    screenState.sidebar = true;
            } else if (showSidebar && dragX < -Config.sidebar.dragThreshold) {
                // Show sidebar on drag if not in session area
                screenState.sidebar = true;
            }
        } else {
            const outOfSidebar = x < rightEdge - panels.sidebar.width * (1 - panels.sidebar.offsetScale);
            // Show osd on hover
            const inOsdArea = outOfSidebar && inRightPanel(panels.osdWrapper, x, y);
            const showOsd = inOsdArea && (Config.osd.showOnHover || screenState.osd);

            // Always update visibility based on hover if not in shortcut mode
            if (!osdShortcutActive) {
                screenState.osd = showOsd;
                root.panels.osd.hovered = showOsd;
            } else if (inOsdArea) {
                // If hovering over OSD area while in shortcut mode, transition to hover control
                osdShortcutActive = false;
                root.panels.osd.hovered = true;
            }

            // Show/hide session on drag
            if (pressed && outOfSidebar && inRightPanel(panels.sessionWrapper, dragStart.x, dragStart.y) && withinPanelHeight(panels.sessionWrapper, x, y)) {
                if (dragX < -Config.session.dragThreshold)
                    screenState.session = true;
                else if (dragX > Config.session.dragThreshold)
                    screenState.session = false;
            }

            // Show/hide sidebar on hover
            if (Config.sidebar.showOnHover && Config.sidebar.enabled && !pressed) {
                const sidebarTriggerY = panels.notifsInColumn ? Math.max(Config.sidebar.minHoverThreshold, panels.notifications.y + panels.notifications.height + borderThickness) : Config.sidebar.minHoverThreshold;
                // Flipped column: the sidebar trigger is the bottom-right stretch, up to the notification popups
                const flippedTriggerY = panels.notifsInColumn ? Math.min(bottomEdge - Config.sidebar.minHoverThreshold, panels.notifications.y - borderThickness) : bottomEdge - Config.sidebar.minHoverThreshold;
                const showSidebarHover = x > Math.min(rightEdge - Config.border.minThickness, panels.x + panels.sidebar.x) && x <= rightEdge && (panels.rightFlipped ? y >= flippedTriggerY : y <= sidebarTriggerY);
                if (showSidebarHover && !screenState.sidebar) {
                    screenState.sidebar = true;
                } else if (!sidebarShortcutActive) {
                    const inSidebarArea = inRightPanel(panels.sidebar, x, y) || inRightPanel(panels.sessionWrapper, x, y) || inRightPanel(panels.utilities, x, y);
                    if (!inSidebarArea)
                        screenState.sidebar = false;
                } else if (showSidebarHover) {
                    // If hovering over sidebar area while in shortcut mode, transition to hover control
                    sidebarShortcutActive = false;
                }
            }

            // Hide sidebar on drag
            if (pressed && inRightPanel(panels.sidebar, dragStart.x, 0) && dragX > Config.sidebar.dragThreshold)
                screenState.sidebar = false;
        }

        // AI chat: drag in from the left screen edge (or hover it with showOnHover). A left bar shares that
        // edge: once the bar is out, a drag from the screen edge pulls the chat out from under it.
        const leftBar = bar.side === "left";
        const barOut = Config.bar.persistent || screenState.bar;
        if (GlobalConfig.ai.enabled && (!leftBar || barOut)) {
            const edge = Math.max(Config.border.minThickness, borderThickness);
            const chatRight = leftBar ? panels.aiShift : panels.x + panels.aichat.width * (1 - panels.aichat.offsetScale);
            if (GlobalConfig.ai.showOnHover && !pressed && !leftBar) {
                if (x <= edge && !screenState.aichat)
                    screenState.aichat = true;
                else if (screenState.aichat && x > chatRight + Config.border.rounding)
                    screenState.aichat = false;
            }
            if (pressed && dragStart.x <= edge && dragX > GlobalConfig.ai.dragThreshold)
                screenState.aichat = true;
            else if (pressed && screenState.aichat && dragStart.x <= chatRight && dragX < -GlobalConfig.ai.dragThreshold)
                screenState.aichat = false;
        }

        // Show launcher on hover, or show/hide on drag if hover is disabled
        if (Config.launcher.showOnHover) {
            if (!screenState.launcher && inBottomPanel(panels.launcher, x, y))
                screenState.launcher = true;
        } else if (pressed && inBottomPanel(panels.launcher, dragStart.x, dragStart.y) && withinPanelWidth(panels.launcher, x, y)) {
            if (dragY < -Config.launcher.dragThreshold)
                screenState.launcher = true;
            else if (dragY > Config.launcher.dragThreshold)
                screenState.launcher = false;
        }

        // Show dashboard on hover
        const showDashboard = Config.dashboard.showOnHover && inDashboard(x, y);

        // Always update visibility based on hover if not in shortcut mode
        if (!dashboardShortcutActive) {
            screenState.dashboard = showDashboard;
        } else if (showDashboard) {
            // If hovering over dashboard area while in shortcut mode, transition to hover control
            dashboardShortcutActive = false;
        }

        // Show/hide dashboard on drag (for touchscreen devices)
        if (pressed && inDashboard(dragStart.x, dragStart.y) && withinPanelWidth(panels.dashboard, x, y)) {
            // Dragging away from the dashboard's edge opens it
            const drag = panels.dashboard.fromBottom ? -dragY : dragY;
            if (drag > Config.dashboard.dragThreshold)
                screenState.dashboard = true;
            else if (drag < -Config.dashboard.dragThreshold)
                screenState.dashboard = false;
        }

        // Show utilities on hover
        const showUtilities = Config.utilities.showOnHover && inUtilities(x, y);

        // Always update visibility based on hover if not in shortcut mode
        if (!utilitiesShortcutActive) {
            screenState.utilities = showUtilities;
        } else if (showUtilities) {
            // If hovering over utilities area while in shortcut mode, transition to hover control
            utilitiesShortcutActive = false;
        }

        // Show popouts on hover, unless the cursor is on its way to the open one (not yet inside it)
        // The triangle's tip stays where the aim started, so a slow diagonal made of tiny steps still counts
        aimingAtPopout = (inBar(x, y) || !inBarSidePanel(panels.popoutsWrapper, x, y)) && aimsAtPopout(lastPos, x, y);
        if (!aimingAtPopout)
            lastPos = Qt.point(x, y);
        if (aimingAtPopout) {
            popoutIntent.restart();
        } else {
            popoutIntent.stop();
            updatePopout(x, y);
        }
    }

    // The cursor stopped short of the card: act on wherever it is now
    Timer {
        id: popoutIntent

        interval: 300
        onTriggered: {
            root.aimingAtPopout = false;
            root.lastPos = Qt.point(root.mouseX, root.mouseY);
            if (root.containsMouse)
                root.updatePopout(root.mouseX, root.mouseY);
            else
                root.closePopout();
        }
    }

    // Monitor individual visibility changes
    Connections {
        function onLauncherChanged() {
            // If launcher is hidden, clear shortcut flags for dashboard and OSD
            if (!root.screenState.launcher) {
                root.dashboardShortcutActive = false;
                root.osdShortcutActive = false;
                root.utilitiesShortcutActive = false;
                root.sidebarShortcutActive = false;

                // Also hide dashboard and OSD if they're not being hovered
                const inDashboardArea = root.inDashboard(root.mouseX, root.mouseY);
                const inOsdArea = root.inRightPanel(root.panels.osdWrapper, root.mouseX, root.mouseY);

                if (!inDashboardArea) {
                    root.screenState.dashboard = false;
                }
                if (!inOsdArea) {
                    root.screenState.osd = false;
                    root.panels.osd.hovered = false;
                }
            }
        }

        function onDashboardChanged() {
            if (root.screenState.dashboard) {
                // Dashboard became visible, immediately check if this should be shortcut mode
                const inDashboardArea = root.inDashboard(root.mouseX, root.mouseY);
                if (!inDashboardArea) {
                    root.dashboardShortcutActive = true;
                }
            } else {
                // Dashboard hidden, clear shortcut flag
                root.dashboardShortcutActive = false;
            }
        }

        function onOsdChanged() {
            if (root.screenState.osd) {
                // OSD became visible, immediately check if this should be shortcut mode
                // If showOnHover is disabled, the OSD was opened by a non-hover trigger
                if (!root.Config.osd.showOnHover) {
                    root.osdShortcutActive = true;
                } else {
                    const inOsdArea = root.inRightPanel(root.panels.osdWrapper, root.mouseX, root.mouseY);
                    if (!inOsdArea) {
                        root.osdShortcutActive = true;
                    }
                }
            } else {
                // OSD hidden, clear shortcut flag
                root.osdShortcutActive = false;
            }
        }

        function onUtilitiesChanged() {
            if (root.screenState.utilities) {
                // Utilities became visible, immediately check if this should be shortcut mode
                const inUtilitiesArea = root.inUtilities(root.mouseX, root.mouseY);
                if (!root.Config.utilities.showOnHover || !inUtilitiesArea) {
                    root.utilitiesShortcutActive = true;
                }
            } else {
                // Utilities hidden, clear shortcut flag
                root.utilitiesShortcutActive = false;
            }
        }

        function onSidebarChanged() {
            if (root.screenState.sidebar) {
                // Sidebar became visible, immediately check if this should be shortcut mode
                const inSidebarArea = root.inRightPanel(root.panels.sidebar, root.mouseX, root.mouseY) || root.inRightPanel(root.panels.sessionWrapper, root.mouseX, root.mouseY) || root.inRightPanel(root.panels.utilities, root.mouseX, root.mouseY);
                if (!inSidebarArea)
                    root.sidebarShortcutActive = true;
            } else {
                // Sidebar hidden, clear shortcut flag
                root.sidebarShortcutActive = false;
            }
        }

        target: root.screenState
    }
}
