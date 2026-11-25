pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

import qs

// Ein Icon-Knopf der Medien-Pille. Trefferflaeche und Glyph sind entkoppelt:
// das Item ist groesser als das Zeichen, damit man nicht zielen muss (dasselbe
// Muster wie bei den Workspace-Punkten).
Item {
    id: button

    required property string icon
    required property real size
    // false = Player kann das gerade nicht -> ausgegraut und nicht klickbar
    property bool active: true
    // true = runder Rahmen um das Icon (im ausgeklappten Menue), false = nackt
    // in der Leiste, wo dafuer kein Platz ist
    property bool outlined: false
    // true = gefuellter Kreis (Play im ausgeklappten Menue)
    property bool filled: false
    // Luft zwischen Glyph und Rahmen
    property real outlinePadding: 9
    // Trefferflaeche bei nackten Knoepfen
    property real padding: 2
    // Rand des gefuellten Kreises um das Glyph
    property real fillPadding: 12

    property color fillColor: Colors.fgBackground
    property color fillIcon: Colors.background
    property color iconColor: Colors.fgSurfaceVariant

    // Damit die Pille weiss, ob der Zeiger genau hier steht
    readonly property alias hovered: hover.hovered

    signal triggered

    readonly property real boxSize: button.outlined
        ? button.size + button.outlinePadding * 2
        : button.filled
            ? button.size + button.fillPadding * 2
            : button.size + button.padding * 2

    Layout.preferredWidth: button.boxSize
    Layout.preferredHeight: button.boxSize
    Layout.alignment: Qt.AlignVCenter

    opacity: button.active ? 1 : 0.35

    Behavior on opacity {
        NumberAnimation { duration: 140 }
    }

    Rectangle {
        anchors.fill: parent
        visible: button.outlined || button.filled

        radius: height / 2
        color: button.filled
            ? (hover.hovered && button.active ? Colors.mix(button.fillColor, Colors.primary, 0.14) : button.fillColor)
            : (hover.hovered && button.active ? Colors.surfaceContainer : "transparent")
        border.width: button.outlined ? 1 : 0
        border.color: hover.hovered && button.active ? Colors.primary : Colors.alpha(Colors.outline, 0.5)

        Behavior on color {
            ColorAnimation { duration: 140 }
        }
        Behavior on border.color {
            ColorAnimation { duration: 140 }
        }
    }

    Text {
        anchors.centerIn: parent

        text: button.icon
        color: button.filled
            ? button.fillIcon
            : (hover.hovered && button.active ? Colors.primary : button.iconColor)
        font.family: "Material Symbols Outlined"
        font.pixelSize: button.size

        Behavior on color {
            ColorAnimation { duration: 140 }
        }
    }

    HoverHandler {
        id: hover

        enabled: button.active
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        enabled: button.active
        onTapped: button.triggered()
    }
}
