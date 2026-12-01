import QtQuick

import qs.modules.widgets

// Zwischenablage an das erste verbundene Gerät senden. Ohne Verbindung
// öffnet die Kachel die Geräteansicht, statt ins Leere zu senden.
QuickTile {
    id: tile

    readonly property var svc: tile.plugin?.main ?? null
    readonly property var target: tile.svc?.connectedDevice ?? null

    active: tile.svc?.allowClipboard !== false && tile.target !== null
    icon: "content_copy"
    title: "Zwischenablage"
    subtitle: tile.svc?.allowClipboard === false ? "In Einstellungen aus"
              : tile.target ? tile.target.name : "Kein Gerät"

    onToggled: {
        if (!tile.svc)
            return;
        if (tile.svc.allowClipboard === false) {
            tile.svc.openPanel();
            return;
        }
        if (tile.target)
            tile.svc.sendClipboard(tile.target.id);
        else
            tile.svc.openPanel();
    }
}
