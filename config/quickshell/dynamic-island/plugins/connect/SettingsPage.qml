pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls

import qs
import qs.modules.services.config
import qs.modules.settings

// Seite "Geräte verwalten" im Einstellungsfenster (Manifest `pages`).
// Karten im GroupCard-Stil: Geräte, Verbindung, Funktionen, Berechtigungen,
// Verlauf. Sensible Aktionen fragen nach, bevor sie etwas tun.
Item {
    id: page

    required property var plugin
    property var args: ({})

    readonly property var svc: page.plugin?.main ?? null
    readonly property var devices: page.svc?.devices ?? []
    readonly property var history: page.svc?.history ?? []
    readonly property var pairing: page.svc?.pairing ?? null

    property string selected: ""
    property string confirmForget: ""
    property bool confirmHistory: false

    function selectDevice(id: string): void {
        page.selected = id;
        page.confirmForget = "";
    }

    Component.onCompleted: {
        if (page.args?.device)
            page.selectDevice(page.args.device);
        else if (page.devices.length > 0)
            page.selected = page.devices[0].id;
    }

    onArgsChanged: {
        if (page.args?.device)
            page.selectDevice(page.args.device);
    }

    onDevicesChanged: {
        if (page.selected === "" && page.devices.length > 0)
            page.selected = page.devices[0].id;
        if (!page.devices.some(d => d.id === page.selected))
            page.selected = page.devices.length > 0 ? page.devices[0].id : "";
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
        default property alias content: inner.data

        width: page.width
        spacing: 8

        Text {
            text: card.heading
            visible: text !== ""
            leftPadding: 4
            color: Colors.fgSurfaceVariant
            font.family: Config.font
            font.pixelSize: 13
            font.weight: Font.DemiBold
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

    component SwitchRow: Item {
        id: switchRow

        property string label: ""
        property string desc: ""
        property bool checked: false
        signal toggled()

        width: parent.width
        implicitHeight: switchRow.desc !== "" ? 60 : 48

        Column {
            anchors {
                left: parent.left
                leftMargin: 16
                right: sw.left
                rightMargin: 12
                verticalCenter: parent.verticalCenter
            }
            spacing: 2

            Text {
                width: parent.width
                text: switchRow.label
                color: Colors.fgBackground
                font.family: Config.font
                font.pixelSize: 13
                elide: Text.ElideRight
            }

            Text {
                width: parent.width
                visible: text !== ""
                text: switchRow.desc
                color: Colors.fgSurfaceVariant
                font.family: Config.font
                font.pixelSize: 11
                elide: Text.ElideRight
            }
        }

        SettingsSwitch {
            id: sw
            anchors {
                right: parent.right
                rightMargin: 16
                verticalCenter: parent.verticalCenter
            }
            checked: switchRow.checked
            onToggled: switchRow.toggled()
        }
    }

    component TextField: Rectangle {
        id: field

        property alias text: input.text
        property string placeholder: ""
        signal accepted()

        width: 240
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

    component ActionButton: Rectangle {
        id: button

        property string label: ""
        property string icon: ""
        property bool primary: false
        property bool danger: false
        signal clicked()

        implicitWidth: buttonRow.implicitWidth + 24
        implicitHeight: 32
        radius: height / 2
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
                font.pixelSize: 15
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
        TapHandler { onTapped: button.clicked() }
    }

    // ---- Inhalt ------------------------------------------------------------
    Flickable {
        id: flick

        anchors.fill: parent
        contentWidth: width
        contentHeight: content.implicitHeight + 8
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AlwaysOff }

        Column {
            id: content

            width: flick.width
            spacing: 18

            // Kopf
            Card {
                Rectangle {
                    width: parent.width
                    height: 64
                    color: "transparent"

                    Row {
                        anchors {
                            fill: parent
                            leftMargin: 16
                            rightMargin: 16
                        }
                        spacing: 12

                        Rectangle {
                            width: 38
                            height: 38
                            radius: 12
                            anchors.verticalCenter: parent.verticalCenter
                            color: Colors.alpha(Colors.primary, 0.16)

                            Text {
                                anchors.centerIn: parent
                                text: "devices"
                                color: Colors.primary
                                font.family: "Material Symbols Outlined"
                                font.pixelSize: 21
                            }
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 38 - 12 - 110

                            Text {
                                text: "HYPR Connect"
                                color: Colors.fgBackground
                                font.family: Config.font
                                font.pixelSize: 14
                                font.weight: Font.DemiBold
                            }

                            Text {
                                text: page.svc?.stateLabel ?? "Nicht verfügbar"
                                color: page.svc?.error ? Colors.error : Colors.fgSurfaceVariant
                                font.family: Config.font
                                font.pixelSize: 11
                            }
                        }

                        SettingsSwitch {
                            anchors.verticalCenter: parent.verticalCenter
                            checked: page.svc?.active ?? false
                            onToggled: {
                                if (page.svc)
                                    page.svc.toggleMaster();
                            }
                        }
                    }
                }

                Rule {}

                Item {
                    width: parent.width
                    height: 40

                    Text {
                        anchors {
                            left: parent.left
                            leftMargin: 16
                            right: relayNote.left
                            rightMargin: 12
                            verticalCenter: parent.verticalCenter
                        }
                        text: page.svc?.mock ? "Mock-Daten · der Rust-Core folgt in Phase 3"
                                             : "Verbunden über den lokalen Core"
                        color: Colors.fgSurfaceVariant
                        font.family: Config.font
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }

                    Text {
                        id: relayNote
                        anchors {
                            right: parent.right
                            rightMargin: 16
                            verticalCenter: parent.verticalCenter
                        }
                        text: `v${page.plugin?.version ?? "0.2.0"}`
                        color: Colors.fgSurfaceVariant
                        font.family: Config.font
                        font.pixelSize: 10
                    }
                }
            }

            // Geräte
            Card {
                heading: "Geräte"

                Column {
                    width: parent.width

                    // Eigene Spalte: die Delegaten des Repeaters werden zu
                    // Geschwistern und zaehlen so in die Hoehe der Karte.
                    Column {
                        width: parent.width
                        spacing: 0

                        Repeater {
                            model: page.devices

                            Item {
                                id: deviceRow

                            required property var modelData
                            required property int index

                            width: parent.width
                            height: 62

                            Rectangle {
                                anchors {
                                    left: parent.left
                                    leftMargin: 14
                                    verticalCenter: parent.verticalCenter
                                }
                                width: 32
                                height: 32
                                radius: 10
                                color: deviceRow.modelData.connected
                                     ? Colors.alpha(Colors.primary, 0.16)
                                     : Colors.alpha(Colors.fgSurface, 0.08)

                                Text {
                                    anchors.centerIn: parent
                                    text: deviceRow.modelData.icon
                                    color: deviceRow.modelData.connected ? Colors.primary : Colors.fgSurfaceVariant
                                    font.family: "Material Symbols Outlined"
                                    font.pixelSize: 18
                                }
                            }

                            TextInput {
                                id: nameInput

                                anchors {
                                    left: parent.left
                                    leftMargin: 58
                                    right: actions.left
                                    rightMargin: 12
                                    top: parent.top
                                    topMargin: 14
                                }
                                text: deviceRow.modelData.name
                                color: Colors.fgBackground
                                selectionColor: Colors.alpha(Colors.primary, 0.35)
                                selectedTextColor: Colors.fgBackground
                                font.family: Config.font
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                selectByMouse: true
                                clip: true
                                onEditingFinished: {
                                    if (page.svc)
                                        page.svc.renameDevice(deviceRow.modelData.id, nameInput.text);
                                }
                            }

                            Text {
                                anchors {
                                    left: parent.left
                                    leftMargin: 58
                                    right: actions.left
                                    rightMargin: 12
                                    top: nameInput.bottom
                                    topMargin: 3
                                }
                                text: (deviceRow.modelData.connected
                                       ? "Verbunden · " + deviceRow.modelData.address
                                       : "Offline · zuletzt " + deviceRow.modelData.lastSeen)
                                      + (deviceRow.modelData.battery >= 0 ? ` · ${deviceRow.modelData.battery} %` : "")
                                color: Colors.fgSurfaceVariant
                                font.family: Config.font
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }

                            Row {
                                id: actions

                                anchors {
                                    right: parent.right
                                    rightMargin: 12
                                    verticalCenter: parent.verticalCenter
                                }
                                spacing: 4

                                ActionButton {
                                    label: "Berechtigungen"
                                    icon: "verified_user"
                                    onClicked: page.selectDevice(deviceRow.modelData.id)
                                }

                                ActionButton {
                                    label: page.confirmForget === deviceRow.modelData.id ? "Wirklich?" : "Entfernen"
                                    icon: "delete"
                                    danger: true
                                    onClicked: {
                                        if (page.confirmForget === deviceRow.modelData.id) {
                                            page.svc.forgetDevice(deviceRow.modelData.id);
                                            page.confirmForget = "";
                                        } else {
                                            page.confirmForget = deviceRow.modelData.id;
                                        }
                                    }
                                }
                            }

                            Rule {
                                anchors.bottom: parent.bottom
                                visible: deviceRow.index < page.devices.length - 1
                            }
                        }
                    }

                    Item {
                        visible: page.devices.length === 0
                        width: parent.width
                        height: visible ? 60 : 0

                        Text {
                            anchors.centerIn: parent
                            text: "Noch kein Gerät gekoppelt"
                            color: Colors.fgSurfaceVariant
                            font.family: Config.font
                            font.pixelSize: 12
                        }
                    }
                    }

                    // Pairing inline
                    Item {
                        width: parent.width
                        height: page.pairing !== null ? 132 : 92

                        Row {
                            anchors {
                                fill: parent
                                leftMargin: 16
                                rightMargin: 16
                                topMargin: 10
                                bottomMargin: 10
                            }
                            spacing: 14

                            Rectangle {
                                visible: page.pairing !== null
                                width: 112
                                height: 112
                                radius: 9
                                color: "white"

                                Image {
                                    anchors.fill: parent
                                    anchors.margins: 4
                                    source: page.svc?.qrSource ?? ""
                                    cache: false
                                    fillMode: Image.PreserveAspectFit
                                    sourceSize.width: 208
                                    sourceSize.height: 208
                                }

                                Text {
                                    anchors.centerIn: parent
                                    visible: (page.svc?.qrSource ?? "") === ""
                                    text: "qr_code_2"
                                    color: Colors.alpha("black", 0.35)
                                    font.family: "Material Symbols Outlined"
                                    font.pixelSize: 42
                                }
                            }

                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - (page.pairing !== null ? 126 : 0)
                                spacing: 5

                                Text {
                                    text: page.pairing !== null ? "Gerät koppeln" : "Neues Gerät"
                                    color: Colors.fgBackground
                                    font.family: Config.font
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                }

                                Text {
                                    width: parent.width
                                    text: page.pairing !== null
                                          ? "QR-Code scannen oder den Code auf dem anderen Gerät eingeben."
                                          : "HYPR Connect auf dem anderen Gerät öffnen und den QR-Code scannen."
                                    color: Colors.fgSurfaceVariant
                                    font.family: Config.font
                                    font.pixelSize: 11
                                    wrapMode: Text.WordWrap
                                }

                                Text {
                                    visible: page.pairing !== null
                                    text: page.pairing?.code ?? ""
                                    color: Colors.primary
                                    font.family: Config.font
                                    font.pixelSize: 19
                                    font.weight: Font.Bold
                                    font.letterSpacing: 3
                                }

                                Row {
                                    spacing: 6

                                    ActionButton {
                                        visible: page.pairing === null
                                        label: "Koppeln"
                                        icon: "qr_code_2"
                                        primary: true
                                        onClicked: {
                                            if (page.svc)
                                                page.svc.startPairing();
                                        }
                                    }

                                    ActionButton {
                                        visible: page.pairing !== null
                                        label: "Abbrechen"
                                        icon: "close"
                                        onClicked: {
                                            if (page.svc)
                                                page.svc.cancelPairing();
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Verbindung
            Card {
                heading: "Verbindung"

                Item {
                    width: parent.width
                    height: 54

                    Text {
                        anchors {
                            left: parent.left
                            leftMargin: 16
                            verticalCenter: parent.verticalCenter
                        }
                        text: "Modus"
                        color: Colors.fgBackground
                        font.family: Config.font
                        font.pixelSize: 13
                    }

                    Row {
                        anchors {
                            right: parent.right
                            rightMargin: 16
                            verticalCenter: parent.verticalCenter
                        }
                        spacing: 4

                        Repeater {
                            model: [
                                { key: "auto", label: "Automatisch", icon: "auto_mode" },
                                { key: "direct", label: "Direkt", icon: "wifi_tethering" },
                                { key: "relay", label: "Relay", icon: "cloud" }
                            ]

                            Rectangle {
                                required property var modelData
                                readonly property bool on: page.svc?.mode === modelData.key

                                implicitWidth: modeItem.implicitWidth + 18
                                implicitHeight: 28
                                radius: height / 2
                                color: on ? Colors.primary : Colors.alpha(Colors.fgSurface, 0.06)

                                Row {
                                    id: modeItem
                                    anchors.centerIn: parent
                                    spacing: 4

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.icon
                                        color: on ? Colors.fgPrimary : Colors.fgSurfaceVariant
                                        font.family: "Material Symbols Outlined"
                                        font.pixelSize: 13
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.label
                                        color: on ? Colors.fgPrimary : Colors.fgBackground
                                        font.family: Config.font
                                        font.pixelSize: 10
                                        font.weight: Font.DemiBold
                                    }
                                }

                                HoverHandler { cursorShape: Qt.PointingHandCursor }
                                TapHandler {
                                    onTapped: {
                                        if (page.svc)
                                            page.svc.setMode(modelData.key);
                                    }
                                }
                            }
                        }
                    }
                }

                Rule {}

                Item {
                    width: parent.width
                    height: 64

                    Column {
                        anchors {
                            left: parent.left
                            leftMargin: 16
                            right: relayField.left
                            rightMargin: 12
                            verticalCenter: parent.verticalCenter
                        }
                        spacing: 2

                        Text {
                            text: "Relay-Server"
                            color: Colors.fgBackground
                            font.family: Config.font
                            font.pixelSize: 13
                        }

                        Text {
                            width: parent.width
                            text: "Selbst gehostet, sieht nur verschlüsselte Frames"
                            color: Colors.fgSurfaceVariant
                            font.family: Config.font
                            font.pixelSize: 11
                        }
                    }

                    TextField {
                        id: relayField
                        anchors {
                            right: parent.right
                            rightMargin: 16
                            verticalCenter: parent.verticalCenter
                        }
                        text: page.svc?.relayUrl ?? ""
                        placeholder: "relay.example.org:4433"
                        onAccepted: {
                            if (page.svc)
                                page.svc.setSetting("relayUrl", relayField.text.trim());
                        }
                    }
                }

                Rule {}

                Item {
                    width: parent.width
                    height: 42

                    Text {
                        anchors {
                            left: parent.left
                            leftMargin: 16
                            right: parent.right
                            rightMargin: 16
                            verticalCenter: parent.verticalCenter
                        }
                        text: page.svc?.mode === "relay"
                              ? "Nur Relay: auch außerhalb des lokalen Netzes."
                              : page.svc?.mode === "direct"
                                ? "Nur direkt: Geräte müssen im selben Netz sein."
                                : "Automatisch: direkt im LAN, Relay nur wenn nötig."
                        color: Colors.fgSurfaceVariant
                        font.family: Config.font
                        font.pixelSize: 11
                    }
                }
            }

            // Funktionen
            Card {
                heading: "Funktionen"

                Column {
                    width: parent.width

                    SwitchRow {
                        label: "Dateiübertragung"
                        desc: "Dateien an gekoppelte Geräte senden"
                        checked: page.svc?.filesOn ?? false
                        onToggled: page.svc.setSetting("files", !page.svc.filesOn)
                    }

                    Rule {}

                    SwitchRow {
                        label: "Zwischenablage"
                        desc: "Text und Links teilen"
                        checked: page.svc?.clipboardOn ?? false
                        onToggled: page.svc.setSetting("clipboard", !page.svc.clipboardOn)
                    }

                    Rule {}

                    SwitchRow {
                        label: "Benachrichtigungen"
                        desc: "Nur mit Freigabe je Gerät"
                        checked: page.svc?.notificationsOn ?? false
                        onToggled: page.svc.setSetting("notifications", !page.svc.notificationsOn)
                    }

                    Rule {}

                    SwitchRow {
                        label: "Mediensteuerung"
                        desc: "Wiedergabe auf anderen Geräten steuern"
                        checked: page.svc?.mediaOn ?? false
                        onToggled: page.svc.setSetting("media", !page.svc.mediaOn)
                    }
                }
            }

            // Berechtigungen
            Card {
                heading: "Berechtigungen"

                Item {
                    width: parent.width
                    height: 48

                    Row {
                        anchors {
                            left: parent.left
                            leftMargin: 16
                            verticalCenter: parent.verticalCenter
                        }
                        spacing: 6

                        Repeater {
                            model: page.devices

                            ActionButton {
                                required property var modelData
                                label: modelData.name
                                icon: modelData.icon
                                primary: page.selected === modelData.id
                                onClicked: page.selectDevice(modelData.id)
                            }
                        }
                    }
                }

                Rule {}

                Column {
                    width: parent.width

                    Repeater {
                        model: [
                            { key: "clipboard", label: "Zwischenablage", icon: "content_copy" },
                            { key: "files", label: "Dateien", icon: "folder" },
                            { key: "notifications", label: "Benachrichtigungen", icon: "notifications" },
                            { key: "media", label: "Mediensteuerung", icon: "play_circle" }
                        ]

                        SwitchRow {
                            required property var modelData
                            readonly property var device: page.devices.find(d => d.id === page.selected) ?? null

                            label: modelData.label
                            checked: device?.permissions?.[modelData.key] === true
                            onToggled: {
                                if (device && page.svc)
                                    page.svc.setPermission(device.id, modelData.key, !(device.permissions[modelData.key] === true));
                            }
                        }
                    }

                    Item {
                        visible: page.devices.length === 0
                        width: parent.width
                        height: visible ? 52 : 0

                        Text {
                            anchors.centerIn: parent
                            text: "Erst ein Gerät koppeln"
                            color: Colors.fgSurfaceVariant
                            font.family: Config.font
                            font.pixelSize: 12
                        }
                    }
                }
            }

            // Verlauf
            Card {
                heading: "Übertragungen"

                Column {
                    width: parent.width

                    Repeater {
                        model: page.history

                        Item {
                            id: historyRow

                            required property var modelData

                            width: parent.width
                            height: 52

                            Text {
                                anchors {
                                    left: parent.left
                                    leftMargin: 16
                                    verticalCenter: parent.verticalCenter
                                }
                                text: historyRow.modelData.ok
                                      ? (historyRow.modelData.direction === "send" ? "upload_file" : "download")
                                      : "error"
                                color: historyRow.modelData.ok ? Colors.primary : Colors.error
                                font.family: "Material Symbols Outlined"
                                font.pixelSize: 18
                            }

                            Column {
                                anchors {
                                    left: parent.left
                                    leftMargin: 44
                                    right: historyMeta.left
                                    rightMargin: 12
                                    verticalCenter: parent.verticalCenter
                                }
                                spacing: 2

                                Text {
                                    width: parent.width
                                    text: historyRow.modelData.name
                                    color: Colors.fgBackground
                                    font.family: Config.font
                                    font.pixelSize: 12
                                    elide: Text.ElideMiddle
                                }

                                Text {
                                    width: parent.width
                                    text: `${historyRow.modelData.direction === "send" ? "Gesendet" : "Empfangen"} · ${historyRow.modelData.device}`
                                    color: Colors.fgSurfaceVariant
                                    font.family: Config.font
                                    font.pixelSize: 10
                                    elide: Text.ElideRight
                                }
                            }

                            Text {
                                id: historyMeta
                                anchors {
                                    right: parent.right
                                    rightMargin: 16
                                    verticalCenter: parent.verticalCenter
                                }
                                text: `${historyRow.modelData.size} · ${historyRow.modelData.when}`
                                color: Colors.fgSurfaceVariant
                                font.family: Config.font
                                font.pixelSize: 10
                            }
                        }
                    }

                    Item {
                        width: parent.width
                        height: 46

                        Text {
                            anchors {
                                left: parent.left
                                leftMargin: 16
                                verticalCenter: parent.verticalCenter
                            }
                            text: page.history.length === 0
                                  ? "Keine Übertragungen"
                                  : `${page.history.length} Einträge`
                            color: Colors.fgSurfaceVariant
                            font.family: Config.font
                            font.pixelSize: 11
                        }

                        ActionButton {
                            anchors {
                                right: parent.right
                                rightMargin: 16
                                verticalCenter: parent.verticalCenter
                            }
                            visible: page.history.length > 0
                            label: page.confirmHistory ? "Wirklich löschen?" : "Verlauf löschen"
                            icon: "delete_sweep"
                            danger: true
                            onClicked: {
                                if (page.confirmHistory) {
                                    page.svc.clearHistory();
                                    page.confirmHistory = false;
                                } else {
                                    page.confirmHistory = true;
                                }
                            }
                        }
                    }
                }
            }

            Text {
                width: parent.width
                leftPadding: 4
                text: "Ende-zu-Ende verschlüsselt · Geräte werden beim Koppeln dauerhaft vertraut · Relay speichert keine Dateien"
                color: Colors.fgSurfaceVariant
                font.family: Config.font
                font.pixelSize: 10
                wrapMode: Text.WordWrap
            }
        }
    }
}
