pragma ComponentBehavior: Bound
import QtQuick

import qs
import qs.modules.services.config
import qs.modules.settings.system

// Zeile in einer SectionCard: Titel, Untertitel und rechts das Bedienelement
// (Inhalt der Zeile); unter jeder Zeile ausser der letzten eine feine Linie.
Item {
    id: line

    required property string label
    property string desc: ""
    property color descColor: Colors.fgSurfaceVariant
    property bool last: false
    default property alias control: slot.data

    width: parent?.width ?? 200
    height: line.desc !== "" ? 60 : 50

    Column {
        anchors {
            left: parent.left
            leftMargin: 16
            right: slot.left
            rightMargin: 16
            verticalCenter: parent.verticalCenter
        }
        spacing: 2

        Text {
            width: parent.width
            text: line.label
            color: Colors.fgSurface
            font.family: Config.font
            font.pixelSize: 13
            elide: Text.ElideRight
        }

        Text {
            width: parent.width
            visible: text !== ""
            text: line.desc
            color: line.descColor
            font.family: Config.font
            font.pixelSize: 11
            elide: Text.ElideRight
        }
    }

    Row {
        id: slot

        anchors {
            right: parent.right
            rightMargin: 14
            verticalCenter: parent.verticalCenter
        }
        spacing: 8
    }

    Divider {
        visible: !line.last
    }
}
