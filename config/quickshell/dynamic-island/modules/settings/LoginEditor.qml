pragma ComponentBehavior: Bound
import QtQuick

import qs
import qs.modules.services.config
import qs.modules.services.system

// Eigene Login-Screens (Config.meta editor "login"): installierte Ordner,
// Hinzufuegen und Vorschau des gewaehlten Stils.
Column {
    id: editor

    spacing: 4
    bottomPadding: 12

    Repeater {
        model: LoginScreen.custom

        Item {
            id: entry

            required property string modelData

            width: parent?.width ?? 0
            height: 36

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: entry.modelData
                color: Colors.fgSurface
                font.family: Config.font
                font.pixelSize: 13
            }

            TextButton {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                label: I18n.tr("Entfernen")
                onClicked: LoginScreen.remove(entry.modelData)
            }
        }
    }

    Row {
        spacing: 8

        TextButton {
            label: I18n.tr("Ordner hinzufügen")
            onClicked: LoginScreen.install()
        }

        TextButton {
            label: I18n.tr("Vorschau")
            onClicked: LoginScreen.preview()
        }
    }

    Text {
        visible: text !== ""
        width: parent.width
        topPadding: 4
        text: LoginScreen.error
        color: Colors.error
        font.family: Config.font
        font.pixelSize: 11
        wrapMode: Text.Wrap
    }

    component TextButton: Rectangle {
        id: button

        property string label: ""
        signal clicked

        width: caption.implicitWidth + 28
        height: 30
        radius: 8
        color: Colors.alpha(Colors.fgSurface, hover.hovered ? 0.12 : 0.08)

        Text {
            id: caption

            anchors.centerIn: parent
            text: button.label
            color: Colors.fgSurface
            font.family: Config.font
            font.pixelSize: 12
        }

        HoverHandler {
            id: hover
            cursorShape: Qt.PointingHandCursor
        }

        TapHandler {
            onTapped: button.clicked()
        }
    }
}
