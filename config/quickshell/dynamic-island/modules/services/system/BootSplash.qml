pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

// Animationen beim Hochfahren, Ausschalten und Neustart (Plymouth) ueber den
// Befehl `boot-splash`. Auf NixOS kommt er aus dem Systemmodul, unter
// Arch/CachyOS aus arch/boot-splash/install.sh. Fehlt er, bleibt `looks` leer,
// `available` ist falsch und die Auswahlzeilen in den Einstellungen weg –
// stattdessen bietet die Zeile "Animationen einrichten" den Installer an.
Singleton {
    id: root

    // Schluessel aus Config.qml -> Argumente vor dem Namen
    readonly property var args: ({ bootSplash: [], exitSplash: ["aus"], rebootSplash: ["neustart"] })
    // Schluessel -> gesetzte Animation
    property var looks: ({})
    // `boot-splash` im PATH?
    property bool available: false
    // python-numpy und Pillow fuer render.py/ausschalten.py des Installers
    property bool hasPython: false
    property bool installing: false
    // Meldung des Installers, wenn etwas schiefging
    property string error: ""

    // Repo-Wurzel ueber den Symlink ~/.config/hypr -> <repo>/config/hypr;
    // dort liegt arch/boot-splash/install.sh. `~` wird von der Shell des
    // angemeldeten Nutzers expandiert – pkexec setzt HOME auf /root, deshalb
    // darf der Pfad nicht erst als root aufgeloest werden.
    readonly property string installScript: "d=$(dirname \"$(dirname \"$(readlink -f ~/.config/hypr)\")\"); "
        + "exec pkexec \"$d/arch/boot-splash/install.sh\""

    // Fragt ueber Polkit nach dem Passwort
    function set(key: string, look: string): void {
        if (look !== root.looks[key] && !writer.running)
            writer.exec(["boot-splash"].concat(root.args[key], look));
    }

    // Einrichten (fragt nach dem Passwort, baut die initramfs neu)
    function install(): void {
        if (root.installing)
            return;
        root.error = "";
        root.installing = true;
        installer.exec(["pkexec", "sh", "-c", root.installScript]);
    }

    // Stand neu lesen – beim Start und nach dem Einrichten
    function check(): void {
        probe.running = false;
        probe.running = true;
        python.running = false;
        python.running = true;
    }

    Component.onCompleted: root.check()

    Process {
        id: probe

        // command -v sagt nichts, wenn der Befehl fehlt
        command: ["sh", "-c", "command -v boot-splash"]
        onExited: code => {
            root.available = code === 0;
            if (root.available)
                reader.running = true;
        }
    }

    Process {
        id: python

        command: ["python3", "-c", "import numpy, PIL"]
        onExited: code => root.hasPython = code === 0
    }

    Process {
        id: reader

        command: ["sh", "-c", "{ boot-splash && boot-splash aus && boot-splash neustart; } 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                const [boot, exit, reboot] = text.trim().split("\n");
                root.looks = { bootSplash: boot, exitSplash: exit, rebootSplash: reboot };
            }
        }
    }

    Process {
        id: writer

        // Abgebrochen oder nicht: danach gilt, was wirklich gesetzt ist
        onExited: {
            reader.running = false;
            reader.running = true;
        }
    }

    Process {
        id: installer

        stderr: StdioCollector {
            id: problem
        }
        stdout: StdioCollector {
            id: output
        }
        onExited: code => {
            root.installing = false;
            // 126/127: Passwort-Dialog abgebrochen
            if (code !== 0 && code !== 126 && code !== 127) {
                const line = (problem.text.trim() || output.text.trim()).split("\n").filter(l => l !== "").pop() ?? "";
                root.error = line.replace(/^.*(install\.sh|sh): /, "");
            }
            if (code !== 0)
                console.log("boot-splash install: code " + code + "\n" + problem.text.trim() + "\n" + output.text.trim());
            root.check();
        }
    }
}
