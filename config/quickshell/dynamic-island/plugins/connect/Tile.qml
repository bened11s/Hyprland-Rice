import QtQuick

import qs
import qs.modules.widgets

// Kachel in den Schnelleinstellungen. Tippen oeffnet das Geraetepanel,
// der kleine Netzschalter rechts schaltet HYPR Connect komplett aus.
QuickTile {
    id: tile

    readonly property var svc: tile.plugin?.main ?? null

    active: tile.svc?.active ?? false
    icon: tile.svc?.transferring ? "sync" : (tile.svc?.connectedCount > 0 ? "devices" : "devices_other")
    title: "HYPR Connect"
    subtitle: {
        if (!tile.svc)
            return "";
        if (!tile.svc.active)
            return "Aus";
        if (tile.svc.transferring)
            return `${tile.svc.runningTransfers.length} Transfer`;
        return tile.svc.connectedCount === 1 ? "1 Gerät" : `${tile.svc.connectedCount} Geräte`;
    }

    onToggled: {
        if (tile.svc)
            tile.svc.openPanel();
    }

    Rectangle {
        id: power

        anchors {
            right: parent.right
            verticalCenter: parent.verticalCenter
            rightMargin: 10
        }
        width: 26
        height: 26
        radius: 13
        visible: !tile.compact
        color: powerArea.containsMouse ? tile.controlHover : tile.controlColor

        Behavior on color {
            ColorAnimation { duration: Appearance.fadeDuration }
        }

        Text {
            anchors.centerIn: parent
            text: "power_settings_new"
            color: tile.fg
            font.family: "Material Symbols Outlined"
            font.pixelSize: 16
        }

        MouseArea {
            id: powerArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (tile.svc)
                    tile.svc.toggleMaster();
            }
        }
    }
}
