import QtQuick

import qs.modules.widgets

// Koppeln: startet das Pairing und oeffnet das Geraetepanel mit QR-Code.
QuickTile {
    id: tile

    readonly property var svc: tile.plugin?.main ?? null

    active: tile.svc?.pairing !== null && tile.svc?.pairing !== undefined
    icon: "qr_code_2"

    onToggled: {
        if (!tile.svc)
            return;
        if (!tile.svc.active)
            tile.svc.toggleMaster();
        if (!tile.svc.active)
            return;
        if (tile.svc.pairing) {
            tile.svc.cancelPairing();
            return;
        }
        tile.svc.startPairing();
        tile.svc.openPanel();
    }
}
