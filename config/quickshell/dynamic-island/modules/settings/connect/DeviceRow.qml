pragma ComponentBehavior: Bound
import QtQuick

import qs
import qs.modules.services.config
import qs.modules.settings.system

// Zeile fuer ein Netz oder Geraet: Symbol im Kreis, Name, Status, rechts ein
// Knopf bzw. der Kringel. In den Einstellungen liegt sie in einer SectionCard
// und klappt `body` auf; in den Schnelleinstellungen (`tile`) ist sie selbst
// die Flaeche, wie ein Eintrag der Einstellungs-Leiste.
Item {
    id: row

    property string icon
    property string title
    property string subtitle
    // Verbunden
    property bool active: false
    property bool busy: false
    property bool failed: false
    // Nicht erreichbar, blockiert, ...
    property bool dim: false
    // Beschriftung des Knopfs rechts, leer = keiner
    property string action: ""
    property bool expandable: false
    property bool expanded: false
    property Component body: null
    property bool tile: false
    // Erste/letzte Zeile der Gruppe: aussen rund, darueber keine Linie
    property bool first: false
    property bool last: false

    signal tapped()
    signal actionTapped()

    readonly property real lineHeight: row.tile ? 52 : 60

    implicitHeight: row.lineHeight + (row.expanded ? bodyLoader.implicitHeight : 0)
    clip: true

    Behavior on implicitHeight {
        NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
    }

    transform: Translate { id: shift }

    // Kurzes Kopfschuetteln, wenn das Verbinden gescheitert ist
    onFailedChanged: if (row.failed) shake.restart()

    SequentialAnimation {
        id: shake

        NumberAnimation { target: shift; property: "x"; to: -7; duration: 45 }
        NumberAnimation { target: shift; property: "x"; to: 6; duration: 70 }
        NumberAnimation { target: shift; property: "x"; to: -4; duration: 60 }
        NumberAnimation { target: shift; property: "x"; to: 0; duration: 60 }
    }

    Rectangle {
        readonly property real inner: row.tile ? 6 : 0

        anchors.fill: parent
        topLeftRadius: row.first ? 16 : inner
        topRightRadius: row.first ? 16 : inner
        bottomLeftRadius: row.last ? 16 : inner
        bottomRightRadius: row.last ? 16 : inner
        color: row.tile && row.failed ? Colors.alpha(Colors.error, 0.14)
             : row.tile && row.active ? Colors.alpha(Colors.primary, 0.18)
             : Colors.alpha(Colors.fgSurface, (row.tile ? 0.04 : 0) + (lineArea.containsMouse ? 0.04 : 0))

        Behavior on color {
            ColorAnimation { duration: Appearance.fadeDuration }
        }
    }

    Rectangle {
        visible: !row.tile && !row.first
        x: 16
        width: parent.width - 32
        height: 1
        color: Colors.alpha(Colors.outline, 0.15)
    }

    MouseArea {
        id: lineArea

        width: parent.width
        height: row.lineHeight
        hoverEnabled: true
        cursorShape: row.busy ? Qt.BusyCursor : Qt.PointingHandCursor
        onClicked: row.tapped()
    }

    Rectangle {
        id: circle

        x: row.tile ? 10 : 14
        y: (row.lineHeight - height) / 2
        width: 36
        height: 36
        radius: 18
        opacity: row.dim ? 0.5 : 1
        color: row.active ? Colors.primary : Colors.alpha(Colors.fgSurface, 0.07)

        Text {
            anchors.centerIn: parent
            text: row.icon
            color: row.active ? Colors.fgPrimary : Colors.fgSurface
            font.family: "Material Symbols Outlined"
            font.pixelSize: 19
        }
    }

    Column {
        anchors {
            left: circle.right
            leftMargin: 12
            right: controls.left
            rightMargin: 10
            verticalCenter: circle.verticalCenter
        }
        spacing: 1

        Text {
            width: parent.width
            text: row.title
            color: Colors.fgSurface
            font.family: Config.font
            font.pixelSize: 13
            font.weight: row.active ? Font.DemiBold : Font.Medium
            elide: Text.ElideRight
        }

        Text {
            width: parent.width
            visible: text !== ""
            text: row.subtitle
            color: row.failed ? Colors.error : row.busy ? Colors.primary : Colors.fgSurfaceVariant
            font.family: Config.font
            font.pixelSize: 11
            elide: Text.ElideRight
        }
    }

    Row {
        id: controls

        anchors {
            right: parent.right
            rightMargin: row.tile ? 10 : 14
            verticalCenter: circle.verticalCenter
        }
        spacing: 8

        Text {
            id: spinner

            anchors.verticalCenter: parent.verticalCenter
            visible: row.busy
            text: "progress_activity"
            color: Colors.primary
            font.family: "Material Symbols Outlined"
            font.pixelSize: 18

            RotationAnimator {
                target: spinner
                running: spinner.visible
                from: 0
                to: 360
                duration: 900
                loops: Animation.Infinite
            }
        }

        TextButton {
            anchors.verticalCenter: parent.verticalCenter
            visible: !row.busy && row.action !== ""
            label: row.action
            onClicked: row.actionTapped()

            // Faengt den Klick ab, der sonst auch die Zeile darunter traefe
            MouseArea {
                anchors.fill: parent
                z: -1
                cursorShape: Qt.PointingHandCursor
            }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: row.expandable
            text: "expand_more"
            color: Colors.fgSurfaceVariant
            font.family: "Material Symbols Outlined"
            font.pixelSize: 20
            rotation: row.expanded ? 180 : 0

            Behavior on rotation {
                NumberAnimation { duration: 140 }
            }
        }
    }

    Loader {
        id: bodyLoader

        // Unter dem Namen eingerueckt; in der schmalen Karte ueber die Breite
        x: row.tile ? 0 : 46
        y: row.lineHeight
        width: parent.width - x
        active: row.expanded
        sourceComponent: row.body
    }
}
