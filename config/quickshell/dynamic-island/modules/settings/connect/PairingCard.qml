pragma ComponentBehavior: Bound
import QtQuick

import qs
import qs.modules.services.bluetooth
import qs.modules.services.config
import qs.modules.settings.account
import qs.modules.settings.system

// Laufende Bluetooth-Kopplung: Code bestaetigen, PIN eingeben, Fehler.
// Schnelleinstellungen und Bluetooth-Seite zeigen dieselbe Karte.
Rectangle {
    id: card

    readonly property string request: BluetoothService.pairingRequest
    readonly property bool typing: BluetoothService.pairingInputRequired
    readonly property bool valid: card.request === "passkey" ? /^[0-9]{1,6}$/.test(pin.text) : /^[^\x00\r\n]{1,16}$/.test(pin.text)

    function submit(): void {
        if (!card.valid)
            return;
        BluetoothService.submitPin(pin.text);
        pin.clear();
    }

    function focusPin(): void {
        if (card.visible && card.typing)
            Qt.callLater(pin.focusInput);
    }

    implicitHeight: column.implicitHeight + 28
    radius: 16
    color: Colors.surfaceContainer
    onVisibleChanged: card.focusPin()
    Component.onCompleted: card.focusPin()

    Connections {
        target: BluetoothService

        function onPairingRequestChanged(): void {
            pin.clear();
            card.focusPin();
        }
    }

    Column {
        id: column

        anchors {
            left: parent.left
            right: parent.right
            verticalCenter: parent.verticalCenter
            margins: 16
        }
        spacing: 10

        Text {
            width: parent.width
            text: BluetoothService.deviceName(BluetoothService.pairingDevice)
            color: Colors.fgSurface
            font.family: Config.font
            font.pixelSize: 14
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }

        Text {
            width: parent.width
            text: BluetoothService.pairingMessage
            color: card.request === "error" ? Colors.error : Colors.fgSurfaceVariant
            font.family: Config.font
            font.pixelSize: 12
            wrapMode: Text.Wrap
            maximumLineCount: 3
            elide: Text.ElideRight
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: text !== ""
            text: BluetoothService.pairingPasskey
            color: Colors.primary
            font.family: Config.font
            font.pixelSize: 28
            font.letterSpacing: 5
            font.weight: Font.DemiBold
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: card.request === "display" && BluetoothService.pairingEntered > 0
            text: I18n.tr("%1 von 6 Ziffern eingegeben").arg(BluetoothService.pairingEntered)
            color: Colors.fgSurfaceVariant
            font.family: Config.font
            font.pixelSize: 11
        }

        AccountField {
            id: pin

            width: parent.width
            visible: card.typing
            password: card.request !== "passkey"
            placeholder: card.request === "passkey" ? I18n.tr("Passkey (1–6 Ziffern)") : "PIN"
            onAccepted: card.submit()
            onEscaped: BluetoothService.cancelPairing()
        }

        Item {
            width: parent.width
            height: cancel.height

            TextButton {
                id: cancel

                label: card.request === "error" ? I18n.tr("Schließen") : I18n.tr("Abbrechen")
                onClicked: BluetoothService.cancelPairing()
            }

            TextButton {
                anchors.right: parent.right
                visible: card.typing
                enabled: card.valid
                filled: true
                label: I18n.tr("Senden")
                onClicked: card.submit()
            }

            TextButton {
                anchors.right: parent.right
                visible: card.request === "confirm" || card.request === "authorize"
                filled: true
                label: card.request === "authorize" ? I18n.tr("Erlauben") : I18n.tr("Bestätigen")
                onClicked: BluetoothService.confirmPairing(true)
            }
        }
    }
}
