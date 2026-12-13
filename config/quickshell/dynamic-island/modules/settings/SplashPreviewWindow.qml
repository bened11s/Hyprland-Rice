pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.settings
import qs.modules.services.config

import qs

// Kleines Fenster, das eine Animation aus der Vorschau abspielt:
// dieselbe Bildfolge wie Plymouth, 20 Bilder im Kreis, schwarzer Grund.
// Geoeffnet aus Einstellungen > Aussehen > "Eigene Animationen"
// (SettingsState.showPreview), geschlossen per Klick, Esc oder Fensterknopf.
// Schwebend und mittig setzt es die Fenster-Regel in rice.lua, ein xdg-Toplevel
// (wie SettingsWindow.qml) – keine Layer-Oberflaeche, damit man es bewegen und
// mit SUPER + C schliessen kann.
LazyLoader {
    active: SettingsState.preview !== null

    FloatingWindow {
        id: win

        readonly property var job: SettingsState.preview ?? ({})
        readonly property string dir: job.dir ?? ""
        readonly property string label: job.title ?? ""

        // Anzahl der Bilder im Ordner (aus dem Dateinamen gezaehlt, die
        // Bildfolge heisst 0.png, 1.png …)
        property int count: 0
        readonly property int frame: count > 0 ? Math.floor(clock.elapsedTime * 20) % count : 0

        title: "dynamic-island-splash"
        color: "black"
        implicitWidth: 620
        implicitHeight: 500

        onClosed: SettingsState.closePreview()
        Component.onCompleted: refresh()
        // Andere Animation gewaehlt: Bilder neu zaehlen (das Fenster bleibt
        // dasselbe, nur `job` wechselt)
        onDirChanged: {
            count = 0;
            refresh();
        }

        function refresh(): void {
            counter.running = false;
            counter.running = true;
        }

        Shortcut {
            sequence: "Escape"
            onActivated: SettingsState.closePreview()
        }

        FrameAnimation {
            id: clock
            running: win.visible
        }

        Image {
            anchors.fill: parent
            anchors.margins: 16
            anchors.bottomMargin: 44
            fillMode: Image.PreserveAspectFit
            asynchronous: false
            cache: true
            // klein dekodieren: die Bilder sind bis 720 px gross, im Fenster
            // reichen 620 – das haelt das Abspielen fluessig
            sourceSize: Qt.size(win.width - 32, win.height - 60)
            source: win.count > 0 ? "file://" + win.dir + "/" + win.frame + ".png" : ""
        }

        Text {
            id: hint

            anchors {
                left: parent.left
                right: parent.right
                bottom: parent.bottom
                margins: 12
            }
            horizontalAlignment: Text.AlignHCenter
            text: win.label !== "" ? win.label + " – " + I18n.tr("Klick oder Esc schließt") : I18n.tr("Klick oder Esc schließt")
            color: Colors.alpha(Colors.fgSurfaceVariant, 0.8)
            font.family: Config.font
            font.pixelSize: 11
        }

        MouseArea {
            anchors.fill: parent
            onClicked: SettingsState.closePreview()
        }

        Process {
            id: counter

            command: ["sh", "-c", "ls -1 \"" + win.dir + "\"/*.png 2>/dev/null | wc -l"]
            stdout: StdioCollector {
                onStreamFinished: win.count = parseInt(text.trim()) || 0
            }
        }
    }
}
