pragma ComponentBehavior: Bound
import QtQuick
import Quickshell

import qs
import qs.modules.services.config
import qs.modules.services.core
import qs.modules.services.network
import qs.modules.settings.connect

// WLAN-Auswahl der Settings-Karte: ein Klick verbindet, unbekannte Netze
// fragen nach dem Passwort. Alles Seltenere (Passwort aendern, vergessen,
// Adressen, ...) steht auf der Seite Netzwerk im Einstellungsfenster.
Item {
    id: panel

    property bool active: false
    signal closed()

    // Netz mit offenem Passwortfeld (SSID oder "")
    property string passwordSsid: ""

    // Feste Hoehe statt "so hoch wie der Inhalt": waehrend des ersten Scans
    // ist die Liste leer, die Karte waere winzig – und wer die Maus dorthin
    // bewegt, wo die Liste gleich auftaucht, waere schon draussen und haette
    // sie wieder zugeklappt.
    // Sechs Zeilen (6 × 50 + 5 × 4 Abstand) – so passen alle Netze eines
    // normalen Scans ohne Scrollen. Mehr geht per Mausrad.
    readonly property real listHeight: 320

    implicitHeight: header.height + 6 + (statusText.visible ? statusText.height + 6 : 0) + panel.listHeight

    // Netzliste regelmaessig neu lesen, solange das Panel offen ist
    DemandRequest {
        demand: Network.demand
        active: panel.active
    }

    // In der Pille entsteht die Seite erst beim Oeffnen, also bereits aktiv –
    // dann gibt es kein Wechsel-Signal, die Startarbeit wird nachgeholt
    Component.onCompleted: if (panel.active) Qt.callLater(panel.activeChanged)

    onActiveChanged: {
        panel.passwordSsid = "";
        list.contentY = 0;   // oben anfangen – das verbundene Netz steht vorn
        if (active)
            Network.refresh(true);
    }

    PanelHeader {
        id: header

        width: parent.width
        title: "WLAN"
        page: "network"
        checked: Network.radioOn
        searching: Network.scanning
        onBack: panel.closed()
        onSearch: Network.refresh(true)
        onToggled: Network.setRadio(!Network.radioOn)
    }

    // Was nmcli zuletzt bemaengelt hat – den Fortschritt zeigt die Zeile selbst
    Text {
        id: statusText

        anchors {
            top: header.bottom
            left: parent.left
            leftMargin: 4
            right: parent.right
        }
        visible: text !== "" && !Network.busy
        text: Network.status
        color: Colors.error
        font.family: Config.font
        font.pixelSize: 11
        elide: Text.ElideRight
    }

    DeviceList {
        id: list

        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        height: panel.listHeight
        model: ScriptModel {
            values: Network.wired.filter(d => d.available).map(d => `dev:${d.device}`)
                .concat(Network.radioOn ? Network.networks.filter(n => n.inRange).map(n => n.ssid) : [])
        }

        delegate: NetworkRow {
            id: row

            required property string modelData
            required property int index

            width: list.width
            tile: true
            key: modelData
            first: index === 0
            last: index === list.count - 1
            expanded: panel.passwordSsid === row.key
            onToggle: panel.passwordSsid = row.expanded ? "" : row.key
            // Das Passwortfeld der untersten Zeile nicht abgeschnitten lassen
            onImplicitHeightChanged: if (row.expanded) list.positionViewAtIndex(row.index, ListView.Contain)
        }

        Text {
            anchors.centerIn: parent
            visible: list.count === 0
            text: !Network.radioOn ? I18n.tr("WLAN ist aus") : Network.loaded ? I18n.tr("Keine Netze gefunden") : I18n.tr("Suche…")
            color: Colors.fgSurfaceVariant
            font.family: Config.font
            font.pixelSize: 12
        }
    }
}
