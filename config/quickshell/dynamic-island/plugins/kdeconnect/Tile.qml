import QtQuick

import qs
import qs.modules.services.config
import qs.modules.services.plugins
import qs.modules.widgets

// Statuskachel: öffnet die Geräteansicht in der Notch. Der kleine Knopf
// rechts schaltet das Plugin selbst aus (die Geräte bleiben in KDE Connect
// gekoppelt, nur die Shell-Anbindung pausiert).
QuickTile {
    id: tile

    readonly property var svc: tile.plugin?.main ?? null
    readonly property bool connected: (tile.svc?.connectedCount ?? 0) > 0

    active: tile.connected
    icon: tile.svc?.actionBusy ? "sync" : tile.connected ? "devices" : "link_off"
    title: "KDE Connect"
    subtitle: {
        if (!tile.svc)
            return "Wird geladen …";
        if (tile.svc.loading)
            return "Suche …";
        if (!tile.svc.available)
            return "Dienst nicht erreichbar";
        const n = tile.svc.connectedCount;
        if (n === 0)
            return tile.svc.pairedCount > 0 ? "Keine Verbindung" : "Nicht gekoppelt";
        return n === 1 ? "1 Gerät verbunden" : `${n} Geräte verbunden`;
    }

    onToggled: tile.svc?.openPanel()

    Rectangle {
        visible: !tile.compact
        width: 26
        height: 26
        radius: 13
        anchors {
            right: parent.right
            rightMargin: 10
            verticalCenter: parent.verticalCenter
        }
        color: powerArea.containsMouse ? tile.controlHover : tile.controlColor

        Text {
            anchors.centerIn: parent
            text: "power_settings_new"
            color: tile.fg
            font.family: "Material Symbols Outlined"
            font.pixelSize: 15
        }

        MouseArea {
            id: powerArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: Plugins.setEnabled(tile.plugin.id, false)
        }
    }
}
