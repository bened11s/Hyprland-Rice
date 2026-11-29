pragma ComponentBehavior: Bound
import QtQuick
import Quickshell

import qs
import qs.modules.services.config
import qs.modules.widgets

// Mittlere Pille im Leisten-Layout (appearance.layout "leiste"): Uhr und
// Datum in einer Zeile, wie der Kopf eines klassischen Panels.
//
// Die Notch ist dort ausgeblendet – diese Pille übernimmt ihre Rolle als
// Blickfang in der Mitte. Ein Klick holt die Datums-Karte der Notch zurück
// (Bar.qml haengt `clicked` an notch.expanded), damit Kalender und
// Wetter-Hinweise weiter erreichbar sind.
Surface {
    id: root

    required property real verticalMargin
    required property real borderWidth
    required property color borderColor
    required property real cardRadius

    signal clicked()

    readonly property real padding: 12

    anchors.verticalCenter: parent.verticalCenter
    height: parent.height - verticalMargin
    width: row.implicitWidth + root.padding * 2

    // Eingebaute Uhr statt `date`-Prozess pro Minute
    SystemClock {
        id: now

        precision: SystemClock.Minutes
    }

    readonly property string timeText: Config.appearance.clock === "12h"
        ? now.date.toLocaleTimeString(I18n.locale, "h:mm AP")
        : now.date.toLocaleTimeString(I18n.locale, "HH:mm")
    readonly property string dateText: I18n.date(now.date, "ddd d. MMM", "ddd MMM d")

    Row {
        id: row

        anchors.centerIn: parent
        spacing: 7

        Text {
            anchors.verticalCenter: parent.verticalCenter

            text: "calendar_month"
            color: Colors.primary
            font.family: "Material Symbols Outlined"
            font.pixelSize: 15
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter

            text: root.timeText
            color: Colors.fgBackground
            font.family: Config.font
            font.pixelSize: 12
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter

            width: 3
            height: 3
            radius: 1.5
            color: Colors.alpha(Colors.fgSurfaceVariant, 0.6)
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter

            text: root.dateText
            color: Colors.fgSurfaceVariant
            font.family: Config.font
            font.pixelSize: 11
            font.weight: Font.Medium
        }
    }

    HoverHandler {
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        onTapped: root.clicked()
    }
}
