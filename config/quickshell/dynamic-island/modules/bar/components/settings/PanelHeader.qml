pragma ComponentBehavior: Bound
import QtQuick

import qs
import qs.modules.services.config
import qs.modules.settings

// Kopf der WLAN- und Bluetooth-Auswahl: zurueck, Titel, neu suchen, zur Seite
// im Einstellungsfenster, an/aus
Item {
    id: header

    required property string title
    required property bool checked
    // Suche laeuft: das Symbol dreht sich
    property bool searching: false
    // Seite im Einstellungsfenster
    required property string page

    signal back()
    signal search()
    signal toggled()

    implicitHeight: 36

    component IconButton: Rectangle {
        id: button

        property string icon
        property bool spinning: false
        property real size: 18
        signal clicked()

        width: 30
        height: 30
        radius: 15
        opacity: button.enabled ? 1 : 0.4
        color: area.containsMouse ? Colors.alpha(Colors.fgSurface, 0.1) : "transparent"

        Text {
            id: glyph

            anchors.centerIn: parent
            text: button.icon
            color: Colors.fgSurfaceVariant
            font.family: "Material Symbols Outlined"
            font.pixelSize: button.size

            RotationAnimator {
                target: glyph
                running: button.spinning && glyph.visible
                from: 0
                to: 360
                duration: 900
                loops: Animation.Infinite
                onRunningChanged: if (!running) glyph.rotation = 0
            }
        }

        MouseArea {
            id: area

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: button.clicked()
        }
    }

    IconButton {
        id: backButton

        anchors.verticalCenter: parent.verticalCenter
        icon: "chevron_left"
        size: 20
        onClicked: header.back()
    }

    Text {
        anchors {
            left: backButton.right
            leftMargin: 6
            verticalCenter: parent.verticalCenter
        }
        text: header.title
        color: Colors.fgBackground
        font.family: Config.font
        font.pixelSize: 14
        font.weight: Font.DemiBold
    }

    Row {
        anchors {
            right: toggle.left
            rightMargin: 10
            verticalCenter: parent.verticalCenter
        }
        spacing: 4

        IconButton {
            icon: "refresh"
            enabled: header.checked
            spinning: header.searching
            onClicked: header.search()
        }

        IconButton {
            icon: "settings"
            onClicked: SettingsState.openPage(header.page, {})
        }
    }

    SettingsSwitch {
        id: toggle

        anchors {
            right: parent.right
            verticalCenter: parent.verticalCenter
        }
        checked: header.checked
        onToggled: header.toggled()
    }
}
