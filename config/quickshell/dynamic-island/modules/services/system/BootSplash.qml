pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

// Animationen beim Hochfahren, Ausschalten und Neustart (Plymouth) ueber den
// Befehl `boot-splash`. Den gibt es nur auf NixOS mit dem passenden
// Systemmodul; fehlt er, bleibt `looks` leer und die Zeilen in den
// Einstellungen weg.
Singleton {
    id: root

    // Schluessel aus Config.qml -> Argumente vor dem Namen
    readonly property var args: ({ bootSplash: [], exitSplash: ["aus"], rebootSplash: ["neustart"] })
    // Schluessel -> gesetzte Animation
    property var looks: ({})

    // Fragt ueber Polkit nach dem Passwort
    function set(key: string, look: string): void {
        if (look !== root.looks[key] && !writer.running)
            writer.exec(["boot-splash"].concat(root.args[key], look));
    }

    Process {
        id: reader

        running: true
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
        onExited: reader.running = true
    }
}
