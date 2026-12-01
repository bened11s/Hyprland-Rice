import QtQuick

import qs
import qs.modules.services.config
import qs.modules.services.plugins
import qs.modules.widgets

// KDE-Connect-Status im Leisten-Layout. Die Pille zeigt nur den echten
// Zustand des bereits laufenden Dienstes; ein Klick öffnet die Geräteansicht.
Surface {
    id: root

    required property real verticalMargin
    required property real borderWidth
    required property color borderColor
    required property real cardRadius

    // Wie im Notch-Badge: der Plugin-Host kann beim Erzeugen der Leiste noch
    // fehlen, deshalb einmalig nachziehen und danach die Host-Eigenschaften
    // als Bindung nutzen.
    property var host: null
    readonly property var svc: root.host?.instance ?? null
    readonly property bool request: (root.svc?.devices ?? []).some(d => d.pairRequestedByPeer)

    function syncHost(): void {
        root.host = Plugins.host("kdeconnect");
    }

    height: parent.height - verticalMargin
    width: row.implicitWidth + 24

    Component.onCompleted: root.syncHost()

    Timer {
        interval: 1000
        repeat: true
        running: root.host === null
        onTriggered: root.syncHost()
    }

    Row {
        id: row

        anchors.centerIn: parent
        spacing: 6

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.request ? "link" : root.svc?.available === false ? "link_off" : "devices"
            color: root.request || (root.svc?.connectedCount ?? 0) > 0
                   ? Colors.primary : Colors.fgSurfaceVariant
            font.family: "Material Symbols Outlined"
            font.pixelSize: 15

            RotationAnimator on rotation {
                running: root.svc?.actionBusy ?? false
                from: 0
                to: 360
                duration: 1400
                loops: Animation.Infinite
            }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: {
                if (!root.svc)
                    return "KDE Connect";
                if (root.svc.loading)
                    return "Suche …";
                if (!root.svc.available)
                    return "Nicht verbunden";
                if (root.request)
                    return "Kopplungsanfrage";
                const n = root.svc.connectedCount;
                return n === 0 ? "Keine Geräte" : n === 1 ? "1 Gerät" : `${n} Geräte`;
            }
            color: root.svc?.available === false ? Colors.error : Colors.fgBackground
            font.family: Config.font
            font.pixelSize: 11
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }
    }

    HoverHandler { cursorShape: Qt.PointingHandCursor }
    TapHandler {
        onTapped: root.svc?.openPanel()
    }
}
