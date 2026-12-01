import QtQuick

import qs
import qs.modules.services.config
import qs.modules.services.plugins

// KDE-Connect-Hinweis in der eingeklappten Notch: erscheint nur, wenn es
// etwas zu sagen gibt (verbundenes Gerät oder offene Kopplungsanfrage).
// Klick öffnet dieselbe Ansicht wie die Kachel in den Schnelleinstellungen.
Item {
    id: badge

    // Der Plugin-Host ist beim Start der Leiste noch nicht zwingend geladen.
    // Deshalb den Dienst kurz nachziehen, bis Plugins.host() ihn liefert;
    // danach aktualisiert sich `svc` über die Eigenschaften des Hosts.
    property var host: null
    readonly property var svc: badge.host?.instance ?? null
    readonly property bool request: (badge.svc?.devices ?? []).some(d => d.pairRequestedByPeer)
    readonly property bool connected: (badge.svc?.connectedCount ?? 0) > 0
    readonly property bool show: (badge.svc?.showBadge ?? true) && (badge.request || badge.connected)

    function syncHost(): void {
        badge.host = Plugins.host("kdeconnect");
    }

    visible: badge.show
    implicitWidth: badge.show ? badgeRow.implicitWidth + 14 : 0
    implicitHeight: 20

    Component.onCompleted: badge.syncHost()

    Timer {
        interval: 1000
        repeat: true
        running: badge.host === null
        onTriggered: badge.syncHost()
    }

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: badge.request ? Colors.alpha(Colors.primary, 0.24)
                             : Colors.alpha(Colors.primary, 0.16)

        Row {
            id: badgeRow
            anchors.centerIn: parent
            spacing: 4

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: badge.request ? "link" : "devices"
                color: Colors.primary
                font.family: "Material Symbols Outlined"
                font.pixelSize: 13

                transformOrigin: Item.Center

                RotationAnimator on rotation {
                    running: badge.svc?.actionBusy ?? false
                    from: 0
                    to: 360
                    duration: 1400
                    loops: Animation.Infinite
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: badge.request ? "!" : `${badge.svc?.connectedCount ?? 0}`
                color: Colors.fgBackground
                font.family: Config.font
                font.pixelSize: 10
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
        }
    }

    HoverHandler { cursorShape: Qt.PointingHandCursor }
    TapHandler {
        onTapped: badge.svc?.openPanel()
    }
}
