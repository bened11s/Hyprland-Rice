pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

// Alle Konten des Rechners (Einstellungen > Nutzer, UsersEditor.qml); das
// eigene bedient User.qml. Schreiben macht usermgr.py ueber AccountsService,
// polkit fragt nach dem Passwort (Dialog der Shell).
Singleton {
    id: root

    // [{ uid, user, name, face, admin, locked, self, online }], das eigene zuerst
    property var list: []
    readonly property int admins: root.list.filter(u => u.admin).length

    // Login des Kontos, das die Bearbeiten-Seite zeigt
    property string selected: ""
    readonly property var current: root.list.find(u => u.user === root.selected) ?? null

    // Laufende Aktion ("user-add", "user-name", …) und ihr Ergebnis
    property string busy: ""
    property string lastError: ""
    property string lastDone: ""

    // Login des Kontos, das gerade Dynamic Island bekommt
    property string settingUp: ""
    property int faceVersion: 0

    function faceUrl(u: var): url {
        return u?.face ? `file://${u.face}?v=${root.faceVersion}` : "";
    }

    function refresh(): void {
        listProc.running = true;
    }

    function add(login: string, name: string, admin: bool, rice: bool, password: string): void {
        if (root.busy !== "")
            return;
        writer.rice = rice ? login : "";
        root.run(["user-add", login, name, admin ? "1" : "0"], password);
    }

    function setName(name: string): void {
        root.change("user-name", [name]);
    }

    function setAdmin(on: bool): void {
        root.change("user-admin", [on ? "1" : "0"]);
    }

    function setLocked(on: bool): void {
        root.change("user-lock", [on ? "1" : "0"]);
    }

    function setPassword(password: string): void {
        root.change("user-password", [], password);
    }

    function remove(wipe: bool): void {
        root.change("user-delete", [wipe ? "1" : "0"]);
    }

    function pickFace(): void {
        if (root.busy !== "" || !root.current)
            return;
        root.lastError = "";
        root.busy = "user-face";
        pickProc.uid = `${root.current.uid}`;
        pickProc.running = true;
    }

    function change(op: string, args: var, secret: var): void {
        if (root.busy === "" && root.current)
            root.run([op, `${root.current.uid}`].concat(args), secret ?? "");
    }

    function command(args: var): var {
        return ["python3", "-I", User.helper].concat(args);
    }

    function run(args: var, secret: string): void {
        root.lastError = "";
        root.busy = args[0];
        writer.secret = secret;
        writer.command = root.command(args);
        writer.running = true;
    }

    Component.onCompleted: root.refresh()

    Process {
        id: listProc

        command: root.command(["users"])
        stdout: StdioCollector { id: listOut }
        onExited: {
            const r = User.parse(listOut.text);
            if (r.ok)
                root.list = r.users;
        }
    }

    // Passwort ueber stdin, nie in der Kommandozeile
    Process {
        id: writer

        property string secret: ""
        property string rice: ""

        stdinEnabled: true
        stdout: StdioCollector { id: writerOut }
        onStarted: {
            writer.write(writer.secret + "\n");
            writer.secret = "";
        }
        onExited: {
            const op = root.busy;
            const r = User.parse(writerOut.text);
            if (r.ok) {
                root.lastDone = op;
                if (op === "user-face")
                    root.faceVersion++;
                if (op === "user-add" && writer.rice !== "") {
                    root.settingUp = writer.rice;
                    riceProc.running = true;
                }
            } else {
                root.lastError = r.error ?? "";
            }
            root.busy = "";
            root.refresh();
        }
    }

    Process {
        id: pickProc

        property string uid: ""

        command: root.command(["pick"])
        stdout: StdioCollector { id: pickOut }
        onExited: {
            const r = User.parse(pickOut.text);
            if (r.ok && r.path) {
                root.run(["user-face", pickProc.uid, r.path], "");
            } else {
                root.lastError = r.ok ? "" : (r.error ?? "");
                root.busy = "";
            }
        }
    }

    // Laeuft neben allem anderen her (git clone, dauert)
    Process {
        id: riceProc

        command: root.command(["user-rice", root.settingUp])
        stdout: StdioCollector { id: riceOut }
        onExited: {
            const r = User.parse(riceOut.text);
            if (!r.ok)
                root.lastError = r.error ?? "";
            root.settingUp = "";
        }
    }
}
