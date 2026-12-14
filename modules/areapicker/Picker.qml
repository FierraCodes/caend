pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.components.effects
import qs.services

MouseArea {
    id: root

    required property LazyLoader loader
    required property ShellScreen screen

    property bool onClient
    property bool capturing // Hides the toolbar so a live capture doesn't include it

    property real realBorderWidth: onClient ? (Hypr.options["general:border_size"] ?? 1) : 2
    property real realRounding: onClient ? (Hypr.options["decoration:rounding"] ?? 0) : 0

    property real ssx
    property real ssy

    property real sx: 0
    property real sy: 0
    property real ex: screen.width
    property real ey: screen.height

    property real rsx: Math.min(sx, ex)
    property real rsy: Math.min(sy, ey)
    property real sw: Math.abs(sx - ex)
    property real sh: Math.abs(sy - ey)

    property list<var> clients: {
        const mon = Hypr.monitorFor(screen);
        if (!mon)
            return [];

        const wsAddress = Hypr.specialWorkspaceFor(mon)?.address ?? mon.activeWorkspace?.address;
        if (!wsAddress)
            return [];

        return Hypr.toplevelsForWs(wsAddress).sort((a, b) => {
            // Pinned first, then fullscreen, then floating, then any other
            const ac = a?.lastIpcObject;
            const bc = b?.lastIpcObject;
            if (!ac || !bc)
                return !ac - !bc; // Missing IPC last
            return (bc.pinned - ac.pinned) || ((bc.fullscreen !== 0) - (ac.fullscreen !== 0)) || (bc.floating - ac.floating);
        });
    }

    function checkClientRects(x: real, y: real): void {
        for (const client of clients) {
            if (!client)
                continue;

            const ipc = client.lastIpcObject;
            if (!ipc?.at || !ipc?.size)
                continue;

            let {
                at: [cx, cy],
                size: [cw, ch]
            } = ipc;
            cx -= screen.x;
            cy -= screen.y;
            if (cx <= x && cy <= y && cx + cw >= x && cy + ch >= y) {
                onClient = true;
                sx = cx;
                sy = cy;
                ex = cx + cw;
                ey = cy + ch;
                break;
            }
        }
    }

    function save(): void {
        if (root.loader.action === "record") {
            // wf-recorder takes layout coordinates, the picker works in this screen's
            Recorder.startRegion(`${Math.round(screen.x + rsx)},${Math.round(screen.y + rsy)} ${Math.round(sw)}x${Math.round(sh)}`);
            closeAnim.start();
            return;
        }
        const tmpfile = Qt.resolvedUrl(`/tmp/caelestia-picker-${Quickshell.processId}-${Date.now()}.png`);
        CUtils.saveItem(screencopy, tmpfile, Qt.rect(Math.ceil(rsx), Math.ceil(rsy), Math.floor(sw), Math.floor(sh)), path => {
            // The path is passed as $1, never spliced into the scripts
            const sh = (script, ...args) => Quickshell.execDetached(["sh", "-c", script, "sh", path, ...args]);
            switch (root.loader.action) {
            case "copy":
                Quickshell.execDetached(["sh", "-c", "wl-copy --type image/png < " + path]);
                Quickshell.execDetached(["notify-send", "-a", "caelestia-cli", "-c", "caend.screenshot", "-i", path, Tr.tr("Screenshot taken"), Tr.tr("Screenshot copied to clipboard")]);
                break;
            case "ocr":
                sh(`langs=$(tesseract --list-langs 2>/dev/null | tail -n +2 | paste -sd+)
text=$(tesseract "$1" stdout \${langs:+-l "$langs"} 2>/dev/null)
if [ -n "$text" ]; then printf '%s' "$text" | wl-copy && notify-send -a caelestia -c caend.screenshot -i "$1" "$2" "$text"
else notify-send -a caelestia -c caend.screenshot "$3" "$4"; fi
rm -f "$1"`, Tr.tr("Text copied"), Tr.tr("No text found"), Tr.tr("Needs tesseract and its language data"));
                break;
            case "qr":
                sh(`text=$(ZXingReader -single -bytes "$1" 2>/dev/null || zbarimg -q --raw "$1" 2>/dev/null)
if [ -n "$text" ]; then printf '%s' "$text" | wl-copy && notify-send -a caelestia -c caend.screenshot "$2" "$text"
else notify-send -a caelestia -c caend.screenshot "$3" "$4"; fi
rm -f "$1"`, Tr.tr("QR code copied"), Tr.tr("No QR code found"), Tr.tr("Needs zxing-cpp or zbar"));
                break;
            case "search":
                // Same as end4: Google Lens needs a public URL, so the snip is uploaded to uguu.se (expires in a few hours)
                sh(`url=$(curl -sF "files[]=@$1" https://uguu.se/upload | jq -r '.files[0].url')
[ -n "$url" ] && [ "$url" != null ] && xdg-open "https://lens.google.com/uploadbyurl?url=$url"
rm -f "$1"`);
                break;
            default:
                sh(`command -v swappy >/dev/null && exec swappy -f "$1"
notify-send -a caelestia "$2" "$3"`, Tr.tr("Can't open the editor"), Tr.tr("Needs swappy"));
            }
            closeAnim.start();
        });
    }

    onClientsChanged: checkClientRects(mouseX, mouseY)

    anchors.fill: parent
    opacity: 0
    hoverEnabled: true
    cursorShape: Qt.CrossCursor

    Component.onCompleted: {
        Hypr.extras.refreshOptions();

        // Break binding if frozen
        if (loader.freeze)
            clients = clients;

        opacity = 1;

        const ipc = clients[0]?.lastIpcObject;
        if (ipc?.at && ipc?.size) {
            const cx = ipc.at[0] - screen.x;
            const cy = ipc.at[1] - screen.y;
            onClient = true;
            sx = cx;
            sy = cy;
            ex = cx + ipc.size[0];
            ey = cy + ipc.size[1];
        } else {
            sx = screen.width / 2 - 100;
            sy = screen.height / 2 - 100;
            ex = screen.width / 2 + 100;
            ey = screen.height / 2 + 100;
        }
    }

    onPressed: event => {
        ssx = event.x;
        ssy = event.y;
    }

    onReleased: {
        if (closeAnim.running)
            return;

        if (root.loader.freeze) {
            save();
        } else {
            overlay.visible = border.visible = false;
            capturing = true;
            screencopy.visible = false;
            screencopy.active = true;
        }
    }

    onPositionChanged: event => {
        const x = event.x;
        const y = event.y;

        if (pressed) {
            onClient = false;
            sx = ssx;
            sy = ssy;
            ex = x;
            ey = y;
        } else {
            checkClientRects(x, y);
        }
    }

    focus: true
    Keys.onEscapePressed: closeAnim.start()

    SequentialAnimation {
        id: closeAnim

        PropertyAction {
            target: root.loader
            property: "closing"
            value: true
        }
        ParallelAnimation {
            Anim {
                target: root
                property: "opacity"
                to: 0
                type: Anim.StandardLarge
            }
            Anim {
                target: root
                properties: "rsx,rsy"
                to: 0
            }
            Anim {
                target: root
                property: "sw"
                to: root.screen.width
            }
            Anim {
                target: root
                property: "sh"
                to: root.screen.height
            }
        }
        PropertyAction {
            target: root.loader
            property: "activeAsync"
            value: false
        }
    }

    Process {
        running: Compositor.isHyprland
        command: ["hyprctl", "cursorpos", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                const pos = JSON.parse(text);
                root.checkClientRects(pos.x - root.screen.x, pos.y - root.screen.y);
            }
        }
    }

    Loader {
        id: screencopy

        asynchronous: true
        anchors.fill: parent

        active: root.loader.freeze

        sourceComponent: ScreencopyView {
            captureSource: root.screen

            onHasContentChanged: {
                if (hasContent && !root.loader.freeze) {
                    overlay.visible = border.visible = true;
                    root.save();
                }
            }
        }
    }

    StyledRect {
        id: overlay

        anchors.fill: parent
        color: Colours.palette.m3secondaryContainer
        opacity: 0.3

        layer.enabled: true
        layer.effect: Mask {
            maskSource: selectionWrapper
            maskInverted: true
        }
    }

    Item {
        id: selectionWrapper

        anchors.fill: parent
        layer.enabled: true
        visible: false

        Rectangle {
            id: selectionRect

            radius: root.realRounding
            x: root.rsx
            y: root.rsy
            implicitWidth: root.sw
            implicitHeight: root.sh
        }
    }

    Rectangle {
        id: border

        color: "transparent"
        radius: root.realRounding > 0 ? root.realRounding + root.realBorderWidth : 0
        border.width: root.realBorderWidth
        border.color: Colours.palette.m3primary

        x: selectionRect.x - root.realBorderWidth
        y: selectionRect.y - root.realBorderWidth
        implicitWidth: selectionRect.implicitWidth + root.realBorderWidth * 2
        implicitHeight: selectionRect.implicitHeight + root.realBorderWidth * 2

        Behavior on border.color {
            CAnim {}
        }
    }

    // end4-style action toolbar
    StyledRect {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: Tokens.padding.extraLarge

        implicitWidth: actions.implicitWidth + Tokens.padding.medium * 2
        implicitHeight: actions.implicitHeight + Tokens.padding.medium * 2
        radius: Tokens.rounding.full
        color: Colours.palette.m3surfaceContainer
        visible: !root.pressed && !root.loader.closing && !root.capturing && root.loader.action !== "record"

        Row {
            id: actions

            anchors.centerIn: parent
            spacing: Tokens.spacing.small

            Repeater {
                model: [
                    {
                        action: "copy",
                        icon: "content_copy"
                    },
                    {
                        action: "edit",
                        icon: "edit"
                    },
                    {
                        action: "ocr",
                        icon: "document_scanner"
                    },
                    {
                        action: "qr",
                        icon: "qr_code_scanner"
                    },
                    {
                        action: "search",
                        icon: "image_search"
                    }
                ]

                IconButton {
                    required property var modelData

                    icon: modelData.icon
                    isToggle: true
                    checkedRadius: height / 2 // stay round to match the pill toolbar
                    checked: root.loader.action === modelData.action
                    onClicked: root.loader.action = modelData.action
                }
            }
        }
    }

    Behavior on opacity {
        Anim {
            type: Anim.StandardLarge
        }
    }

    Behavior on rsx {
        enabled: !root.pressed

        Anim {}
    }

    Behavior on rsy {
        enabled: !root.pressed

        Anim {}
    }

    Behavior on sw {
        enabled: !root.pressed

        Anim {}
    }

    Behavior on sh {
        enabled: !root.pressed

        Anim {}
    }
}
