pragma ComponentBehavior: Bound
import QtQuick
import Quickshell

import qs
import qs.modules.services.config
import qs.modules.services.core
import qs.modules.services.network
import qs.modules.settings.account
import qs.modules.settings.connect
import qs.modules.settings.system

// Einstellungsseite Netzwerk (Config.meta editor "network"): WLAN an/aus,
// bestehende Verbindungen samt Adressen, Netze in Reichweite, gespeicherte
// Netze. Darunter folgt der VPN-Abschnitt. Daten: services/network.
Item {
    id: editor

    // Aufgeklappte Zeile (NetworkRow.key, "+" = verstecktes Netz)
    property string open: ""

    readonly property var others: Network.radioOn ? Network.networks.filter(n => !n.active) : []

    function toggle(key: string): void {
        editor.open = editor.open === key ? "" : key;
    }

    implicitHeight: content.implicitHeight
    Component.onCompleted: Network.refresh(true)

    DemandRequest {
        demand: Network.demand
        active: editor.visible
    }

    DemandRequest {
        demand: Network.detailDemand
        active: editor.visible
    }

    // Liste von Zeilen einer Gruppe. Nur Schluessel im Modell: gleiche Netze
    // behalten ihre Zeile, wenn der Scan neue Werte bringt
    component Rows: Column {
        id: rows

        property var keys: []
        // Es folgen noch Zeilen ausserhalb der Liste
        property bool more: false
        property string open: ""
        signal toggled(key: string)

        width: parent?.width ?? 0

        Repeater {
            model: ScriptModel {
                values: rows.keys
            }

            NetworkRow {
                required property string modelData
                required property int index

                width: rows.width
                key: modelData
                first: index === 0
                last: !rows.more && index === rows.keys.length - 1
                expanded: expandable && rows.open === key
                onToggle: rows.toggled(key)
            }
        }
    }

    Column {
        id: content

        width: parent.width
        spacing: 20

        SectionCard {
            width: parent.width

            SwitchLine {
                label: "WLAN"
                subtitle: !Network.radioOn ? I18n.tr("Aus")
                        : Network.activeNetwork ? I18n.tr("Verbunden mit %1").arg(Network.activeNetwork.ssid)
                        : I18n.tr("Nicht verbunden")
                checked: Network.radioOn
                onToggled: Network.setRadio(!Network.radioOn)
            }
        }

        // Was nmcli zuletzt bemaengelt hat
        Text {
            width: parent.width
            leftPadding: 4
            visible: text !== "" && !Network.busy
            text: Network.status
            color: Colors.error
            font.family: Config.font
            font.pixelSize: 12
            wrapMode: Text.Wrap
        }

        SectionCard {
            width: parent.width
            visible: connected.keys.length > 0
            title: I18n.tr("Verbindungen")

            Rows {
                id: connected

                keys: (Network.activeNetwork ? [Network.activeNetwork.ssid] : []).concat(Network.wired.map(d => `dev:${d.device}`))
                open: editor.open
                onToggled: key => editor.toggle(key)
            }
        }

        Item {
            width: parent.width
            height: nearby.height
            visible: Network.radioOn

            SectionCard {
                id: nearby

                width: parent.width
                title: I18n.tr("Verfügbare Netze")

                Rows {
                    id: nearbyRows

                    keys: editor.others.filter(n => n.inRange).map(n => n.ssid)
                    more: true
                    open: editor.open
                    onToggled: key => editor.toggle(key)
                }

                DeviceRow {
                    width: parent.width
                    first: nearbyRows.keys.length === 0
                    last: true
                    icon: "add"
                    title: I18n.tr("Verstecktes Netz")
                    expandable: true
                    expanded: editor.open === "+"
                    onTapped: editor.toggle("+")

                    body: Component {
                        Column {
                            bottomPadding: 10

                            Item {
                                width: parent.width
                                height: 40

                                AccountField {
                                    id: hiddenName

                                    anchors {
                                        left: parent.left
                                        right: parent.right
                                        leftMargin: 14
                                        rightMargin: 14
                                        verticalCenter: parent.verticalCenter
                                    }
                                    placeholder: I18n.tr("Name des Netzes")
                                }
                            }

                            PasswordLine {
                                enabled: hiddenName.text !== ""
                                onSubmitted: password => {
                                    Network.connectHidden(hiddenName.text, password);
                                    editor.open = "";
                                }
                            }
                        }
                    }
                }
            }

            // Neu suchen, rechts neben der Ueberschrift
            Text {
                id: rescan

                anchors {
                    right: parent.right
                    rightMargin: 6
                }
                text: "refresh"
                color: rescanArea.containsMouse ? Colors.fgSurface : Colors.fgSurfaceVariant
                font.family: "Material Symbols Outlined"
                font.pixelSize: 18

                RotationAnimator {
                    target: rescan
                    running: Network.scanning && rescan.visible
                    from: 0
                    to: 360
                    duration: 900
                    loops: Animation.Infinite
                    onRunningChanged: if (!running) rescan.rotation = 0
                }

                MouseArea {
                    id: rescanArea

                    anchors.fill: parent
                    anchors.margins: -6
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Network.refresh(true)
                }
            }
        }

        SectionCard {
            width: parent.width
            visible: savedRows.keys.length > 0
            title: I18n.tr("Gespeicherte Netze")

            Rows {
                id: savedRows

                keys: editor.others.filter(n => !n.inRange).map(n => n.ssid)
                open: editor.open
                onToggled: key => editor.toggle(key)
            }
        }
    }
}
