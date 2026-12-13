import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Greetd

// Alles, was ein Login-Stil braucht (Eigenschaft `login`, siehe README.md):
// Nutzer, Anmeldung ueber greetd, Sitzungen, Einstellungen.
Scope {
    id: root

    readonly property bool demo: Quickshell.env("LOGIN_DEMO") === "1"
    readonly property string dataDir: Quickshell.env("LOGIN_DATA") || "/var/lib/login-screen"
    readonly property string screenDir: Quickshell.env("LOGIN_SCREENS") || root.dataDir + "/screens"

    // ---- Schnittstelle fuer Stile ----
    // [{ name, label, wallpaper, face, accent }]
    readonly property var users: root.accounts.map(u => ({
        name: u.name,
        label: u.label,
        wallpaper: `file://${root.dataDir}/users/${u.name}/wallpaper.jpg`,
        face: `file://${root.dataDir}/users/${u.name}/face.png`,
        accent: root.accents[u.name] ?? "#9fcedd"
    }))
    // Ersatz, wenn das Wallpaper fehlt oder kaputt ist
    readonly property url fallback: Qt.resolvedUrl("fallback.jpg")
    property int index: 0
    readonly property var user: root.users[root.index] ?? null
    // idle | checking | failed | success
    property string phase: "idle"
    property string message: ""
    // Zaehlt je Fehlversuch hoch (zum Wackeln)
    property int failures: 0
    readonly property bool busy: root.phase === "checking" || root.phase === "success"
    property var sessions: []
    property int sessionIndex: 0
    readonly property date now: clock.date
    property var config: root.defaults

    function select(i: int): void {
        const n = root.users.length;
        if (root.busy || n === 0)
            return;
        Greetd.cancelSession();
        root.index = (i + n) % n;
        root.phase = "idle";
        root.message = "";
    }

    function submit(password: string): void {
        if (root.busy || !root.user)
            return;
        root.phase = "checking";
        root.message = "";
        if (root.demo) {
            demoTimer.ok = password !== "falsch";
            demoTimer.restart();
        } else if (Greetd.state === GreetdState.Authenticating) {
            // zweite Rueckfrage von PAM (Code, abgelaufenes Passwort)
            Greetd.respond(password);
        } else {
            root.secret = password;
            Greetd.createSession(root.user.name);
        }
    }

    function nextSession(): void {
        if (root.sessions.length > 0)
            root.sessionIndex = (root.sessionIndex + 1) % root.sessions.length;
    }

    function reboot(): void { root.power("reboot"); }
    function poweroff(): void { root.power("poweroff"); }

    // ---- innen ----
    readonly property var defaults: ({
        style: "streifen", blur: 0, dim: 0, size: 100, accent: true, clock: true, date: true,
        session: true, power: true, monitor: "auto", others: "wallpaper"
    })
    property var accents: ({})
    property var accounts: []
    property string secret: ""

    function power(verb: string): void {
        if (!root.demo)
            // Animation (../../boot-splash) einmal ganz zeigen, dann erst ausschalten
            Quickshell.execDetached(["sh", "-c", "exit-animation $0 & sleep 3; systemctl $0 || kill $!", verb]);
    }

    function fail(text: string): void {
        root.secret = "";
        root.phase = "failed";
        root.message = text;
        root.failures++;
    }

    function parse(text: string, fallback: var): var {
        try {
            return JSON.parse(text) ?? fallback;
        } catch (e) {
            return fallback;
        }
    }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    Connections {
        target: Greetd

        function onAuthMessage(message: string, error: bool, responseRequired: bool, echoResponse: bool): void {
            if (!responseRequired) {
                root.message = message;
            } else if (root.secret !== "") {
                Greetd.respond(root.secret);
                root.secret = "";
            } else {
                root.message = message;
                root.phase = "idle";
            }
        }

        function onAuthFailure(message: string): void {
            root.fail(/locked|gesperrt/i.test(root.message) ? "Zu viele Fehlversuche, kurz warten" : "Falsches Passwort");
        }

        function onError(error: string): void {
            // nach einem falschen Passwort folgt noch ein Fehler vom Abbrechen
            if (root.busy)
                root.fail("Anmeldung nicht möglich");
        }

        function onReadyToLaunch(): void {
            root.message = "";
            root.phase = "success";
            launch.restart();
        }
    }

    // Der Stil spielt in dieser Zeit seinen Abgang
    Timer {
        id: launch
        interval: 650
        onTriggered: {
            if (root.demo) {
                root.phase = "idle";
                return;
            }
            const s = root.sessions[root.sessionIndex];
            if (!s) {
                Greetd.cancelSession();
                root.fail("Keine Sitzung gefunden");
                return;
            }
            last.setText(JSON.stringify({ user: root.user.name, session: s.id }));
            // Zeichen fuer den Starter (default.nix): kein Rueckfall auf ReGreet
            okFile.setText("ok");
            // ins Journal statt auf die Konsole, sonst blitzt der Text vor und nach der Sitzung auf
            Greetd.launch(["systemd-cat", "-t", s.id].concat(s.exec), ["XDG_SESSION_TYPE=wayland", "XDG_SESSION_DESKTOP=" + s.desktop, "XDG_CURRENT_DESKTOP=" + s.desktop], true);
        }
    }

    Timer {
        id: demoTimer
        property bool ok: true
        interval: 700
        onTriggered: {
            if (!ok)
                return root.fail("Falsches Passwort");
            root.phase = "success";
            launch.restart();
        }
    }

    FileView {
        path: "/etc/passwd"
        blockLoading: true
        onLoaded: {
            root.accounts = text().split("\n").map(l => l.split(":"))
                .filter(f => f.length === 7 && +f[2] >= 1000 && +f[2] < 30000 && !/(nologin|false)$/.test(f[6]))
                .map(f => ({ name: f[0], label: f[4].split(",")[0] || f[0] }));
            root.restore();
        }
    }

    FileView {
        path: Quickshell.env("LOGIN_SESSIONS") || ""
        blockLoading: true
        onLoaded: {
            root.sessions = root.parse(text(), []);
            root.restore();
        }
    }

    FileView {
        id: last
        path: root.dataDir + "/state/last.json"
        printErrors: false
        blockLoading: true
        blockWrites: true
        onLoaded: root.restore()
    }

    FileView {
        id: okFile
        path: root.demo ? "" : Quickshell.env("XDG_RUNTIME_DIR") + "/login-screen-ok"
        printErrors: false
        preload: false
        blockWrites: true
    }

    // Zuletzt angemeldeten Nutzer und Sitzung vorwaehlen
    function restore(): void {
        const l = root.parse(last.text(), {});
        root.index = Math.max(0, root.accounts.findIndex(u => u.name === l.user));
        root.sessionIndex = Math.max(0, root.sessions.findIndex(s => s.id === l.session));
    }

    FileView {
        path: root.dataDir + "/config.json"
        printErrors: false
        blockLoading: true
        watchChanges: root.demo
        onFileChanged: reload()
        onLoaded: root.config = Object.assign({}, root.defaults, root.parse(text(), {}))
    }

    Variants {
        model: root.accounts

        Scope {
            id: scheme

            required property var modelData

            FileView {
                path: `${root.dataDir}/users/${scheme.modelData.name}/accent`
                printErrors: false
                blockLoading: true
                onLoaded: {
                    const c = text().trim();
                    if (/^#[0-9a-f]{6}$/i.test(c))
                        root.accents = Object.assign({}, root.accents, { [scheme.modelData.name]: c });
                }
            }
        }
    }
}
