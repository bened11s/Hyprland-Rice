pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io

import qs
import qs.modules.services.config
import qs.modules.services.system
import qs.modules.settings
import qs.modules.settings.system

// Zeile "Eigene Animationen" (meta.editor "splash"):
//
//  - ohne `boot-splash`: Knopf "Einrichten" (arch/boot-splash/install.sh)
//  - mit `boot-splash`: Vorschau der drei gesetzten Animationen und
//    "Hinzufügen" aus einer Datei oder einem YouTube-Link (arch/boot-splash/
//    import.sh). Die neue Animation taucht danach in der Auswahl
//    "Animation beim Hochfahren" auf.
//
// Beide Skripte laufen ueber pkexec (Passwortdialog der Shell). Der
// Repo-Pfad wird in der Shell des Nutzers aufgeloest – pkexec setzt HOME
// auf /root (siehe BootSplash.qml).
Item {
    id: editor

    implicitHeight: column.implicitHeight

    // Neu pruefen, was es inzwischen gibt (Datei von Hand installiert,
    // anderes Fenster)
    Component.onCompleted: BootSplash.check()

    // Gesetzte Animation je Auswahlschluessel (Config.appearance)
    function lookOf(key: string): string {
        if (key === "bootSplash")
            return Config.appearance.bootSplash;
        if (key === "exitSplash")
            return Config.appearance.exitSplash;
        return Config.appearance.rebootSplash;
    }

    Column {
        id: column

        width: parent.width
        spacing: 10

        // ---------------------------------------------------------- kein Befehl
        Row {
            visible: !BootSplash.available
            spacing: 12

            TextButton {
                label: BootSplash.installing ? I18n.tr("Läuft …") : I18n.tr("Einrichten")
                filled: true
                enabled: !BootSplash.installing && BootSplash.hasPython
                onClicked: BootSplash.install()
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, editor.width - 150)
                wrapMode: Text.WordWrap
                text: BootSplash.error !== "" ? BootSplash.error
                    : !BootSplash.hasPython ? I18n.tr("Braucht python-numpy")
                    : BootSplash.installing ? I18n.tr("Themes und initramfs, dauert eine Minute")
                    : I18n.tr("Fragt nach dem Passwort")
                color: BootSplash.error !== "" ? Colors.error : Colors.alpha(Colors.fgSurfaceVariant, 0.85)
                font.family: Config.font
                font.pixelSize: 11
            }
        }

        // ------------------------------------------------------------ mit Befehl
        Row {
            visible: BootSplash.available
            spacing: 8

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: I18n.tr("Vorschau")
                color: Colors.fgSurfaceVariant
                font.family: Config.font
                font.pixelSize: 12
            }

            Repeater {
                model: [
                    { kind: "start", key: "bootSplash", title: I18n.tr("Start") },
                    { kind: "aus", key: "exitSplash", title: I18n.tr("Ausschalten") },
                    { kind: "neustart", key: "rebootSplash", title: I18n.tr("Neustart") }
                ]

                delegate: TextButton {
                    required property var modelData

                    readonly property string look: editor.lookOf(modelData.key)

                    label: modelData.title
                    tonal: true
                    enabled: look !== ""
                    onClicked: SettingsState.showPreview(modelData.kind, look, BootSplash.labelOf(look))
                }
            }
        }

        Row {
            visible: BootSplash.available
            spacing: 8

            TextButton {
                label: BootSplash.importing ? I18n.tr("Lädt …") : I18n.tr("Aus Datei …")
                tonal: true
                enabled: !BootSplash.importing
                onClicked: picker.running = true
            }

            Rectangle {
                width: 240
                height: 30
                radius: 8
                color: Colors.alpha(Colors.fgSurface, 0.06)

                TextInput {
                    id: link

                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    verticalAlignment: TextInput.AlignVCenter
                    color: Colors.fgSurface
                    font.family: Config.font
                    font.pixelSize: 12
                    clip: true
                    selectByMouse: true
                    enabled: !BootSplash.importing
                    onAccepted: {
                        BootSplash.add(link.text);
                        link.text = "";
                    }
                }

                Text {
                    anchors {
                        left: parent.left
                        leftMargin: 10
                        verticalCenter: parent.verticalCenter
                    }
                    visible: link.text === ""
                    text: I18n.tr("YouTube-Link einfügen")
                    color: Colors.alpha(Colors.fgSurfaceVariant, 0.7)
                    font.family: Config.font
                    font.pixelSize: 12
                }
            }

            TextButton {
                label: I18n.tr("Laden")
                filled: link.text.trim() !== "" && !BootSplash.importing
                enabled: link.text.trim() !== "" && !BootSplash.importing
                onClicked: {
                    BootSplash.add(link.text);
                    link.text = "";
                }
            }
        }

        Text {
            width: parent.width
            visible: text !== ""
            wrapMode: Text.WordWrap
            text: BootSplash.importing ? I18n.tr("Holt die Bilder, dauert einen Moment")
                : BootSplash.error !== "" ? BootSplash.error
                : BootSplash.importStatus !== "" ? I18n.tr("Hinzugefügt: %1 – oben auswählen").arg(BootSplash.importStatus)
                : ""
            color: BootSplash.error !== "" ? Colors.error : Colors.alpha(Colors.fgSurfaceVariant, 0.85)
            font.family: Config.font
            font.pixelSize: 11
        }
    }

    // Dateiauswahl (zenity, wie beim Login-Screen-Installer)
    Process {
        id: picker

        command: ["zenity", "--file-selection",
            "--title=" + I18n.tr("Animation wählen"),
            "--file-filter=" + I18n.tr("Video oder Bild") + " | *.mp4 *.webm *.mkv *.mov *.gif *.webp *.png *.jpg"]
        stdout: StdioCollector {
            onStreamFinished: {
                const path = text.trim();
                if (path !== "")
                    BootSplash.add(path);
            }
        }
    }
}
