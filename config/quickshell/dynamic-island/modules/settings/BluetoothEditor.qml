pragma ComponentBehavior: Bound
import QtQuick
import Quickshell

import qs
import qs.modules.services.bluetooth
import qs.modules.services.config
import qs.modules.services.core
import qs.modules.settings.connect
import qs.modules.settings.system

// Einstellungsseite Bluetooth (Config.meta editor "bluetooth"): an/aus,
// Sichtbarkeit und Adapter, gekoppelte Geraete mit ihren Optionen, Suche nach
// neuen. Darunter folgen die Zeilen aus Config.meta (Meldungen, Suchdauer).
Item {
    id: editor

    // Aufgeklapptes Geraet (Adresse)
    property string open: ""
    // Funde ohne Namen mitzeigen – davon gibt es schnell Dutzende
    property bool showUnnamed: false

    readonly property var paired: BluetoothService.enabled ? BluetoothService.devices.filter(d => d.paired) : []
    readonly property var found: BluetoothService.enabled ? BluetoothService.devices.filter(d => !d.paired) : []
    readonly property var named: editor.found.filter(d => !BluetoothService.isRareDevice(d))
    readonly property int unnamed: editor.found.length - editor.named.length
    readonly property var fresh: editor.showUnnamed ? editor.found : editor.named

    implicitHeight: content.implicitHeight

    DemandRequest {
        demand: BluetoothService.demand
        active: editor.visible
    }

    DemandRequest {
        demand: BluetoothService.pageDemand
        active: editor.visible
    }

    Column {
        id: content

        width: parent.width
        spacing: 20

        PairingCard {
            width: parent.width
            visible: BluetoothService.pairingActive
        }

        SectionCard {
            width: parent.width

            SwitchLine {
                label: "Bluetooth"
                subtitle: !BluetoothService.adapter ? I18n.tr("Kein Bluetooth-Adapter gefunden")
                        : !BluetoothService.enabled ? I18n.tr("Aus")
                        : BluetoothService.summary || I18n.tr("Nicht verbunden")
                checked: BluetoothService.enabled
                enabled: BluetoothService.adapter !== null
                onToggled: BluetoothService.setEnabled(!checked)

                Divider {
                    visible: BluetoothService.enabled
                }
            }

            SwitchLine {
                visible: BluetoothService.enabled
                label: I18n.tr("Sichtbar")
                subtitle: I18n.tr("Andere Geräte finden diesen Rechner drei Minuten lang")
                checked: BluetoothService.discoverable
                onToggled: BluetoothService.setDiscoverable(!checked)

                Divider {
                    visible: adapterLine.visible
                }
            }

            // Nur mit mehreren Adaptern (Onboard + USB-Stick)
            Item {
                id: adapterLine

                width: parent.width
                height: 50
                visible: BluetoothService.adapters.length > 1

                Text {
                    anchors {
                        left: parent.left
                        leftMargin: 16
                        verticalCenter: parent.verticalCenter
                    }
                    text: I18n.tr("Adapter")
                    color: Colors.fgSurface
                    font.family: Config.font
                    font.pixelSize: 13
                }

                SettingsDropdown {
                    anchors {
                        right: parent.right
                        rightMargin: 14
                        verticalCenter: parent.verticalCenter
                    }
                    maxWidth: 320
                    options: [""].concat(BluetoothService.adapters.map(a => a.adapterId))
                    current: Config.bluetooth.adapter
                    labelOf: id => id === "" ? I18n.tr("Automatisch")
                        : BluetoothService.adapterLabel(BluetoothService.adapters.find(a => a.adapterId === id)) || id
                    onPicked: id => BluetoothService.selectAdapter(id)
                }
            }
        }

        SectionCard {
            width: parent.width
            visible: editor.paired.length > 0
            title: I18n.tr("Meine Geräte")

            Repeater {
                model: ScriptModel {
                    values: editor.paired
                }

                BluetoothRow {
                    id: pairedRow

                    required property var modelData
                    required property int index

                    width: parent?.width ?? 0
                    device: modelData
                    first: index === 0
                    last: index === editor.paired.length - 1
                    expanded: editor.open === pairedRow.device?.address
                    onToggle: editor.open = pairedRow.expanded ? "" : pairedRow.device.address
                }
            }
        }

        SectionCard {
            width: parent.width
            visible: BluetoothService.enabled
            title: I18n.tr("Neue Geräte")

            DeviceRow {
                width: parent.width
                first: true
                last: editor.found.length === 0
                icon: "bluetooth_searching"
                title: BluetoothService.discovering ? I18n.tr("Suche nach Geräten…") : I18n.tr("Gerät hinzufügen")
                busy: BluetoothService.discovering
                action: I18n.tr("Suchen")
                onTapped: BluetoothService.setDiscovering(!BluetoothService.discovering)
                onActionTapped: BluetoothService.setDiscovering(true)
            }

            Repeater {
                model: ScriptModel {
                    values: editor.fresh
                }

                BluetoothRow {
                    required property var modelData
                    required property int index

                    width: parent?.width ?? 0
                    device: modelData
                    last: editor.unnamed === 0 && index === editor.fresh.length - 1
                }
            }

            DeviceRow {
                width: parent.width
                visible: editor.unnamed > 0
                last: true
                icon: "help"
                dim: true
                title: editor.showUnnamed ? I18n.tr("Geräte ohne Namen ausblenden") : I18n.tr("Geräte ohne Namen anzeigen")
                onTapped: editor.showUnnamed = !editor.showUnnamed
            }
        }
    }
}
