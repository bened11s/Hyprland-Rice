pragma ComponentBehavior: Bound
import QtQuick

import qs
import qs.modules.services.config
import qs.modules.services.plugins
import qs.modules.services.system

// Startdatum des Zaehlers "Microslopfrei seit" (meta.editor "freesince").
//
// Geraetespezifisch: das Feld gilt nur fuer diesen Rechner (shell.json).
// Angezeigt wird TT.MM.JJJJ (so tippt man das hier), gespeichert ISO
// JJJJ-MM-TT; beides wird als Eingabe akzeptiert. Leer heisst "nimm das
// Installationsdatum dieses Geraets" (SystemStats). Rechts daneben steht die
// Tageszahl, damit man sofort sieht, ob das Datum passt – bei leerem Feld ist
// das die automatische Zahl.
Item {
    id: editor

    readonly property string typed: input.text.trim()
    // Kann beim ersten Laden noch fehlen -> wie "leer" behandeln
    readonly property string saved: Config.notch.freeSince ?? ""
    // Tippfehler nicht stillschweigend verwerfen, sondern roetlich melden
    property bool invalid: false

    // ISO -> Anzeige
    function shown(iso: string): string {
        const m = iso.match(/^(\d{4})-(\d{2})-(\d{2})$/);
        return m ? m[3] + "." + m[2] + "." + m[1] : iso;
    }

    // Eingabe -> ISO, "" = kein gueltiges Datum. Nimmt 2026-05-14 und
    // 14.05.2026 (auch 14.5.26, Schraegstriche erlaubt) und prueft den
    // Kalender (31.02. faellt durch).
    function toIso(s: string): string {
        let m = s.match(/^(\d{4})-(\d{1,2})-(\d{1,2})$/);
        let y, mo, d;
        if (m) {
            y = +m[1]; mo = +m[2]; d = +m[3];
        } else if ((m = s.match(/^(\d{1,2})[.\/](\d{1,2})[.\/](\d{2,4})$/))) {
            d = +m[1]; mo = +m[2]; y = +m[3];
            if (y < 100)
                y += 2000;
        } else {
            return "";
        }
        const dt = new Date(y, mo - 1, d);
        if (dt.getFullYear() !== y || dt.getMonth() !== mo - 1 || dt.getDate() !== d)
            return "";
        const pad = n => (n < 10 ? "0" : "") + n;
        return y + "-" + pad(mo) + "-" + pad(d);
    }

    readonly property string validIso: editor.toIso(editor.typed)

    // Startdatum nie mit der Uhrzeit von heute verwechseln: daysSince rechnet
    // ab Mitternacht des Tages, deshalb kommen ganze Tage heraus
    readonly property int previewDays: editor.typed === "" ? SystemStats.freeDays
                                                           : SystemStats.daysSince(editor.validIso)

    implicitHeight: 32

    // Gueltiges Datum uebernehmen; bei Unsinn stehen lassen und markieren
    function commit(): void {
        const iso = editor.toIso(editor.typed);
        if (iso === "") {
            editor.invalid = editor.typed !== "";
            return;
        }
        editor.invalid = false;
        if (iso !== editor.saved)
            Plugins.set("notch", "freeSince", iso);
        input.text = editor.shown(iso);
    }

    function resetAuto(): void {
        editor.invalid = false;
        if (editor.saved !== "")
            Plugins.set("notch", "freeSince", "");
        input.text = "";
    }

    Component.onCompleted: input.text = editor.shown(editor.saved)

    // Von aussen geaendert (Automatisch, anderes Geraet, Datei von Hand):
    // nur nachziehen, wenn gerade niemand tippt
    Connections {
        target: Config.notch

        function onFreeSinceChanged(): void {
            if (!input.activeFocus && input.text !== editor.shown(editor.saved))
                input.text = editor.shown(editor.saved);
        }
    }

    Row {
        anchors.verticalCenter: parent.verticalCenter
        spacing: 10

        Rectangle {
            id: box

            width: 132
            height: 28
            radius: 8
            color: Colors.alpha(Colors.fgSurface, 0.06)
            border.width: 1
            border.color: editor.invalid ? Colors.alpha(Colors.error, 0.85)
                                         : input.activeFocus ? Colors.alpha(Colors.primary, 0.5)
                                                             : "transparent"

            Behavior on border.color {
                ColorAnimation { duration: Appearance.fadeDuration }
            }

            TextInput {
                id: input

                anchors {
                    fill: parent
                    leftMargin: 10
                    rightMargin: 10
                }
                verticalAlignment: TextInput.AlignVCenter
                font.family: Config.font
                font.pixelSize: 12
                color: Colors.fgBackground
                selectionColor: Colors.alpha(Colors.primary, 0.35)
                clip: true
                onAccepted: editor.commit()
                onActiveFocusChanged: if (!activeFocus) editor.commit()
                // Beim Weitertippen die rote Markierung wieder wegnehmen
                onTextChanged: editor.invalid = false
                Keys.onEscapePressed: event => {
                    input.text = editor.shown(editor.saved);
                    editor.invalid = false;
                    input.focus = false;
                    event.accepted = true
                }

                Text {
                    anchors.fill: parent
                    visible: input.text === ""
                    text: I18n.tr("TT.MM.JJJJ")
                    color: Colors.alpha(Colors.fgSurfaceVariant, 0.6)
                    font: input.font
                    verticalAlignment: Text.AlignVCenter
                }
            }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: editor.invalid ? I18n.tr("kein gültiges Datum")
                : editor.previewDays >= 0 ? I18n.tr("%1 Tage").arg(editor.previewDays)
                                          : I18n.tr("kein Datum")
            color: editor.invalid ? Colors.error : Colors.fgSurfaceVariant
            font.family: Config.font
            font.pixelSize: 11
        }

        // Zurueck auf das Installationsdatum dieses Geraets
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            visible: editor.saved !== ""
            implicitWidth: autoText.implicitWidth + 22
            implicitHeight: 24
            radius: height / 2
            color: autoHover.hovered ? Colors.alpha(Colors.primary, 0.18)
                                     : Colors.alpha(Colors.fgSurface, 0.06)

            Behavior on color {
                ColorAnimation { duration: 120 }
            }

            Text {
                id: autoText

                anchors.centerIn: parent
                text: I18n.tr("Automatisch")
                color: Colors.fgSurface
                font.family: Config.font
                font.pixelSize: 11
            }

            HoverHandler {
                id: autoHover
            }

            TapHandler {
                onTapped: editor.resetAuto()
            }
        }
    }
}
