import QtQuick

import qs.modules.widgets

// Ein-Klick-Schalter fuer die Zwischenablage-Synchronisierung.
QuickTile {
    id: tile

    readonly property var svc: tile.plugin?.main ?? null

    active: (tile.svc?.active ?? false) && (tile.svc?.clipboardOn ?? false)
    icon: "content_copy"

    onToggled: {
        if (!tile.svc)
            return;
        if (!tile.svc.active) {
            tile.svc.toggleMaster();
            tile.svc.setSetting("clipboard", true);
        } else {
            tile.svc.setSetting("clipboard", !tile.svc.clipboardOn);
        }
    }
}
