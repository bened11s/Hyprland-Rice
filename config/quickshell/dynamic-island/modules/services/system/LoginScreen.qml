pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

// Login-Screen ueber den Befehl `login-screen` (NixOS, /etc/nixos/login-screen).
// Fehlt er, bleibt `styles` leer und die Seite in den Einstellungen weg. Die
// Einstellungen (Config.login) holt sich der Dienst login-screen-sync selbst.
Singleton {
    id: root

    readonly property string builtin: "streifen"
    property var styles: []
    readonly property bool available: root.styles.length > 0
    readonly property var custom: root.styles.filter(s => s !== root.builtin)
    property string error: ""

    // Fragen ueber Polkit nach dem Passwort
    function install(): void {
        root.run(["sh", "-c", 'dir=$(zenity --file-selection --directory) || exit 0; exec login-screen install "$dir"']);
    }

    function remove(name: string): void {
        root.run(["login-screen", "remove", name]);
    }

    function preview(): void {
        Quickshell.execDetached(["login-screen", "preview"]);
    }

    function run(cmd: var): void {
        if (writer.running)
            return;
        root.error = "";
        writer.exec(cmd);
    }

    Process {
        id: reader

        running: true
        command: ["sh", "-c", "login-screen list 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: root.styles = text.trim().split("\n").filter(s => s !== "")
        }
    }

    Process {
        id: writer

        stderr: StdioCollector {
            id: problem
        }
        onExited: code => {
            // 126/127: Passwort-Dialog abgebrochen
            if (code !== 0 && code !== 126 && code !== 127)
                root.error = problem.text.trim().replace(/^login-screen: /, "");
            reader.running = true;
        }
    }
}
