import QtQuick

import qs
import qs.modules.services.config
import qs.modules.services.plugins

// Status in der eingeklappten Notch (rechts in compactRight). Zeigt nur, wenn
// HYPR Connect an ist und es etwas zu sagen gibt: Gerätezahl, Transfer oder
// Fehler. Ein Klick oeffnet das Geraetepanel.
Item {
    id: badge

    readonly property var svc: Plugins.host("connect")?.main ?? null
    readonly property bool show: badge.svc?.hasBadge ?? false
    readonly property bool running: badge.svc?.transferring ?? false
    readonly property bool failed: (badge.svc?.error ?? "") !== ""

    visible: badge.show
    implicitWidth: badge.show ? badgeRow.implicitWidth + 14 : 0
    implicitHeight: 20

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: badge.failed ? Colors.alpha(Colors.error, 0.2)
                            : Colors.alpha(Colors.primary, 0.16)

        Row {
            id: badgeRow
            anchors.centerIn: parent
            spacing: 4

            Text {
                id: icon

                anchors.verticalCenter: parent.verticalCenter
                text: badge.failed ? "link_off" : badge.running ? "sync" : "devices"
                color: badge.failed ? Colors.error : Colors.primary
                font.family: "Material Symbols Outlined"
                font.pixelSize: 13

                transformOrigin: Item.Center

                RotationAnimator on rotation {
                    running: badge.running
                    from: 0
                    to: 360
                    duration: 1400
                    loops: Animation.Infinite
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: badge.running ? `${badge.svc?.runningTransfers[0]?.done ?? 0} %`
                                    : `${badge.svc?.connectedCount ?? 0}`
                color: badge.failed ? Colors.error : Colors.fgBackground
                font.family: Config.font
                font.pixelSize: 10
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
        }
    }

    HoverHandler { cursorShape: Qt.PointingHandCursor }
    TapHandler {
        onTapped: {
            if (badge.svc)
                badge.svc.openPanel();
        }
    }
}
