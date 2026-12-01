import QtQuick

import qs
import qs.modules.widgets

// Koppeln: öffnet die Geräteansicht mit „Geräte suchen“ und den
// Kopplungsanfragen. Eine eingehende Anfrage färbt die Kachel.
QuickTile {
    id: tile

    readonly property var svc: tile.plugin?.main ?? null
    readonly property bool request: (tile.svc?.devices ?? []).some(d => d.pairRequestedByPeer)

    active: tile.request
    icon: tile.request ? "link" : "add_link"
    title: "Koppeln"
    subtitle: tile.request ? "Anfrage offen" : "Gerät hinzufügen"

    onToggled: {
        if (!tile.svc)
            return;
        if (!tile.svc.available)
            tile.svc.refresh();
        else
            tile.svc.discover();
        tile.svc.openPanel();
    }
}
