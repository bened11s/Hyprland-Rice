pragma ComponentBehavior: Bound
import QtQuick

import qs
import qs.modules.services.config
import qs.modules.services.system
import qs.modules.widgets

// System-Pille im Leisten-Layout: CPU und GPU in Prozent, RAM in Gigabyte.
// Die Symbole sind dieselben wie auf der System-Seite der Notch
// (StatsCard.qml), damit man sie ohne Nachdenken zuordnen kann – zusaetzlich
// steht das Kuerzel daneben.
//
// Ein Klick oeffnet die System-Seite; dort stehen Temperaturen, VRAM und
// die restlichen Werte.
Surface {
    id: root

    required property real verticalMargin
    required property real borderWidth
    required property color borderColor
    required property real cardRadius

    signal clicked()

    readonly property real padding: 12

    // 0…1, ohne Division durch Null beim ersten Messwert
    readonly property real cpuRatio: SystemStats.cpuUsage
    readonly property real gpuRatio: SystemStats.hasGpu ? SystemStats.gpuUsage : 0
    // Bytes -> GB (binär, wie überall sonst in der Shell). Als fertiger Text,
    // weil toLocaleString mit Optionen in QML-Bindings nicht überall greift.
    readonly property string ramText: {
        if (!SystemStats.loaded || SystemStats.memTotal <= 0)
            return "–";
        const gb = (SystemStats.memUsed / 1073741824).toFixed(1);
        return (I18n.german ? gb.replace(".", ",") : gb) + " GB";
    }
    readonly property real ramRatio: SystemStats.memTotal > 0
        ? SystemStats.memUsed / SystemStats.memTotal : 0

    function percent(ratio: real): string {
        return SystemStats.loaded ? `${Math.round(ratio * 100)} %` : "–";
    }

    anchors.verticalCenter: parent.verticalCenter
    height: parent.height - verticalMargin
    width: row.implicitWidth + root.padding * 2

    Row {
        id: row

        anchors.centerIn: parent
        spacing: 12

        component Wert: Row {
            id: wert

            required property string icon
            required property string label
            required property string value
            required property real ratio

            spacing: 3

            anchors.verticalCenter: parent.verticalCenter

            Text {
                anchors.verticalCenter: parent.verticalCenter

                text: wert.icon
                color: wert.ratio > 0.85 ? Colors.error : Colors.fgSurfaceVariant
                font.family: "Material Symbols Outlined"
                font.pixelSize: 14
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter

                text: wert.label
                color: Colors.alpha(Colors.fgSurfaceVariant, 0.7)
                font.family: Config.font
                font.pixelSize: 9
                font.weight: Font.DemiBold
                font.letterSpacing: 0.4
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter

                text: wert.value
                color: wert.ratio > 0.85 ? Colors.error : Colors.fgBackground
                font.family: Config.font
                font.pixelSize: 11
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
        }

        // Symbole wie auf der System-Seite: CPU = Platine, GPU = Auslastung
        // (eigenes Symbol gibt es in der Schrift nicht), RAM = Speicherbaustein
        Wert {
            icon: "developer_board"
            label: "CPU"
            value: root.percent(root.cpuRatio)
            ratio: root.cpuRatio
        }

        Wert {
            icon: "monitoring"
            label: "GPU"
            value: SystemStats.hasGpu ? root.percent(root.gpuRatio) : "–"
            ratio: root.gpuRatio
        }

        Wert {
            icon: "memory"
            label: "RAM"
            value: root.ramText
            ratio: root.ramRatio
        }
    }

    HoverHandler {
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        onTapped: root.clicked()
    }
}
