pragma ComponentBehavior: Bound
import QtQuick

import qs
import qs.modules.services.config
import qs.modules.settings

// Zeile mit Schalter (Netzwerk- und Bluetooth-Seite), mit Untertitel hoeher
Item {
    id: line

    required property string label
    property string subtitle: ""
    property bool checked: false
    signal toggled()

    width: parent?.width ?? 200
    height: line.subtitle !== "" ? 60 : 46

    Column {
        anchors {
            left: parent.left
            leftMargin: 16
            right: toggle.left
            rightMargin: 12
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
            text: line.subtitle
            color: Colors.fgSurfaceVariant
            font.family: Config.font
            font.pixelSize: 11
            elide: Text.ElideRight
        }
    }

    SettingsSwitch {
        id: toggle

        anchors {
            right: parent.right
            rightMargin: 14
            verticalCenter: parent.verticalCenter
        }
        checked: line.checked
        onToggled: line.toggled()
    }
}
