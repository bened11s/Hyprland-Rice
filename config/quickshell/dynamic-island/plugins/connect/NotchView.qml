pragma ComponentBehavior: Bound
import QtQuick
import Quickshell

import qs
import qs.modules.services.config
import qs.modules.services.plugins
import qs.modules.settings

// Notch-Ansicht von HYPR Connect (Manifest `panels.notch`). Wird von der
// Notch erst beim Oeffnen gebaut, bekommt `plugin` (Kontext) und `host`
// (screen, cardRadius, close). Keine eigene Karte – die Notch ist die
// Flaeche; Aufbau und Abstaende folgen ViewPanel, Farben und Typografie der
// Rice.
Item {
    id: view

    required property var plugin
    required property var host

    readonly property var svc: view.plugin?.main ?? null
    readonly property var devices: view.svc?.devices ?? []
    readonly property var transfers: view.svc?.transfers ?? []
    readonly property var pairing: view.svc?.pairing ?? null

    implicitWidth: 520
    implicitHeight: body.implicitHeight + 2

    focus: true
    Component.onCompleted: view.forceActiveFocus()
    Keys.onEscapePressed: view.host.close()

    function openSettings(deviceId: string): void {
        view.host.close();
        pageTimer.device = deviceId;
        pageTimer.start();
    }

    function cycleMode(): void {
        const next = view.svc.mode === "auto" ? "direct"
                   : view.svc.mode === "direct" ? "relay" : "auto";
        view.svc.setMode(next);
    }

    // ---- Bausteine ---------------------------------------------------------
    component IconText: Text {
        font.family: "Material Symbols Outlined"
        color: Colors.primary
        font.pixelSize: 16
        font.variableAxes: ({ wght: 500 })
    }

    component ActionIcon: Item {
        id: action

        property string icon: ""
        property string tip: ""
        property bool danger: false
        signal clicked()

        implicitWidth: 28
        implicitHeight: 28
        opacity: actionArea.containsMouse ? 1 : 0.75

        Text {
            anchors.centerIn: parent
            text: action.icon
            color: action.danger ? Colors.error : Colors.fgBackground
            font.family: "Material Symbols Outlined"
            font.pixelSize: 17
        }

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: Colors.alpha(Colors.fgSurface, actionArea.containsMouse ? 0.14 : 0)
            z: -1
        }

        MouseArea {
            id: actionArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: action.clicked()
        }
    }

    component Chip: Rectangle {
        id: chip

        property string icon: ""
        property string label: ""
        property bool checked: false
        signal clicked()

        implicitWidth: chipRow.implicitWidth + 20
        implicitHeight: 26
        radius: height / 2
        color: chip.checked ? Colors.primary : Colors.alpha(Colors.fgSurface, 0.08)

        Row {
            id: chipRow
            anchors.centerIn: parent
            spacing: 5

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: chip.icon
                color: chip.checked ? Colors.fgPrimary : Colors.fgSurfaceVariant
                font.family: "Material Symbols Outlined"
                font.pixelSize: 14
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: chip.label
                color: chip.checked ? Colors.fgPrimary : Colors.fgBackground
                font.family: Config.font
                font.pixelSize: 11
                font.weight: Font.DemiBold
            }
        }

        HoverHandler { cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: chip.clicked() }
    }

    component DeviceRow: Rectangle {
        id: row

        required property var device

        readonly property bool connected: row.device.connected
        readonly property bool allowed: row.device.permissions?.clipboard === true

        implicitHeight: 52
        radius: 14
        color: Colors.alpha(Colors.fgSurface, rowArea.containsMouse ? 0.10 : 0.05)

        Behavior on color {
            ColorAnimation { duration: Appearance.fadeDuration }
        }

        Row {
            anchors {
                fill: parent
                leftMargin: 10
                rightMargin: 8
            }
            spacing: 10

            // Geraetesymbol
            Rectangle {
                width: 32
                height: 32
                radius: 10
                anchors.verticalCenter: parent.verticalCenter
                color: row.connected ? Colors.alpha(Colors.primary, 0.16)
                                     : Colors.alpha(Colors.fgSurface, 0.08)

                Text {
                    anchors.centerIn: parent
                    text: row.device.icon
                    color: row.connected ? Colors.primary : Colors.fgSurfaceVariant
                    font.family: "Material Symbols Outlined"
                    font.pixelSize: 18
                }
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 32 - statusRow.implicitWidth - 20

                Text {
                    width: parent.width
                    text: row.device.name
                    color: Colors.fgBackground
                    font.family: Config.font
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    text: row.connected ? `Verbunden · ${row.device.address}`
                                        : `Offline · zuletzt ${row.device.lastSeen}`
                    color: row.connected ? Colors.alpha(Colors.fgBackground, 0.62)
                                         : Colors.fgSurfaceVariant
                    font.family: Config.font
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }
            }

            Row {
                id: statusRow
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: row.device.battery >= 0
                    text: row.device.battery >= 0 ? `${row.device.battery} %` : ""
                    color: Colors.alpha(Colors.fgBackground, 0.62)
                    font.family: Config.font
                    font.pixelSize: 10
                    font.weight: Font.Medium
                    font.features: { "tnum": 1 }
                }

                ActionIcon {
                    visible: row.connected && view.svc.filesOn
                    icon: "attach_file"
                    onClicked: view.svc.sendFile(row.device.id)
                }

                ActionIcon {
                    visible: row.connected
                    icon: "content_copy"
                    onClicked: view.svc.syncClipboard()
                }

                ActionIcon {
                    icon: "tune"
                    onClicked: view.openSettings(row.device.id)
                }
            }
        }

        MouseArea {
            id: rowArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.NoButton
        }
    }

    Timer {
        id: pageTimer

        property string device: ""
        interval: 40
        onTriggered: {
            SettingsState.openPage(Plugins.pageSection("connect/manage"), { device: pageTimer.device });
            pageTimer.device = "";
        }
    }

    // ---- Inhalt ------------------------------------------------------------
    Column {
        id: body

        width: parent.width
        spacing: 10

        // Kopf: Status, Name, Modus links – Zustand und Hauptschalter rechts
        Item {
            width: parent.width
            height: 26

            Row {
                anchors {
                    left: parent.left
                    verticalCenter: parent.verticalCenter
                }
                spacing: 8

                IconText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "devices"
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "HYPR Connect"
                    color: Colors.fgBackground
                    font.family: Config.font
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    implicitWidth: modeRow.implicitWidth + 16
                    implicitHeight: 22
                    radius: height / 2
                    color: Colors.alpha(Colors.fgSurface, 0.08)

                    Row {
                        id: modeRow
                        anchors.centerIn: parent
                        spacing: 4

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: view.svc?.modeIcon ?? "auto_mode"
                            color: Colors.fgSurfaceVariant
                            font.family: "Material Symbols Outlined"
                            font.pixelSize: 12
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: view.svc?.modeLabel ?? "Auto"
                            color: Colors.fgSurfaceVariant
                            font.family: Config.font
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }
                    }

                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: view.cycleMode() }
                }
            }

            Row {
                anchors {
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                }
                spacing: 8

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: view.svc?.stateLabel ?? ""
                    color: view.svc?.error ? Colors.error : Colors.alpha(Colors.fgBackground, 0.62)
                    font.family: Config.font
                    font.pixelSize: 11
                }

                SettingsSwitch {
                    anchors.verticalCenter: parent.verticalCenter
                    checked: view.svc?.active ?? false
                    onToggled: {
                        if (view.svc)
                            view.svc.toggleMaster();
                    }
                }
            }
        }

        // Fehlerzeile (nur wenn es etwas zu sagen gibt)
        Rectangle {
            visible: (view.svc?.error ?? "") !== ""
            width: parent.width
            height: visible ? 30 : 0
            radius: 10
            color: Colors.alpha(Colors.error, 0.14)

            Row {
                anchors {
                    fill: parent
                    leftMargin: 10
                    rightMargin: 10
                }
                spacing: 6

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "error"
                    color: Colors.error
                    font.family: "Material Symbols Outlined"
                    font.pixelSize: 15
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 21
                    text: view.svc?.error ?? ""
                    color: Colors.error
                    font.family: Config.font
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }
            }
        }

        // Geraete
        Item {
            width: parent.width
            height: 26

            Row {
                anchors {
                    left: parent.left
                    verticalCenter: parent.verticalCenter
                }
                spacing: 6

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Geräte"
                    color: Colors.fgBackground
                    font.family: Config.font
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: view.devices.length
                    color: Colors.fgSurfaceVariant
                    font.family: Config.font
                    font.pixelSize: 11
                }
            }

            Chip {
                anchors {
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                }
                icon: "add"
                label: "Koppeln"
                checked: view.pairing !== null
                onClicked: view.pairing ? view.svc.cancelPairing() : view.svc.startPairing()
            }
        }

        Column {
            width: parent.width
            spacing: 6

            Repeater {
                model: view.devices

                DeviceRow {
                    required property var modelData
                    width: body.width
                    device: modelData
                }
            }

            Rectangle {
                visible: view.devices.length === 0
                width: parent.width
                height: visible ? 66 : 0
                radius: 14
                color: Colors.alpha(Colors.fgSurface, 0.04)

                Column {
                    anchors.centerIn: parent
                    spacing: 4

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "devices_other"
                        color: Colors.fgSurfaceVariant
                        font.family: "Material Symbols Outlined"
                        font.pixelSize: 22
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Noch kein Gerät gekoppelt"
                        color: Colors.fgSurfaceVariant
                        font.family: Config.font
                        font.pixelSize: 11
                    }
                }
            }
        }

        // Pairing: QR + kurzer Code
        Rectangle {
            visible: view.pairing !== null
            width: parent.width
            height: visible ? 150 : 0
            radius: 16
            color: Colors.alpha(Colors.fgSurface, 0.06)

            Row {
                anchors {
                    fill: parent
                    margins: 12
                }
                spacing: 14

                Rectangle {
                    width: 126
                    height: 126
                    radius: 10
                    color: "white"

                    Image {
                        anchors.fill: parent
                        anchors.margins: 5
                        source: view.svc?.qrSource ?? ""
                        cache: false
                        fillMode: Image.PreserveAspectFit
                        sourceSize.width: 232
                        sourceSize.height: 232
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: (view.svc?.qrSource ?? "") === ""
                        text: "qr_code_2"
                        color: Colors.alpha("black", 0.35)
                        font.family: "Material Symbols Outlined"
                        font.pixelSize: 48
                    }
                }

                Column {
                    width: parent.width - 140
                    spacing: 4

                    Text {
                        text: "Gerät koppeln"
                        color: Colors.fgBackground
                        font.family: Config.font
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }

                    Text {
                        width: parent.width
                        text: "QR-Code auf dem anderen Gerät scannen oder den Code eingeben."
                        color: Colors.alpha(Colors.fgBackground, 0.62)
                        font.family: Config.font
                        font.pixelSize: 11
                        wrapMode: Text.WordWrap
                    }

                    Text {
                        text: view.pairing?.code ?? ""
                        color: Colors.primary
                        font.family: Config.font
                        font.pixelSize: 22
                        font.weight: Font.Bold
                        font.letterSpacing: 4
                    }

                    Text {
                        text: "Gültig für 2 Minuten"
                        color: Colors.fgSurfaceVariant
                        font.family: Config.font
                        font.pixelSize: 10
                    }

                    Chip {
                        icon: "close"
                        label: "Abbrechen"
                        onClicked: view.svc.cancelPairing()
                    }
                }
            }
        }

        // Laufende Uebertragungen
        Column {
            width: parent.width
            spacing: 6

            Repeater {
                model: view.transfers

                Rectangle {
                    id: transferRow

                    required property var modelData

                    width: body.width
                    height: 54
                    radius: 14
                    color: Colors.alpha(Colors.fgSurface, 0.05)

                    Row {
                        anchors {
                            fill: parent
                            margins: 10
                        }
                        spacing: 10

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: transferRow.modelData.direction === "send" ? "upload_file" : "download"
                            color: Colors.primary
                            font.family: "Material Symbols Outlined"
                            font.pixelSize: 20
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 154

                            Row {
                                width: parent.width
                                spacing: 6

                                Text {
                                    width: Math.min(implicitWidth, parent.width - 40)
                                    text: transferRow.modelData.name
                                    color: Colors.fgBackground
                                    font.family: Config.font
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideMiddle
                                }

                                Text {
                                    text: `${transferRow.modelData.done} %`
                                    color: Colors.primary
                                    font.family: Config.font
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                }
                            }

                            Text {
                                text: `${transferRow.modelData.device} · ${transferRow.modelData.speed}`
                                color: Colors.fgSurfaceVariant
                                font.family: Config.font
                                font.pixelSize: 10
                            }

                            Rectangle {
                                width: parent.width
                                height: 4
                                radius: 2
                                color: Colors.alpha(Colors.fgSurface, 0.14)

                                Rectangle {
                                    width: parent.width * transferRow.modelData.done / 100
                                    height: parent.height
                                    radius: 2
                                    color: Colors.primary

                                    Behavior on width {
                                        NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                                    }
                                }
                            }
                        }

                        Item {
                            width: 76
                            height: parent.height

                            Text {
                                anchors.centerIn: parent
                                text: {
                                    const d = transferRow.modelData;
                                    return `${(d.bytesDone / 1048576).toFixed(1)} / ${(d.bytesTotal / 1048576).toFixed(0)} MB`;
                                }
                                color: Colors.alpha(Colors.fgBackground, 0.62)
                                font.family: Config.font
                                font.pixelSize: 9
                                font.features: { "tnum": 1 }
                            }
                        }

                        ActionIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            icon: "close"
                            danger: true
                            onClicked: view.svc.cancelTransfer(transferRow.modelData.id)
                        }
                    }
                }
            }
        }

        // Fusszeile: Funktionen im Schnellzugriff
        Item {
            width: parent.width
            height: 26

            Row {
                anchors {
                    left: parent.left
                    verticalCenter: parent.verticalCenter
                }
                spacing: 6

                Chip {
                    icon: "content_copy"
                    label: "Clipboard"
                    checked: view.svc?.clipboardOn ?? false
                    onClicked: view.svc.setSetting("clipboard", !(view.svc.clipboardOn))
                }

                Chip {
                    icon: "notifications"
                    label: "Hinweise"
                    checked: view.svc?.notificationsOn ?? false
                    onClicked: view.svc.setSetting("notifications", !(view.svc.notificationsOn))
                }

                Chip {
                    icon: "play_circle"
                    label: "Medien"
                    checked: view.svc?.mediaOn ?? false
                    onClicked: view.svc.setSetting("media", !(view.svc.mediaOn))
                }
            }

            Chip {
                anchors {
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                }
                icon: "tune"
                label: "Einstellungen"
                onClicked: view.openSettings("")
            }
        }
    }
}
