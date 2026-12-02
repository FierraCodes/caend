pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtMultimedia
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Polkit
import M3Shapes
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.containers
import qs.components.controls
import qs.components.effects
import qs.services

// Polkit authentication agent: asks for your password when an app needs root (e.g. pkexec, GParted)
// The same dialog answers sudo too, through the caend-askpass helper (SUDO_ASKPASS)
Scope {
    id: root

    readonly property PolkitAgent agent: agentLoader.item as PolkitAgent
    property bool failed
    property bool waiting // A response was submitted and polkit has not answered yet
    property bool queued // Enter was pressed while the face scan still ran; the password goes once PAM asks for it
    property bool succeeded
    // Face unlock runs inside polkit's own PAM stack, so only show the scan when that stack has a face module
    property bool faceAvailable
    // With the gate from docs/sudo.md before Howdy, PAM asks for the password first and only scans after an
    // empty one (Enter on an empty field), like the lock and greeter; without it Howdy scans as soon as auth starts
    property bool faceGated
    property bool sudoFaceGated
    property bool faceRequested // polkit: an empty password was sent, so Howdy is scanning (or just gave up)
    // Kept after the flow ends so the dialog keeps its text during the success animation
    property string message
    // The agent drops its flow before the flow emits authenticationSucceeded, so listen on a reference that outlives that
    property AuthFlow lastFlow
    // A sudo request from caend-askpass, answered through the FIFO it waits on
    property string sudoFifo
    property string sudoPrompt
    property string sudoCommand
    property bool sudoFailed
    // Howdy in /etc/pam.d/sudo runs before sudo asks, so caend-askpass --face reports its scan from outside
    property bool sudoFace
    property bool sudoScanning
    property bool sudoFaceOk
    // sudo gave up (out of tries), so show a cross before the dialog goes
    property bool sudoDenied
    readonly property bool polkitActive: root.agent?.isActive ?? false
    // polkit goes first, a sudo request waits behind it
    readonly property bool sudoMode: !polkitActive && (sudoFifo !== "" || sudoScanning || sudoFaceOk || sudoDenied)
    readonly property bool showFace: sudoMode ? sudoFace || sudoDenied : faceGated ? faceRequested : faceAvailable
    readonly property bool canScanOnEmpty: sudoMode ? sudoFaceGated : faceGated
    // Once PAM asks for a password (or one was sent), the face module has given up; with the gate, Howdy
    // runs while the empty password is being checked
    readonly property int faceStatus: sudoMode ? (sudoDenied ? FaceScan.Failed : sudoFaceOk ? FaceScan.Success : sudoScanning ? FaceScan.Scanning : FaceScan.Failed) : succeeded ? FaceScan.Success : faceGated ? (waiting ? FaceScan.Scanning : FaceScan.Failed) : (agent?.flow?.isResponseRequired || waiting) ? FaceScan.Failed : FaceScan.Scanning

    function answerSudo(reply: string): void {
        // The FIFO check keeps a stale path from becoming a regular file holding the password
        sudoWriter.createObject(root, {
            reply: reply,
            command: ["timeout", "5", "sh", "-c", "[ -p \"$1\" ] && cat > \"$1\"", "sh", sudoFifo]
        });
        sudoFifo = "";
    }

    function cancel(): void {
        if (sudoFifo !== "" && sudoMode) {
            answerSudo("cancel\n");
        } else if (sudoMode) {
            // Howdy can't be stopped from here; sudo falls back to the password dialog once it gives up
            sudoScanning = false;
            sudoFace = false;
        } else {
            agent?.flow?.cancelAuthenticationRequest();
        }
    }

    onPolkitActiveChanged: {
        if (!polkitActive)
            closeBridge.restart();
    }

    Process {
        id: gateCheck

        running: true
        command: ["grep", "-lsE", "^[[:space:]]*auth[[:space:]].*pam_exec\\.so.*expose_authtok.*grep -qz", "/etc/pam.d/polkit-1", "/etc/pam.d/sudo"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.faceGated = text.includes("/polkit-1");
                root.sudoFaceGated = text.includes("/sudo");
            }
        }
    }

    // A short chime when the dialog comes up, so a prompt from a script or a background app isn't missed
    SoundEffect {
        id: chime

        source: Quickshell.shellPath("assets/sounds/auth.wav")
        volume: 0.6
    }

    // After an empty sudo password, the scan shows until caend-askpass --face takes over; without a watcher
    // (sudo run by its full path) nothing would end it, so give up waiting for one
    Timer {
        id: sudoFaceWait

        interval: 2000
        onTriggered: {
            if (root.sudoFifo === "")
                sudoIpc.done();
        }
    }

    Process {
        id: faceCheck

        running: true
        command: ["grep", "-qsE", "^[[:space:]]*auth[[:space:]].*pam_(howdy|visage)\\.so", "/etc/pam.d/polkit-1", "/etc/pam.d/system-auth"]
        onExited: code => root.faceAvailable = code === 0
    }

    Binding {
        target: root
        property: "message"
        value: root.agent?.flow?.message ?? ""
        when: !!root.agent?.flow
        restoreMode: Binding.RestoreNone
    }

    // polkit can end the flow just before it reports success, so keep the window for that gap
    Timer {
        id: closeBridge

        interval: 150
    }

    // Hold the dialog open briefly so the success tick is seen
    // Same for the cross when sudo runs out of tries
    Timer {
        id: denyHold

        interval: 1200
        onTriggered: {
            root.sudoDenied = false;
            root.sudoFace = false;
        }
    }

    Timer {
        id: successHold

        interval: 700
        onTriggered: {
            root.sudoFaceOk = false;
            root.sudoFace = false;
        }
    }

    // Other agents (polkit-gnome, hyprpolkitagent...) register first if autostarted, so stop them before registering ours
    Process {
        running: true
        command: ["pkill", "-f", "polkit-gnome-authentication-agent-1|hyprpolkitagent|polkit-kde-authentication-agent-1|polkit-mate-authentication-agent-1|lxpolkit|lxqt-policykit-agent"]
        onExited: registerDelay.start()
    }

    // polkitd frees the agent slot once it sees the old agent's bus name vanish
    Timer {
        id: registerDelay

        interval: 500
        onTriggered: agentLoader.active = true
    }

    LazyLoader {
        id: agentLoader

        PolkitAgent {
            // No automatic identity switch: each cancelled PAM conversation counts toward pam_faillock's lockout
            onAuthenticationRequestStarted: {
                root.waiting = false;
                root.queued = false;
                root.failed = false;
                root.succeeded = false;
                root.faceRequested = false;
                // Set once here, not bound: a binding would follow the agent's flow to null before the success signal
                root.lastFlow = root.agent?.flow ?? null;
                faceCheck.running = true;
                gateCheck.running = true;
            }
        }
    }

    Connections {
        function onAuthenticationFailed(): void {
            // Only a failure after you submitted is a wrong password; others are sessions polkit restarted.
            // A face miss fails the attempt too (the gate setup stops there so it never counts towards faillock)
            root.failed = root.waiting && !root.faceRequested;
            root.waiting = false;
        }

        function onAuthenticationSucceeded(): void {
            root.succeeded = true;
            if (root.faceAvailable)
                successHold.restart();
        }

        target: root.lastFlow
    }

    IpcHandler {
        id: sudoIpc

        // Called by caend-askpass; returns "ok" once the dialog is up, anything else means use the terminal
        function ask(fifo: string, prompt: string, command: string, retry: string): string {
            const dir = `${Quickshell.env("XDG_RUNTIME_DIR")}/caend-askpass/`;
            if (!fifo.startsWith(dir) || fifo.includes("/.."))
                return "bad fifo";
            // One request at a time: the older one gives up and its sudo fails
            if (root.sudoFifo)
                root.answerSudo("cancel\n");
            sudoFaceWait.stop();
            denyHold.stop();
            root.sudoDenied = false;
            gateCheck.running = true;
            root.sudoFifo = fifo;
            root.sudoPrompt = prompt;
            root.sudoCommand = command;
            // Asked again right after a scan: the face wasn't recognised, the password wasn't wrong
            root.sudoFailed = retry === "1" && !root.sudoScanning;
            // Howdy gave up, since sudo is asking for the password now; a retry keeps showing that
            root.sudoFace = root.sudoScanning || (root.sudoFailed && root.sudoFace);
            root.sudoScanning = false;
            return "ok";
        }

        // The helper went away (Ctrl+C, sudo timed out), so drop its dialog
        function cancel(fifo: string): void {
            if (fifo === root.sudoFifo)
                root.sudoFifo = "";
        }

        // From caend-askpass --face: sudo is running Howdy, so show the scan until it asks or runs the command
        function scan(command: string): void {
            sudoFaceWait.stop();
            denyHold.stop();
            root.sudoDenied = false;
            root.sudoCommand = command;
            root.sudoFailed = false;
            root.sudoFaceOk = false;
            root.sudoFace = true;
            root.sudoScanning = true;
        }

        function faceOk(): void {
            sudoFaceWait.stop();
            if (!root.sudoScanning)
                return;
            root.sudoScanning = false;
            root.sudoFaceOk = true;
            successHold.restart();
        }

        // From caend-askpass --face: sudo logged that it ran out of tries, so show the cross
        function fail(): void {
            sudoFaceWait.stop();
            root.sudoScanning = false;
            root.sudoFaceOk = false;
            root.sudoDenied = true;
            denyHold.restart();
        }

        // sudo finished or ran its command; the success tick (if any) ends on its own
        function done(): void {
            sudoFaceWait.stop();
            root.sudoScanning = false;
            if (!root.sudoFaceOk)
                root.sudoFace = false;
        }

        target: "sudo"
    }

    LazyLoader {
        active: root.polkitActive || root.sudoFifo !== "" || root.sudoScanning || successHold.running || denyHold.running || closeBridge.running

        StyledWindow {
            id: polkitWindow

            function submit(): void {
                if (root.sudoMode) {
                    if (input.text) {
                        root.answerSudo(`ok\n${input.text}\n`);
                    } else if (root.sudoFaceGated && root.sudoFifo !== "") {
                        // Empty password: sudo's PAM scans the face. Show it before the answer closes the
                        // request, so the dialog doesn't blink away until the watcher reports the scan
                        root.sudoFailed = false;
                        root.sudoFace = true;
                        root.sudoScanning = true;
                        sudoFaceWait.restart();
                        root.answerSudo("ok\n\n");
                    }
                    return;
                }

                const flow = root.agent?.flow;
                if (!flow || (!input.text && !root.faceGated))
                    return;

                root.failed = false;
                root.faceRequested = !input.text;
                // howdy is still looking, so PAM hasn't asked for the password yet
                if (!flow.isResponseRequired) {
                    root.queued = true;
                    return;
                }

                // Set waiting before clearing queued so the field never re-enables (which wipes its text)
                const response = input.text;
                root.waiting = true;
                root.queued = false;
                flow.submit(response);
            }

            name: "polkit"
            screen: Quickshell.screens.find(s => Compositor.isFocusedScreen(s)) ?? Quickshell.screens[0]

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            anchors.top: true
            anchors.bottom: true
            anchors.left: true
            anchors.right: true
            Component.onCompleted: chime.play()

            StyledRect {
                anchors.fill: parent
                color: Qt.alpha(Colours.palette.m3scrim, 0.5)
            }

            Connections {
                function onIsResponseRequiredChanged(): void {
                    if (root.queued && root.agent.flow.isResponseRequired)
                        polkitWindow.submit();
                }

                target: root.agent?.flow ?? null
            }

            // A new sudo request (e.g. sudo's retry after a wrong password) starts with an empty field,
            // and so does a switch between sudo and polkit, so one's password never answers the other
            Connections {
                function onSudoFifoChanged(): void {
                    input.text = "";
                }

                function onSudoModeChanged(): void {
                    input.text = "";
                }

                target: root
            }

            StyledRect {
                id: card

                anchors.centerIn: parent
                width: Math.min(parent.width - Tokens.padding.extraLargeIncreased, 420)
                implicitHeight: layout.implicitHeight + Tokens.padding.large * 3
                radius: Tokens.rounding.extraLarge
                color: Colours.tPalette.m3surfaceContainerHigh

                scale: 0.9
                Component.onCompleted: scale = 1

                Behavior on scale {
                    Anim {}
                }

                Elevation {
                    anchors.fill: parent
                    radius: parent.radius
                    z: -1
                    level: 3
                }

                ColumnLayout {
                    id: layout

                    anchors.fill: parent
                    anchors.margins: Tokens.padding.large * 1.5
                    spacing: Tokens.spacing.medium

                    MaterialIcon {
                        Layout.alignment: Qt.AlignHCenter
                        visible: !root.showFace
                        text: "security"
                        color: Colours.palette.m3secondary
                        fontStyle: Tokens.font.icon.large
                    }

                    FaceScan {
                        Layout.alignment: Qt.AlignHCenter
                        visible: root.showFace
                        status: root.faceStatus
                        denied: root.sudoMode && root.sudoDenied
                    }

                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        text: Tr.tr("Authentication required")
                        font: Tokens.font.body.large
                    }

                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        visible: root.showFace
                        animate: true
                        text: root.faceStatus === FaceScan.Success ? Tr.tr("Authenticated") : root.sudoMode && root.sudoDenied ? Tr.tr("Authentication failed") : root.faceStatus === FaceScan.Failed ? Tr.tr("Face not recognised, use your password") : Tr.tr("Looking for your face...")
                        color: Colours.palette.m3onSurfaceVariant
                        font: Tokens.font.body.small
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: root.sudoMode ? Tr.tr("sudo wants to run:\n%1").arg(root.sudoCommand) : root.message
                        color: Colours.palette.m3onSurfaceVariant
                        font: Tokens.font.body.small
                        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    }

                    // Several admins can approve, so show who the password is for and let you switch
                    TextButton {
                        readonly property var flow: root.agent?.flow ?? null // var: qmllint can't see polkit's Identity type
                        readonly property var ids: flow?.identities ?? []
                        readonly property var current: flow?.selectedIdentity ?? null

                        Layout.alignment: Qt.AlignLeft
                        visible: !root.sudoMode && ids.length > 1
                        type: TextButton.Text
                        text: Tr.tr("Password for %1").arg(current?.displayName || current?.string || "?")
                        onClicked: root.agent.flow.selectedIdentity = ids[(ids.indexOf(current) + 1) % ids.length]
                    }

                    StyledTextField {
                        id: input

                        readonly property bool masked: root.sudoMode || !(root.agent?.flow?.responseVisible ?? false)
                        readonly property list<int> shapes: {
                            const shapes = [MaterialShape.Slanted, MaterialShape.Arch, MaterialShape.Fan, MaterialShape.Arrow, MaterialShape.SemiCircle, MaterialShape.Triangle, MaterialShape.Diamond, MaterialShape.ClamShell, MaterialShape.Pentagon, MaterialShape.Gem, MaterialShape.Sunny, MaterialShape.VerySunny, MaterialShape.Cookie4Sided, MaterialShape.Ghostish, MaterialShape.SoftBurst];
                            for (let i = shapes.length - 1; i > 0; i--) {
                                const j = Math.floor(Math.random() * (i + 1));
                                [shapes[i], shapes[j]] = [shapes[j], shapes[i]];
                            }
                            return shapes;
                        }
                        readonly property real shapeSize: Tokens.font.body.medium.pointSize
                        readonly property string prompt: String(root.sudoMode ? root.sudoPrompt : root.agent?.flow?.inputPrompt ?? "").trim().replace(/:$/, "") || Tr.tr("Password")

                        Layout.fillWidth: true
                        focus: true
                        enabled: root.sudoMode ? root.sudoFifo !== "" : !root.waiting && !root.queued
                        placeholderText: root.canScanOnEmpty ? Tr.tr("Password, or Enter for face") : prompt
                        echoMode: masked ? TextInput.Password : TextInput.Normal
                        // Masked input is drawn as end4-style shapes, so hide the real dots and cursor
                        color: masked ? "transparent" : Colours.palette.m3onSurface
                        hideCursor: masked
                        isError: root.sudoMode ? root.sudoFailed : root.failed
                        // polkit's own message says why it failed (e.g. a broken helper), not just "wrong"
                        // With face unlock the latest supplementary error is the face module's, not the password's
                        errorText: !root.sudoMode && !root.showFace && root.agent?.flow?.supplementaryIsError ? root.agent.flow.supplementaryMessage : Tr.tr("Wrong password, try again")
                        onAccepted: submit.clicked()
                        Keys.onEscapePressed: root.cancel()
                        onEnabledChanged: if (enabled) {
                            text = "";
                            forceActiveFocus();
                        }

                        Row {
                            x: input.leftPadding
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.verticalCenterOffset: (input.topPadding - input.bottomPadding) / 2
                            spacing: Tokens.spacing.extraSmall
                            visible: input.masked

                            Repeater {
                                // Only as many shapes as fit in the field
                                // Index list so ScriptModel keeps existing shapes and only animates new ones
                                model: ScriptModel {
                                    values: [...Array(Math.max(0, Math.min(input.text.length, Math.floor((input.width - input.leftPadding - input.rightPadding) / (input.shapeSize + Tokens.spacing.extraSmall) - 1)))).keys()]
                                }

                                // Same pop-in as the lockscreen: grow in wide, then settle at the shape's own size
                                Item {
                                    id: char

                                    required property int index

                                    implicitWidth: input.shapeSize
                                    implicitHeight: input.shapeSize

                                    SequentialAnimation {
                                        running: true

                                        ParallelAnimation {
                                            Anim {
                                                target: char
                                                property: "opacity"
                                                from: 0
                                                to: 1
                                                type: Anim.DefaultEffects
                                            }
                                            Anim {
                                                target: char
                                                property: "scale"
                                                from: 0
                                                to: 1
                                                type: Anim.FastSpatial
                                            }
                                            Anim {
                                                target: char
                                                property: "implicitWidth"
                                                from: input.shapeSize
                                                to: input.shapeSize * 1.3
                                                type: Anim.DefaultEffects
                                            }
                                        }
                                        PauseAnimation {
                                            duration: 180 * Tokens.anim.durations.scale
                                        }
                                        ParallelAnimation {
                                            Anim {
                                                target: charShape
                                                property: "scale"
                                                to: 2 / 3
                                                type: Anim.FastSpatial
                                            }
                                            Anim {
                                                target: char
                                                property: "implicitWidth"
                                                to: input.shapeSize
                                                type: Anim.DefaultEffects
                                            }
                                        }
                                    }

                                    MaterialShape {
                                        id: charShape

                                        anchors.centerIn: parent
                                        implicitSize: input.shapeSize * 1.5
                                        shape: input.shapes[char.index % input.shapes.length] ?? MaterialShape.Circle
                                        color: Colours.palette.m3onSurface
                                    }
                                }
                            }
                        }
                    }

                    RowLayout {
                        Layout.alignment: Qt.AlignRight
                        spacing: Tokens.spacing.medium

                        TextButton {
                            text: Tr.trCtx("Cancel", "button")
                            type: TextButton.Text
                            onClicked: root.cancel()
                        }

                        TextButton {
                            id: submit

                            text: !input.text && root.canScanOnEmpty ? Tr.trCtx("Use face", "button") : Tr.trCtx("Authenticate", "button")
                            type: TextButton.Text
                            disabled: (root.sudoMode ? root.sudoFifo === "" : root.waiting || root.queued) || (!input.text && !root.canScanOnEmpty)
                            onClicked: polkitWindow.submit()
                        }
                    }
                }
            }
        }
    }

    Component {
        id: sudoWriter

        // Writes the reply on stdin, never argv, so the password stays out of the process list
        Process {
            property string reply

            stdinEnabled: true
            running: true
            onRunningChanged: {
                if (!running)
                    return;
                write(reply);
                stdinEnabled = false;
            }
            onExited: destroy()
        }
    }
}
