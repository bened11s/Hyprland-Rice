pragma ComponentBehavior: Bound
import QtQuick

import qs
import qs.modules.services.bluetooth
import qs.modules.services.config
import qs.modules.settings
import qs.modules.settings.account
import qs.modules.settings.system

// Ein Bluetooth-Geraet. In den Schnelleinstellungen (`tile`) verbindet bzw.
// koppelt ein Klick, in den Einstellungen klappt er die Optionen auf.
DeviceRow {
    id: row

    required property var device
    signal toggle()

    readonly property bool paired: row.device?.paired ?? false
    readonly property bool blocked: row.device?.blocked ?? false
    readonly property var audio: row.active ? BluetoothService.audioInfo(row.device) : null

    function connectNow(): void {
        if (row.busy || row.blocked || row.active)
            return;
        if (row.paired)
            BluetoothService.connectDevice(row.device);
        else
            BluetoothService.beginPairing(row.device);
    }

    icon: BluetoothService.deviceIcon(row.device)
    title: BluetoothService.deviceName(row.device)
    subtitle: BluetoothService.statusText(row.device)
    active: row.device?.connected ?? false
    busy: BluetoothService.busy(row.device) !== "" || (row.device?.pairing ?? false)
    failed: BluetoothService.errorFor(row.device) !== ""
    dim: row.blocked
    action: row.active ? I18n.tr("Trennen")
          : row.tile || row.blocked ? ""
          : row.paired ? I18n.tr("Verbinden") : I18n.tr("Koppeln")
    expandable: !row.tile && row.paired

    onTapped: row.expandable ? row.toggle() : row.connectNow()
    onActionTapped: row.active ? BluetoothService.disconnectDevice(row.device) : row.connectNow()

    body: Component {
        Column {
            bottomPadding: 10

            Item {
                width: parent.width
                height: 46

                Text {
                    anchors {
                        left: parent.left
                        leftMargin: 16
                        verticalCenter: parent.verticalCenter
                    }
                    text: I18n.tr("Name")
                    color: Colors.fgSurface
                    font.family: Config.font
                    font.pixelSize: 13
                }

                // Leer setzt den Namen zurueck, den das Geraet selbst meldet
                AccountField {
                    id: nameField

                    anchors {
                        right: parent.right
                        rightMargin: 14
                        verticalCenter: parent.verticalCenter
                    }
                    value: row.device?.name ?? ""
                    placeholder: row.device?.deviceName || row.device?.address || ""
                    onEditingFinished: if (nameField.text.trim() !== row.device.name) BluetoothService.rename(row.device, nameField.text)
                }
            }

            Item {
                width: parent.width
                height: 46
                visible: (row.audio?.profiles.length ?? 0) > 0

                Text {
                    anchors {
                        left: parent.left
                        leftMargin: 16
                        verticalCenter: parent.verticalCenter
                    }
                    text: I18n.tr("Audioprofil")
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
                    options: row.audio?.profiles.map(p => p.name) ?? []
                    current: row.audio?.active
                    // Zwei A2DP-Profile unterscheidet nur der Codec, der steht in PipeWires Text
                    labelOf: name => row.audio?.profiles.find(p => p.name === name)?.description || BluetoothService.profileLabel(name)
                    onPicked: name => BluetoothService.setAudioProfile(row.device, name)
                }
            }

            SwitchLine {
                label: I18n.tr("Automatisch verbinden")
                checked: BluetoothService.autoConnects(row.device)
                onToggled: BluetoothService.setAutoConnect(row.device, !checked)
            }

            SwitchLine {
                label: I18n.tr("Vertrauen")
                subtitle: I18n.tr("Das Gerät darf sich ohne Nachfrage verbinden")
                checked: row.device?.trusted ?? false
                onToggled: BluetoothService.toggleTrusted(row.device)
            }

            Row {
                x: 14
                topPadding: 6
                spacing: 8

                TextButton {
                    label: row.blocked ? I18n.tr("Freigeben") : I18n.tr("Blockieren")
                    onClicked: BluetoothService.toggleBlocked(row.device)
                }

                ConfirmButton {
                    text: I18n.tr("Entfernen")
                    question: I18n.tr("Wirklich entfernen?")
                    onConfirmed: BluetoothService.forget(row.device)
                }
            }
        }
    }
}
