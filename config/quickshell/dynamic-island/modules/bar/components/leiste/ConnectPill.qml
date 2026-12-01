import QtQuick

import qs
import qs.modules.services.config
import qs.modules.services.plugins
import qs.modules.widgets

// HYPR-Connect-Status im Leisten-Layout: Gerätezahl, laufender Transfer oder
// Fehler. Klick oeffnet dasselbe Panel wie die Kachel in den
// Schnelleinstellungen.
Surface {
    id: root

    required property real verticalMargin
    required property real borderWidth
    required property color borderColor
    required property real cardRadius

    readonly property var svc: Plugins.host("connect")?.main ?? null
    readonly property bool running: root.svc?.transferring ?? false
    readonly property bool failed: (root.svc?.error ?? "") !== ""

    height: parent.height - verticalMargin
    width: row.implicitWidth + 24

    Row {
        id: row

        anchors.centerIn: parent
        spacing: 6

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.failed ? "link_off" : root.running ? "sync" : "devices"
            color: root.failed ? Colors.error
                 : root.svc?.active ? Colors.primary : Colors.fgSurfaceVariant
            font.family: "Material Symbols Outlined"
            font.pixelSize: 15

            RotationAnimator on rotation {
                running: root.running
                from: 0
                to: 360
                duration: 1400
                loops: Animation.Infinite
            }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: {
                if (!root.svc || !root.svc.active)
                    return "Aus";
                if (root.failed)
                    return "Fehler";
                if (root.running)
                    return `${root.svc.runningTransfers[0]?.done ?? 0} %`;
                const n = root.svc.connectedCount;
                return n === 1 ? "1 Gerät" : `${n} Geräte`;
            }
            color: root.failed ? Colors.error : Colors.fgBackground
            font.family: Config.font
            font.pixelSize: 11
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }
    }

    HoverHandler { cursorShape: Qt.PointingHandCursor }
    TapHandler {
        onTapped: {
            if (root.svc)
                root.svc.openPanel();
        }
    }
}
