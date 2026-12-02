pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Greetd
import qs.modules.lock

// greetd login with the same surface as the lock's Pam, so the lock's input field and messages work as-is.
// PAM runs inside greetd. /etc/pam.d/greetd only runs pam_howdy while faceFlag is non-empty (caend-greeter
// install --face), so Enter on an empty password scans the face and a typed password skips the scan.
Scope {
    id: root

    // Read by the lock components (center/*); fingerprint is not offered at login
    property string buffer
    property int state
    property string lockMessage
    // Power actions need a login first (like lock.requirePasswordToPower); run instead of the session
    property list<string> pendingPower
    property string pendingPowerName
    readonly property AuthPart passwd: AuthPart {
        onStartRequested: root.submit()
    }
    readonly property AuthPart fprint: AuthPart {}
    readonly property AuthPart face: AuthPart {
        maxTries: 1
        available: pamFile.text().includes("pam_howdy")
        canAttempt: available && Greetd.state === GreetdState.Inactive
        active: available && root.faceRequested && Greetd.state === GreetdState.Authenticating && !root.promptPending
    }

    property list<var> users: []
    property list<var> sessions: []
    property int userIndex
    property bool userPicked // a manual pick beats the defaults when the session scan finishes later
    property int sessionIndex
    readonly property var user: users[userIndex] ?? null
    readonly property var session: sessions[sessionIndex] ?? null
    property bool promptPending
    property bool faceRequested
    property bool wantRespond
    readonly property bool launching: Greetd.state === GreetdState.ReadyToLaunch || Greetd.state === GreetdState.Launching || Greetd.state === GreetdState.Launched
    readonly property string stateDir: Quickshell.env("CAEND_GREETER_STATE")

    signal flashMsg

    function handleKey(event: KeyEvent): void {
        if (passwd.active || launching)
            return;

        if (event.key === Qt.Key_Enter || event.key === Qt.Key_Return) {
            if (buffer.length > 0)
                submit();
            else if (face.canAttempt)
                startFace();
            return;
        }

        // Typing during a face scan cancels it, like the lock
        if (face.active)
            resetSession();

        if ((event.key === Qt.Key_Backspace || event.key === Qt.Key_U) && (event.modifiers & Qt.ControlModifier)) {
            buffer = "";
        } else if (event.key === Qt.Key_Backspace) {
            buffer = buffer.slice(0, -1);
        } else if (/^[^\x00-\x1F\x7F-\x9F]+$/.test(event.text)) {
            buffer += event.text;
        }
    }

    function startFace(): void {
        if (!user)
            return;
        state = Pam.None;
        lockMessage = "";
        faceRequested = true;
        faceFlag.setText("1");
        Greetd.createSession(user.name);
    }

    function submit(): void {
        if (!user || passwd.active)
            return;
        passwd.active = true;
        state = Pam.None;
        lockMessage = "";
        if (promptPending) {
            respond();
        } else {
            wantRespond = true;
            if (Greetd.state === GreetdState.Inactive) {
                faceFlag.setText("");
                Greetd.createSession(user.name);
            }
        }
    }

    function respond(): void {
        promptPending = false;
        wantRespond = false;
        Greetd.respond(buffer);
        buffer = "";
    }

    function resetSession(): void {
        promptPending = false;
        wantRespond = false;
        faceRequested = false;
        passwd.active = false;
        if (Greetd.state !== GreetdState.Inactive)
            Greetd.cancelSession();
    }

    function fail(error: string): void {
        state = Pam.Error;
        passwd.message = error;
        flashMsg();
        retry.restart();
    }

    function selectUser(index: int): void {
        userPicked = true; // even re-picking the shown account keeps it over the later defaults
        if (index === userIndex)
            return;
        userIndex = index;
        saveLast();
        resetSession();
    }

    function armPower(command: list<string>, name: string): void {
        if (pendingPowerName === name) {
            pendingPower = [];
            pendingPowerName = "";
        } else {
            pendingPower = command;
            pendingPowerName = name;
        }
    }

    function cycleSession(): void {
        if (sessions.length < 2)
            return;
        sessionIndex = (sessionIndex + 1) % sessions.length;
        saveLast();
    }

    function saveLast(): void {
        if (stateDir && user && session)
            lastFile.setText(`${user.name}\n${session.id}\n`);
    }

    function pickDefaults(): void {
        if (users.length === 0 || sessions.length === 0)
            return;
        const [lastUser, lastSession] = lastFile.text().split("\n");
        const u = users.findIndex(x => x.name === (lastUser || syncedUserFile.text().trim()));
        if (!userPicked)
            userIndex = Math.max(0, u);
        // Prefer the last session, then a uwsm-managed Hyprland, then any Hyprland
        let s = sessions.findIndex(x => x.id === lastSession);
        if (s < 0)
            s = sessions.findIndex(x => /hyprland/i.test(x.id) && /uwsm/i.test(x.id));
        if (s < 0)
            s = sessions.findIndex(x => /hyprland/i.test(x.id));
        sessionIndex = Math.max(0, s);
    }

    Connections {
        function onAuthMessage(message: string, error: bool, responseRequired: bool, echoResponse: bool): void {
            if (!responseRequired) {
                // Face scan progress, faillock notices, etc.
                root.lockMessage = message;
                if (error)
                    root.flashMsg();
                return;
            }

            root.promptPending = true;
            if (root.wantRespond)
                root.respond();
            else
                root.passwd.active = false; // A follow-up prompt (e.g. OTP) needs fresh input
        }

        function onAuthFailure(message: string): void {
            root.state = message.includes("locked") ? Pam.MaxTries : Pam.Failed;
            root.lockMessage = message.includes("locked") ? message : "";
            root.buffer = "";
            root.flashMsg();
            retry.restart();
        }

        function onError(error: string): void {
            root.fail(error);
        }

        function onReadyToLaunch(): void {
            root.passwd.active = false;
            if (root.pendingPower.length > 0) {
                Greetd.cancelSession();
                Quickshell.execDetached(root.pendingPower);
                return;
            }
            if (!root.session) {
                root.fail("No Wayland sessions in /usr/share/wayland-sessions");
                return;
            }
            const env = ["XDG_SESSION_TYPE=wayland"];
            if (root.session.desktopNames)
                env.push(`XDG_CURRENT_DESKTOP=${root.session.desktopNames}`, `XDG_SESSION_DESKTOP=${root.session.desktopNames.split(":")[0]}`);
            // One string, like tuigreet: greetd joins cmd with spaces into its own `sh -c "exec ..."`
            Greetd.launch([root.session.exec], env, true);
        }

        target: Greetd
    }

    Timer {
        id: retry

        interval: 800
        onTriggered: root.resetSession()
    }

    Timer {
        interval: 4000
        running: root.state === Pam.Failed || root.state === Pam.Error
        onTriggered: root.state = Pam.None
    }

    // Read by pam_exec in /etc/pam.d/greetd before pam_howdy
    FileView {
        id: faceFlag

        path: "/var/cache/caend-greeter/face"
        printErrors: false
        blockWrites: true
    }

    FileView {
        id: pamFile

        path: "/etc/pam.d/greetd"
    }

    FileView {
        id: lastFile

        path: root.stateDir ? `${root.stateDir}/last` : ""
        printErrors: false
        blockLoading: true
    }

    // The user whose theme and face were synced (caend-greeter sync); preselected on first boot
    FileView {
        id: syncedUserFile

        path: "/var/lib/caend-greeter/user"
        printErrors: false
        blockLoading: true
    }

    FileView {
        path: "/etc/passwd"
        onLoaded: {
            // Real accounts: uid 1000-59999 with a login shell
            root.users = text().split("\n").map(l => l.split(":")).filter(f => f.length >= 7 && +f[2] >= 1000 && +f[2] < 60000 && !/(nologin|false)$/.test(f[6])).map(f => ({
                        name: f[0],
                        displayName: f[4].split(",")[0] || f[0]
                    }));
            root.pickDefaults();
        }
    }

    Process {
        running: true
        // id<TAB>name<TAB>exec<TAB>desktopNames for each Wayland session that isn't hidden
        command: ["sh", "-c", "for f in /usr/share/wayland-sessions/*.desktop /usr/local/share/wayland-sessions/*.desktop; do [ -r \"$f\" ] || continue; grep -qiE '^(Hidden|NoDisplay)=true' \"$f\" && continue; id=${f##*/}; printf '%s\\t%s\\t%s\\t%s\\n' \"${id%.desktop}\" \"$(sed -n 's/^Name=//p' \"$f\" | head -n1)\" \"$(sed -n 's/^Exec=//p' \"$f\" | head -n1 | sed 's/ %[a-zA-Z]//g')\" \"$(sed -n 's/^DesktopNames=//p' \"$f\" | head -n1 | tr ';' ':' | sed 's/:$//')\"; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.sessions = text.trim().split("\n").filter(Boolean).map(l => l.split("\t")).filter(f => f[2]).map(f => ({
                            id: f[0],
                            name: f[1] || f[0],
                            exec: f[2],
                            desktopNames: f[3] ?? ""
                        }));
                root.pickDefaults();
            }
        }
    }

    component AuthPart: QtObject {
        property bool active
        property bool available
        property bool canAttempt
        property int state
        property int tries
        property int maxTries: 1
        property string message

        signal startRequested

        function start(): void {
            startRequested();
        }
    }
}
