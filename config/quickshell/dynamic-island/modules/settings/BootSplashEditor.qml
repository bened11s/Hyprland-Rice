pragma ComponentBehavior: Bound
import QtQuick

import qs
import qs.modules.services.config
import qs.modules.services.system
import qs.modules.settings.system

// Einrichten der Plymouth-Animationen unter Arch/CachyOS (meta.editor "splash").
// Die Zeile erscheint nur, solange `boot-splash` fehlt (meta.unless); danach
// stehen an ihrer Stelle die drei Auswahlen fuer Start, Ausschalten, Neustart.
//
// Der Installer (arch/boot-splash/install.sh) legt Themes und den Befehl
// `boot-splash` an, setzt die Startanimation und baut die initramfs neu. Er
// fragt ueber Polkit nach dem Passwort (Dialog der Shell) und braucht
// python-numpy und Pillow – fehlt eines, bleibt der Knopf aus.
Item {
    id: editor

    implicitHeight: 32

    // Neu pruefen, ob `boot-splash` inzwischen da ist (Datei von Hand
    // installiert, anderes Fenster)
    Component.onCompleted: BootSplash.check()

    Row {
        anchors.verticalCenter: parent.verticalCenter
        spacing: 12

        TextButton {
            anchors.verticalCenter: parent.verticalCenter
            label: BootSplash.installing ? I18n.tr("Läuft …") : I18n.tr("Einrichten")
            filled: true
            enabled: !BootSplash.installing && BootSplash.hasPython
            onClicked: BootSplash.install()
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, editor.parent ? editor.parent.width - 140 : implicitWidth)
            text: !BootSplash.hasPython ? I18n.tr("Braucht python-numpy")
                : BootSplash.error !== "" ? BootSplash.error
                : BootSplash.installing ? I18n.tr("Themes und initramfs, dauert eine Minute")
                : I18n.tr("Fragt nach dem Passwort")
            color: (BootSplash.error !== "" || !BootSplash.hasPython) ? Colors.error : Colors.fgSurfaceVariant
            font.family: Config.font
            font.pixelSize: 11
            elide: Text.ElideRight
        }
    }
}
