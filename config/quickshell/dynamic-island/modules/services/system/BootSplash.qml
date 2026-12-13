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
    // Schluessel -> Animationen, die es auf diesem Rechner gibt. Aus dem
    // System gelesen, damit selbst hinzugefuegte (import.sh) mit auftauchen.
    property var themes: ({ bootSplash: [], exitSplash: [], rebootSplash: [] })
    // Eigene Animation wird gerade gebaut
    property bool importing: false
    property string importStatus: ""

    // "aus-punkte" -> "Punkte", "netz" -> "Netz"
    function labelOf(look: string): string {
        return String(look).replace(/^(aus|neustart)-/, "").split("-").filter(part => part !== "")
            .map(part => part.charAt(0).toUpperCase() + part.slice(1)).join(" ");
    }

    function namesOf(key: string): var {
        return root.themes[key] ?? [];
    }

    function labelsOf(key: string): var {
        const out = {};
        for (const look of root.namesOf(key))
            out[look] = root.labelOf(look);
        return out;
    }

    // Eigene Animation aus Datei oder YouTube-Link (fragt nach dem Passwort,
    // baut nur Bilder; gesetzt wird sie danach ueber die Auswahl)
    function add(source: string): void {
        const what = source.trim();
        if (root.importing || what === "")
            return;
        root.importing = true;
        root.importStatus = "";
        root.error = "";
        importer.exec(["sh", "-c", root.importScript + " " + root.quote(what)]);
    }

    function quote(text: string): string {
        return "'" + text.replace(/'/g, "'\\''") + "'";
    }

    // Repo-Wurzel ueber den Symlink ~/.config/hypr -> <repo>/config/hypr;
    // dort liegt arch/boot-splash/install.sh. `~` wird von der Shell des
    // angemeldeten Nutzers expandiert – pkexec setzt HOME auf /root, deshalb
    // darf der Pfad nicht erst als root aufgeloest werden.
    readonly property string installScript: "d=$(dirname \"$(dirname \"$(readlink -f ~/.config/hypr)\")\"); "
        + "exec pkexec \"$d/arch/boot-splash/install.sh\""
    readonly property string importScript: "d=$(dirname \"$(dirname \"$(readlink -f ~/.config/hypr)\")\"); "
        + "exec pkexec \"$d/arch/boot-splash/import.sh\""

    // Fragt ueber Polkit nach dem Passwort
    function set(key: string, look: string): void {
        if (look !== root.looks[key] && !writer.running) {
            root.error = "";
            writer.exec(["boot-splash"].concat(root.args[key], look));
        }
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
        listing.running = false;
        listing.running = true;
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
        id: listing

        // Nur Verzeichnisse mit einem 0.png sind spielbar; Plymouth-Themes
        // heissen wie ihr Ordner, die Ausschalt-/Neustart-Folgen liegen mit
        // Praefix unter /usr/local/share/boot-splash
        command: ["sh", "-c",
            "for d in /usr/share/plymouth/themes/*/0.png; do [ -e \"$d\" ] && basename \"$(dirname \"$d\")\"; done; "
            + "echo ---; "
            + "for d in /usr/local/share/boot-splash/aus-*/0.png; do [ -e \"$d\" ] && basename \"$(dirname \"$d\")\"; done; "
            + "echo ---; "
            + "for d in /usr/local/share/boot-splash/neustart-*/0.png; do [ -e \"$d\" ] && basename \"$(dirname \"$d\")\"; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                const [boot, exit, reboot] = text.split("\n---\n");
                const lines = part => (part ?? "").split("\n").filter(line => line !== "");
                root.themes = {
                    bootSplash: lines(boot),
                    exitSplash: lines(exit).map(name => name.replace(/^aus-/, "")),
                    rebootSplash: lines(reboot).map(name => name.replace(/^neustart-/, ""))
                };
            }
        }
    }

    Process {
        id: importer

        stderr: StdioCollector {
            id: importProblem
        }
        stdout: StdioCollector {
            id: importOutput
        }
        onExited: code => {
            root.importing = false;
            if (code === 0) {
                const last = importOutput.text.trim().split("\n").pop() ?? "";
                root.importStatus = last.replace(/^fertig: /, "");
            } else if (code !== 126 && code !== 127) {
                const line = (importProblem.text.trim() || importOutput.text.trim()).split("\n").filter(l => l !== "").pop() ?? "";
                root.error = line.replace(/^.*(import\.sh|sh): /, "");
            }
            root.check();
        }
    }

    Process {
        id: writer

        stderr: StdioCollector {
            id: writeProblem
        }
        // Abgebrochen oder nicht: danach gilt, was wirklich gesetzt ist.
        // Fehler (z. B. "ungueltiger Name") sichtbar machen, sonst passiert
        // beim Klicken scheinbar nichts.
        onExited: code => {
            if (code !== 0 && code !== 126 && code !== 127) {
                const line = writeProblem.text.trim().split("\n").filter(l => l !== "").pop() ?? "";
                if (line !== "")
                    root.error = line.replace(/^.*(boot-splash|sh): /, "");
            }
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
