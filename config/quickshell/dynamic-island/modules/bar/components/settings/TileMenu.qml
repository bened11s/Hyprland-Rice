pragma ComponentBehavior: Bound
import QtQuick

import qs
import qs.modules.services.config

// Aufklappliste einer Kachel (VPN-Anbieter, No-Sleep-Dauer, Energieprofil,
// Aufnahme). Optik wie SettingsMenu, aber ein gewoehnliches Item: das Menue
// haengt aus der Karte heraus, und Bar.qml nimmt es in die Eingabe-Maske –
// ein Controls-Popup bekaeme dort keine Klicks.
//
// entries: [{ text, icon?, current?, action }] bzw. { separator: true }
Rectangle {
    id: menu

    property var entries: []
    readonly property alias hovered: menuHover.hovered
    // Tastatur: markierter Eintrag (Index in `entries`) und ob die Markierung
    // per Pfeiltaste kam. Maus-Hover zeigt weiterhin seine eigene Flaeche.
    property int current: 0
    property bool keyboardMode: false
    // Nach jeder Wahl – die Kachel klappt das Menue dann zu
    signal picked()

    function selectable(): var {
        const out = [];
        for (let i = 0; i < menu.entries.length; i++) {
            if (menu.entries[i].separator !== true)
                out.push(i);
        }
        return out;
    }

    function resetSelection(): void {
        const idx = menu.selectable();
        const marked = menu.entries.findIndex(e => e.current === true);
        menu.current = idx.includes(marked) ? marked : (idx.length > 0 ? idx[0] : -1);
        menu.keyboardMode = false;
    }

    function move(dir: int): void {
        const idx = menu.selectable();
        if (idx.length === 0)
            return;
        let pos = idx.indexOf(menu.current);
        if (pos < 0)
            pos = dir > 0 ? -1 : 0;
        pos = (pos + dir + idx.length) % idx.length;
        menu.current = idx[pos];
        menu.keyboardMode = true;
    }

    function activate(): void {
        const entry = menu.entries[menu.current];
        if (!entry || entry.separator === true)
            return;
        const action = entry.action;
        menu.picked();
        if (action)
            Qt.callLater(action);
    }

    onVisibleChanged: if (visible)
        menu.resetSelection()

    width: 190
    height: column.implicitHeight + 10
    z: 200
    radius: 12
    color: Colors.shade(Colors.background, 0.08)
    border.width: 1
    border.color: Colors.outlineVariant

    // Eigene Trefferflaeche, damit Klicks nicht zu den Kacheln darunter fallen
    MouseArea {
        anchors.fill: parent
    }

    HoverHandler {
        id: menuHover
    }

    Column {
        id: column

        x: 5
        y: 5
        width: parent.width - 10

        Repeater {
            model: menu.entries

            Item {
                id: entry

                required property var modelData
                required property int index
                readonly property bool separator: entry.modelData.separator === true
                readonly property bool current: entry.modelData.current === true
                readonly property bool marked: menu.keyboardMode && menu.current === entry.index

                width: column.width
                height: entry.separator ? 9 : 32

                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width - 12
                    height: 1
                    visible: entry.separator
                    color: Colors.alpha(Colors.outline, 0.3)
                }

                Rectangle {
                    anchors.fill: parent
                    visible: !entry.separator
                    radius: 8
                    color: entryHover.hovered || entry.marked
                           ? Colors.alpha(Colors.fgSurface, entry.marked ? 0.14 : 0.08)
                           : "transparent"
                }

                Text {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !entry.separator
                    text: entry.current ? "check" : (entry.modelData.icon ?? "")
                    color: entry.current ? Colors.primary : Colors.fgSurfaceVariant
                    font.family: "Material Symbols Outlined"
                    font.pixelSize: 16
                }

                Text {
                    anchors {
                        left: parent.left
                        leftMargin: 40
                        right: parent.right
                        rightMargin: 12
                        verticalCenter: parent.verticalCenter
                    }
                    visible: !entry.separator
                    text: entry.modelData.text ?? ""
                    color: entry.current ? Colors.primary : Colors.fgBackground
                    font.family: Config.font
                    font.pixelSize: 12
                    font.weight: entry.current ? Font.DemiBold : Font.Normal
                    elide: Text.ElideRight
                }

                HoverHandler {
                    id: entryHover

                    enabled: !entry.separator
                }

                // MouseArea statt TapHandler: nimmt den Druck exklusiv, ein
                // TapHandler hier wurde von Handlern darunter abgebrochen
                MouseArea {
                    anchors.fill: parent
                    enabled: !entry.separator
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        // Erst zuklappen, dann handeln: die Aktion aendert meist
                        // `entries`, und der Repeater baut diesen Eintrag neu
                        const action = entry.modelData.action;
                        menu.picked();
                        if (action)
                            Qt.callLater(action);
                    }
                }
            }
        }
    }
}
