pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs

import qs
import qs.modules.services.config
import qs.modules.services.plugins
import qs.modules.settings

// Seite „Geräte verwalten“ im Einstellungsfenster. Sie ist die ausführliche
// Ansicht derselben Daten wie die Notch: KDE Connect liefert Zustand und
// Aktionen, die Shell nur die Oberfläche. Keine Doppelpflege von Geräten.
Item {
    id: page

    required property var plugin
    property var args: ({})

    readonly property var svc: page.plugin?.main ?? null
    readonly property var devices: Array.isArray(page.svc?.devices) ? page.svc.devices : []
    readonly property var connected: page.devices.filter(d => d.reachable === true)

    property string confirmForget: ""
    property string selectedSend: ""
    property string fileDevice: ""

    function selectDefault(): void {
        const connected = Array.isArray(page.connected) ? page.connected : [];
        if (page.selectedSend !== "" && connected.some(d => d.id === page.selectedSend))
            return;
        page.selectedSend = connected.length > 0 ? connected[0].id : "";
    }

    function statusText(): string {
        if (!page.svc)
            return "Wird geladen …";
        if (page.svc.loading)
            return "Suche …";
        if (!page.svc.available)
            return "KDE-Connect-Dienst nicht erreichbar";
        const n = page.svc.connectedCount;
        return n === 0 ? "Keine aktive Verbindung"
                       : n === 1 ? "1 Gerät verbunden" : `${n} Geräte verbunden`;
    }

    function sendText(field: var): void {
        if (!page.svc || page.selectedSend === "")
            return;
        if (page.svc.allowText === false)
            return;
        page.svc.shareText(page.selectedSend, field.text);
        field.text = "";
    }

    function openFeatures(): void {
        SettingsState.openPage(Plugins.sectionPrefix + "kdeconnect");
    }

    Component.onCompleted: {
        page.selectDefault();
        page.svc?.refresh();
    }

    onDevicesChanged: page.selectDefault()
    onArgsChanged: {
        if (page.args?.device)
            page.confirmForget = "";
    }

    // ---- Bausteine ---------------------------------------------------------
    component Rule: Rectangle {
        width: parent.width
        height: 1
        color: Colors.alpha(Colors.outline, 0.15)
    }

    component Card: Column {
        id: card

        property string heading: ""
        property string hint: ""
        default property alias content: inner.data

        width: page.width
        spacing: 8

        Row {
            width: parent.width
            spacing: 8

            Text {
                text: card.heading
                visible: text !== ""
                anchors.verticalCenter: parent.verticalCenter
                color: Colors.fgSurfaceVariant
                font.family: Config.font
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }

            Text {
                text: card.hint
                visible: text !== ""
                anchors.verticalCenter: parent.verticalCenter
                color: Colors.alpha(Colors.fgSurfaceVariant, 0.7)
                font.family: Config.font
                font.pixelSize: 11
            }
        }

        Rectangle {
            width: parent.width
            height: inner.implicitHeight
            radius: 16
            color: Colors.alpha(Colors.fgSurface, 0.04)
            clip: true

            Column {
                id: inner
                width: parent.width
            }
        }
    }

    component ActionButton: Rectangle {
        id: button

        property string label: ""
        property string icon: ""
        property bool primary: false
        property bool danger: false
        signal clicked()

        implicitWidth: buttonRow.implicitWidth + 22
        implicitHeight: 30
        radius: height / 2
        opacity: button.enabled ? 1 : 0.45
        color: button.primary ? Colors.primary
             : button.danger ? Colors.alpha(Colors.error, 0.12)
             : Colors.alpha(Colors.fgSurface, 0.08)

        Row {
            id: buttonRow
            anchors.centerIn: parent
            spacing: 5

            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: button.icon !== ""
                text: button.icon
                color: button.primary ? Colors.fgPrimary : button.danger ? Colors.error : Colors.fgBackground
                font.family: "Material Symbols Outlined"
                font.pixelSize: 14
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: button.label
                color: button.primary ? Colors.fgPrimary : button.danger ? Colors.error : Colors.fgBackground
                font.family: Config.font
                font.pixelSize: 11
                font.weight: Font.DemiBold
            }
        }

        HoverHandler { cursorShape: Qt.PointingHandCursor }
        TapHandler {
            enabled: button.enabled
            onTapped: button.clicked()
        }
    }

    component TextField: Rectangle {
        id: field

        property alias text: input.text
        property string placeholder: ""
        signal accepted()

        height: 34
        radius: 10
        color: Colors.alpha(Colors.fgSurface, 0.06)
        border.width: input.activeFocus ? 1 : 0
        border.color: Colors.primary

        TextInput {
            id: input

            anchors {
                fill: parent
                leftMargin: 10
                rightMargin: 10
            }
            verticalAlignment: TextInput.AlignVCenter
            color: Colors.fgBackground
            selectionColor: Colors.alpha(Colors.primary, 0.35)
            selectedTextColor: Colors.fgBackground
            font.family: Config.font
            font.pixelSize: 12
            selectByMouse: true
            clip: true
            onEditingFinished: field.accepted()

            Text {
                anchors.fill: parent
                verticalAlignment: Text.AlignVCenter
                visible: input.text === "" && !input.activeFocus
                text: field.placeholder
                color: Colors.fgSurfaceVariant
                font.family: Config.font
                font.pixelSize: 12
            }
        }
    }

    component DeviceItem: Column {
        id: deviceItem

        required property var device
        readonly property bool connected: deviceItem.device.reachable === true
        readonly property bool paired: deviceItem.device.paired === true
        readonly property bool incoming: deviceItem.device.pairRequestedByPeer === true
        readonly property bool outgoing: deviceItem.device.pairRequested === true

        width: parent.width
        spacing: 10
        topPadding: 14
        bottomPadding: 14
        leftPadding: 16
        rightPadding: 16

        Row {
            width: parent.width - 32
            spacing: 12

            Rectangle {
                width: 38
                height: 38
                radius: 12
                anchors.verticalCenter: parent.verticalCenter
                color: deviceItem.connected ? Colors.alpha(Colors.primary, 0.16)
                                            : Colors.alpha(Colors.fgSurface, 0.08)

                Text {
                    anchors.centerIn: parent
                    text: deviceItem.device.icon
                    color: deviceItem.connected ? Colors.primary : Colors.fgSurfaceVariant
                    font.family: "Material Symbols Outlined"
                    font.pixelSize: 20
                }
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 50 - battery.width - 16
                spacing: 2

                Text {
                    width: parent.width
                    text: deviceItem.device.name
                    color: Colors.fgBackground
                    font.family: Config.font
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    text: {
                        if (deviceItem.incoming)
                            return `Kopplungsanfrage · Schlüssel ${deviceItem.device.fingerprint}`;
                        if (deviceItem.outgoing)
                            return "Warte auf Bestätigung am Gerät";
                        if (!deviceItem.paired)
                            return deviceItem.connected ? `Verfügbar · ${deviceItem.device.address}` : "Verfügbar";
                        if (!deviceItem.connected)
                            return `Offline${deviceItem.device.fingerprint ? " · Schlüssel " + deviceItem.device.fingerprint : ""}`;
                        return `${deviceItem.device.address} · Schlüssel ${deviceItem.device.fingerprint}`;
                    }
                    color: deviceItem.incoming ? Colors.primary : Colors.fgSurfaceVariant
                    font.family: Config.font
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }
            }

            Text {
                id: battery

                anchors.verticalCenter: parent.verticalCenter
                visible: deviceItem.connected && deviceItem.device.battery >= 0
                text: visible ? `${deviceItem.device.battery} %` : ""
                color: Colors.alpha(Colors.fgBackground, 0.62)
                font.family: Config.font
                font.pixelSize: 11
                font.weight: Font.Medium
            }
        }

        Flow {
            width: parent.width - 32
            spacing: 6

            ActionButton {
                visible: deviceItem.incoming
                label: "Annehmen"
                icon: "link"
                primary: true
                onClicked: page.svc?.acceptPairing(deviceItem.device.id)
            }

            ActionButton {
                visible: deviceItem.incoming
                label: "Ablehnen"
                icon: "close"
                danger: true
                onClicked: page.svc?.cancelPairing(deviceItem.device.id)
            }

            ActionButton {
                visible: !deviceItem.paired && !deviceItem.incoming
                label: "Koppeln"
                icon: "add_link"
                primary: true
                onClicked: page.svc?.pair(deviceItem.device.id)
            }

            ActionButton {
                visible: deviceItem.paired && deviceItem.connected
                         && (page.svc?.allowPing ?? true)
                label: "Ping"
                icon: "notifications_active"
                onClicked: page.svc?.ping(deviceItem.device.id)
            }

            ActionButton {
                visible: deviceItem.paired && deviceItem.connected
                         && (page.svc?.allowPing ?? true)
                label: "Klingeln"
                icon: "ring_volume"
                onClicked: page.svc?.ring(deviceItem.device.id)
            }

            ActionButton {
                visible: deviceItem.paired && deviceItem.connected
                         && (page.svc?.allowClipboard ?? true)
                label: "Clipboard"
                icon: "content_copy"
                onClicked: page.svc?.sendClipboard(deviceItem.device.id)
            }

            ActionButton {
                visible: deviceItem.paired && deviceItem.connected
                         && (page.svc?.allowFiles ?? true)
                label: "Datei"
                icon: "attach_file"
                onClicked: {
                    page.fileDevice = deviceItem.device.id;
                    fileDialog.open();
                }
            }

            ActionButton {
                visible: deviceItem.paired && deviceItem.connected
                label: "Verschlüsselung"
                icon: "lock"
                onClicked: page.svc?.encryptionInfo(deviceItem.device.id)
            }

            ActionButton {
                visible: deviceItem.paired && page.confirmForget !== deviceItem.device.id
                label: "Entkoppeln"
                icon: "link_off"
                danger: true
                onClicked: page.confirmForget = deviceItem.device.id
            }
        }

        // Bestätigung vor dem Entkoppeln
        Rectangle {
            width: parent.width - 32
            height: confirmRow.implicitHeight + 18
            radius: 10
            visible: deviceItem.paired && page.confirmForget === deviceItem.device.id
            color: Colors.alpha(Colors.error, 0.10)

            Row {
                id: confirmRow
                anchors {
                    left: parent.left
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                    margins: 10
                }
                spacing: 8

                Text {
                    width: parent.width - 150
                    anchors.verticalCenter: parent.verticalCenter
                    text: `„${deviceItem.device.name}“ wirklich entkoppeln?`
                    color: Colors.fgBackground
                    font.family: Config.font
                    font.pixelSize: 11
                    wrapMode: Text.Wrap
                }

                ActionButton {
                    label: "Entkoppeln"
                    danger: true
                    onClicked: {
                        page.svc?.unpair(deviceItem.device.id);
                        page.confirmForget = "";
                    }
                }

                ActionButton {
                    label: "Abbrechen"
                    onClicked: page.confirmForget = ""
                }
            }
        }

        // Verschlüsselungsdetails, falls abgefragt
        Text {
            width: parent.width - 32
            visible: page.svc?.encryptionFor === deviceItem.device.id
                     && (page.svc?.encryptionBusy || page.svc?.encryptionText !== "")
            text: page.svc?.encryptionBusy ? "Lade Verschlüsselungsinformationen …"
                                           : (page.svc?.encryptionText ?? "")
            color: Colors.fgSurfaceVariant
            font.family: Config.font
            font.pixelSize: 10
            wrapMode: Text.Wrap
        }

        Rule {}
    }

    FileDialog {
        id: fileDialog

        title: "Datei senden"
        fileMode: FileDialog.OpenFile
        onAccepted: {
            if (page.fileDevice !== "")
                page.svc?.shareFile(page.fileDevice, selectedFile.toString());
            page.fileDevice = "";
        }
        onRejected: page.fileDevice = ""
    }

    // ---- Inhalt ------------------------------------------------------------
    Flickable {
        id: flick

        anchors.fill: parent
        contentWidth: width
        contentHeight: content.implicitHeight + 8
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ScrollBar.vertical: ScrollBar {}

        Column {
            id: content

            width: flick.width
            spacing: 18

            // Kopf
            Column {
                width: parent.width
                spacing: 8

                Rectangle {
                    width: parent.width
                    height: headerRow.implicitHeight + 28
                    radius: 16
                    color: Colors.alpha(Colors.fgSurface, 0.04)

                    Row {
                        id: headerRow

                        anchors {
                            left: parent.left
                            right: parent.right
                            verticalCenter: parent.verticalCenter
                            margins: 16
                        }
                        spacing: 12

                        Rectangle {
                            width: 42
                            height: 42
                            radius: 13
                            anchors.verticalCenter: parent.verticalCenter
                            color: Colors.alpha(Colors.primary, 0.16)

                            Text {
                                anchors.centerIn: parent
                                text: "devices"
                                color: Colors.primary
                                font.family: "Material Symbols Outlined"
                                font.pixelSize: 23
                            }
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 42 - actionRow.width - 36
                            spacing: 2

                            Text {
                                text: "KDE Connect"
                                color: Colors.fgBackground
                                font.family: Config.font
                                font.pixelSize: 15
                                font.weight: Font.DemiBold
                            }

                            Text {
                                width: parent.width
                                text: page.statusText()
                                color: page.svc?.available === false ? Colors.error : Colors.fgSurfaceVariant
                                font.family: Config.font
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }
                        }

                        Row {
                            id: actionRow
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 6

                            ActionButton {
                                label: "Funktionen"
                                icon: "tune"
                                onClicked: page.openFeatures()
                            }

                            ActionButton {
                                label: "Suchen"
                                icon: "search"
                                primary: true
                                onClicked: page.svc?.discover()
                            }

                            ActionButton {
                                label: "Aktualisieren"
                                icon: "refresh"
                                onClicked: page.svc?.refresh()
                            }
                        }
                    }
                }

                Text {
                    width: parent.width
                    leftPadding: 4
                    visible: page.svc?.message !== "" || page.svc?.lastError !== ""
                    text: page.svc?.lastError !== "" ? page.svc.lastError : (page.svc?.message ?? "")
                    color: page.svc?.lastError !== "" ? Colors.error : Colors.fgSurfaceVariant
                    font.family: Config.font
                    font.pixelSize: 11
                    wrapMode: Text.Wrap
                }
            }

            // Geräte
            Card {
                heading: "Geräte"
                hint: page.devices.length > 0 ? `${page.devices.length} bekannt` : ""

                Repeater {
                    model: page.devices

                    DeviceItem {
                        required property var modelData
                        device: modelData
                    }
                }

                Column {
                    width: parent.width
                    visible: page.devices.length === 0
                    spacing: 5
                    padding: 18

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "devices_other"
                        color: Colors.primary
                        font.family: "Material Symbols Outlined"
                        font.pixelSize: 26
                    }

                    Text {
                        width: parent.width - 36
                        horizontalAlignment: Text.AlignHCenter
                        text: page.svc?.available ? "Kein Gerät gefunden" : "KDE Connect ist nicht erreichbar"
                        color: Colors.fgBackground
                        font.family: Config.font
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                    }

                    Text {
                        width: parent.width - 36
                        horizontalAlignment: Text.AlignHCenter
                        text: page.svc?.available
                              ? "Öffne KDE Connect auf dem Handy und tippe auf „Gerät hinzufügen“. Der Fund erscheint hier automatisch."
                              : "Prüfe, ob kdeconnectd läuft. Die Shell startet den Dienst nicht selbst."
                        color: Colors.fgSurfaceVariant
                        font.family: Config.font
                        font.pixelSize: 11
                        wrapMode: Text.Wrap
                    }
                }
            }

            // Senden
            Card {
                heading: "Text oder Link senden"
                hint: page.svc?.allowText === false
                      ? "in den Einstellungen ausgeschaltet"
                      : "an ein verbundenes Gerät"

                Column {
                    width: parent.width
                    spacing: 10
                    padding: 16

                    Text {
                        visible: page.connected.length === 0
                        text: "Kein verbundenes Gerät. Koppeln und verbinden zuerst."
                        color: Colors.fgSurfaceVariant
                        font.family: Config.font
                        font.pixelSize: 11
                    }

                    Text {
                        visible: page.svc?.allowText === false
                        text: "Textversand ist aus. Unter Einstellungen → Plugins → KDE Connect wieder einschalten."
                        color: Colors.fgSurfaceVariant
                        font.family: Config.font
                        font.pixelSize: 11
                        wrapMode: Text.Wrap
                    }

                    Flow {
                        width: parent.width - 32
                        spacing: 6

                        Repeater {
                            model: page.connected

                            Rectangle {
                                id: deviceChip

                                required property var modelData
                                readonly property bool checked: page.selectedSend === modelData.id

                                width: chipRow.implicitWidth + 20
                                height: 28
                                radius: 14
                                color: deviceChip.checked ? Colors.primary : Colors.alpha(Colors.fgSurface, 0.08)

                                Row {
                                    id: chipRow
                                    anchors.centerIn: parent
                                    spacing: 5

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: deviceChip.modelData.icon
                                        color: deviceChip.checked ? Colors.fgPrimary : Colors.fgSurfaceVariant
                                        font.family: "Material Symbols Outlined"
                                        font.pixelSize: 14
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: deviceChip.modelData.name
                                        color: deviceChip.checked ? Colors.fgPrimary : Colors.fgBackground
                                        font.family: Config.font
                                        font.pixelSize: 11
                                    }
                                }

                                TapHandler {
                                    onTapped: page.selectedSend = deviceChip.modelData.id
                                }
                            }
                        }
                    }

                    Row {
                        width: parent.width - 32
                        spacing: 8

                        TextField {
                            id: textField
                            width: parent.width - sendButton.width - 8
                            placeholder: "Text oder Link …"
                            onAccepted: page.sendText(textField)
                        }

                        ActionButton {
                            id: sendButton
                            label: "Senden"
                            icon: "send"
                            primary: true
                            enabled: page.selectedSend !== "" && textField.text.trim() !== ""
                                     && page.svc?.allowText !== false
                            onClicked: page.sendText(textField)
                        }
                    }
                }
            }

            // Sicherheit
            Column {
                width: parent.width
                spacing: 8

                Text {
                    text: "Sicherheit"
                    leftPadding: 4
                    color: Colors.fgSurfaceVariant
                    font.family: Config.font
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }

                Rectangle {
                    width: parent.width
                    height: securityText.implicitHeight + 28
                    radius: 16
                    color: Colors.alpha(Colors.fgSurface, 0.04)

                    Row {
                        id: securityText
                        anchors {
                            left: parent.left
                            right: parent.right
                            verticalCenter: parent.verticalCenter
                            margins: 16
                        }
                        spacing: 12

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "enhanced_encryption"
                            color: Colors.primary
                            font.family: "Material Symbols Outlined"
                            font.pixelSize: 20
                        }

                        Text {
                            width: parent.width - 40
                            text: "Verbindungen und Dateien laufen verschlüsselt über KDE Connect. Der Schlüssel wird beim Koppeln verglichen; die Shell speichert keine Zugangsdaten. Entkoppeln entzieht dem Gerät den Zugriff sofort."
                            color: Colors.fgSurfaceVariant
                            font.family: Config.font
                            font.pixelSize: 11
                            lineHeight: 1.2
                            wrapMode: Text.Wrap
                        }
                    }
                }
            }
        }
    }
}
