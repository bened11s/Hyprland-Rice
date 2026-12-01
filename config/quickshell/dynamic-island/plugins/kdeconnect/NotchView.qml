pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Dialogs

import qs
import qs.modules.services.config
import qs.modules.settings

// KDE-Connect-Ansicht in der Notch (Manifest `panels.notch`). Die Notch
// stellt die Karte; hier stehen nur Inhalt und Aktionen. Es gibt bewusst
// keine zweite Geräteverwaltung: KDE Connect bleibt die Quelle der Wahrheit,
// die Shell zeigt und bedient sie.
Item {
    id: view

    required property var plugin
    required property var host

    readonly property var svc: view.plugin?.main ?? null
    readonly property var devices: Array.isArray(view.svc?.devices) ? view.svc.devices : []
    readonly property var shown: view.devices
    readonly property var requests: view.devices.filter(d => d.pairRequestedByPeer)

    property string fileDevice: ""

    implicitWidth: 540
    implicitHeight: body.implicitHeight + 2

    focus: true
    Component.onCompleted: {
        view.forceActiveFocus();
        view.svc?.refresh();
    }
    Keys.onEscapePressed: view.host.close()

    function openSettings(deviceId: string): void {
        view.host.close();
        pageTimer.device = deviceId;
        pageTimer.start();
    }

    function stateText(): string {
        if (!view.svc)
            return "Wird geladen …";
        if (view.svc.loading)
            return "Suche …";
        if (!view.svc.available)
            return "Nicht erreichbar";
        const n = view.svc.connectedCount;
        return n === 0 ? "Keine Verbindung" : n === 1 ? "1 Gerät verbunden" : `${n} Geräte verbunden`;
    }

    // ---- Bausteine ---------------------------------------------------------
    component ActionIcon: Item {
        id: action

        property string icon: ""
        property bool danger: false
        signal clicked()

        implicitWidth: 28
        implicitHeight: 28
        opacity: actionArea.containsMouse ? 1 : 0.72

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
        readonly property bool connected: row.device.reachable === true
        readonly property bool paired: row.device.paired === true
        readonly property bool incoming: row.device.pairRequestedByPeer === true
        readonly property bool outgoing: row.device.pairRequested === true

        implicitHeight: row.incoming ? 64 : 54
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

            Rectangle {
                width: 34
                height: 34
                radius: 11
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
                width: parent.width - 34 - actions.implicitWidth - 30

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
                    text: {
                        if (row.incoming)
                            return `Kopplungsanfrage · ${row.device.fingerprint}`;
                        if (row.outgoing)
                            return "Warte auf Bestätigung am Gerät";
                        if (!row.paired)
                            return row.connected ? `Verfügbar · ${row.device.address}` : "Verfügbar";
                        if (!row.connected)
                            return "Offline";
                        return row.device.address !== "" ? `Verbunden · ${row.device.address}` : "Verbunden";
                    }
                    color: row.incoming ? Colors.primary
                         : row.connected ? Colors.alpha(Colors.fgBackground, 0.62)
                         : Colors.fgSurfaceVariant
                    font.family: Config.font
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }
            }

            Row {
                id: actions
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: row.connected && row.device.battery >= 0
                    text: visible ? `${row.device.battery} %` : ""
                    color: Colors.alpha(Colors.fgBackground, 0.62)
                    font.family: Config.font
                    font.pixelSize: 10
                    font.weight: Font.Medium
                }

                Chip {
                    visible: row.incoming
                    icon: "link"
                    label: "Annehmen"
                    checked: true
                    onClicked: view.svc?.acceptPairing(row.device.id)
                }

                Chip {
                    visible: row.incoming
                    icon: "close"
                    label: ""
                    onClicked: view.svc?.cancelPairing(row.device.id)
                }

                Chip {
                    visible: !row.paired && !row.incoming
                    icon: "add_link"
                    label: "Koppeln"
                    onClicked: view.svc?.pair(row.device.id)
                }

                ActionIcon {
                    visible: row.paired && row.connected && (view.svc?.allowPing ?? true)
                    icon: "notifications_active"
                    onClicked: view.svc?.ping(row.device.id)
                }

                ActionIcon {
                    visible: row.paired && row.connected && (view.svc?.allowClipboard ?? true)
                    icon: "content_copy"
                    onClicked: view.svc?.sendClipboard(row.device.id)
                }

                ActionIcon {
                    visible: row.paired && row.connected && (view.svc?.allowFiles ?? true)
                    icon: "attach_file"
                    onClicked: {
                        view.fileDevice = row.device.id;
                        fileDialog.open();
                    }
                }

                ActionIcon {
                    visible: row.paired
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
            SettingsState.openPage("@page:kdeconnect/manage",
                                   pageTimer.device ? { device: pageTimer.device } : {});
            pageTimer.device = "";
        }
    }

    FileDialog {
        id: fileDialog

        title: "Datei senden"
        fileMode: FileDialog.OpenFile
        onAccepted: {
            if (view.fileDevice !== "")
                view.svc?.shareFile(view.fileDevice, selectedFile.toString());
            view.fileDevice = "";
        }
        onRejected: view.fileDevice = ""
    }

    // ---- Inhalt ------------------------------------------------------------
    Column {
        id: body

        width: parent.width
        spacing: 10

        Item {
            width: parent.width
            height: 38

            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10

                Rectangle {
                    width: 34
                    height: 34
                    radius: 11
                    anchors.verticalCenter: parent.verticalCenter
                    color: Colors.alpha(Colors.primary, 0.16)

                    Text {
                        anchors.centerIn: parent
                        text: "devices"
                        color: Colors.primary
                        font.family: "Material Symbols Outlined"
                        font.pixelSize: 19
                    }
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1

                    Text {
                        text: "KDE Connect"
                        color: Colors.fgBackground
                        font.family: Config.font
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                    }

                    Text {
                        text: view.stateText()
                        color: view.svc?.available === false ? Colors.error : Colors.fgSurfaceVariant
                        font.family: Config.font
                        font.pixelSize: 11
                    }
                }
            }

            Row {
                anchors {
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                }
                spacing: 4

                ActionIcon {
                    icon: "refresh"
                    onClicked: view.svc?.discover()
                }

                ActionIcon {
                    icon: "settings"
                    onClicked: view.openSettings("")
                }
            }
        }

        // Fehler / Rückmeldung
        Rectangle {
            width: parent.width
            height: bannerRow.implicitHeight + 16
            radius: 12
            visible: !!view.svc && (!view.svc.available || view.svc.lastError !== "" || view.svc.message !== "")
            color: view.svc && (!view.svc.available || view.svc.lastError !== "")
                   ? Colors.alpha(Colors.error, 0.12) : Colors.alpha(Colors.primary, 0.10)

            Row {
                id: bannerRow
                anchors {
                    left: parent.left
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                    margins: 12
                }
                spacing: 8

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: view.svc && (!view.svc.available || view.svc.lastError !== "")
                          ? "error" : "info"
                    color: view.svc && (!view.svc.available || view.svc.lastError !== "")
                           ? Colors.error : Colors.primary
                    font.family: "Material Symbols Outlined"
                    font.pixelSize: 16
                }

                Text {
                    width: parent.width - 24
                    text: view.svc && (!view.svc.available || view.svc.lastError !== "")
                          ? (view.svc.lastError || "KDE Connect ist nicht erreichbar")
                          : view.svc?.message ?? ""
                    color: view.svc && (!view.svc.available || view.svc.lastError !== "")
                           ? Colors.error : Colors.fgBackground
                    font.family: Config.font
                    font.pixelSize: 11
                    wrapMode: Text.Wrap
                }
            }
        }

        Item {
            width: parent.width
            height: 26

            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                Text {
                    text: "Geräte"
                    color: Colors.fgBackground
                    font.family: Config.font
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }

                Text {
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
                icon: "search"
                label: "Suchen"
                onClicked: view.svc?.discover()
            }
        }

        Column {
            width: parent.width
            spacing: 6

            Repeater {
                model: view.shown

                DeviceRow {
                    required property var modelData
                    width: body.width
                    device: modelData
                }
            }
        }

        // Leerzustand
        Rectangle {
            width: parent.width
            height: empty.implicitHeight + 28
            radius: 14
            visible: view.devices.length === 0
            color: Colors.alpha(Colors.fgSurface, 0.04)

            Column {
                id: empty
                anchors {
                    left: parent.left
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                    margins: 16
                }
                spacing: 4

                Text {
                    text: "phone_iphone"
                    color: Colors.primary
                    font.family: "Material Symbols Outlined"
                    font.pixelSize: 24
                    anchors.horizontalCenter: parent.horizontalCenter
                }

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: view.svc?.available ? "Noch kein Gerät gefunden" : "KDE Connect ist nicht erreichbar"
                    color: Colors.fgBackground
                    font.family: Config.font
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: view.svc?.available
                          ? "Auf dem Handy KDE Connect öffnen und „Gerät hinzufügen“ wählen."
                          : "Prüfe, ob kdeconnectd läuft und die App auf dem Handy im selben Netz ist."
                    color: Colors.fgSurfaceVariant
                    font.family: Config.font
                    font.pixelSize: 11
                    wrapMode: Text.Wrap
                }
            }
        }

        // Kopplungshinweis, sobald eine Anfrage offen ist
        Rectangle {
            width: parent.width
            height: requestText.implicitHeight + 22
            radius: 12
            visible: view.requests.length > 0
            color: Colors.alpha(Colors.primary, 0.10)

            Text {
                id: requestText
                anchors {
                    left: parent.left
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                    margins: 12
                }
                text: "Kopplungsanfrage: Vergleiche den Code auf dem Gerät und nimm hier an."
                color: Colors.fgBackground
                font.family: Config.font
                font.pixelSize: 11
                wrapMode: Text.Wrap
            }
        }

        Item {
            width: parent.width
            height: 30

            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                Chip {
                    visible: view.svc?.allowClipboard ?? true
                    icon: "content_copy"
                    label: "Clipboard"
                    onClicked: {
                        if (view.svc?.connectedDevice)
                            view.svc.sendClipboard(view.svc.connectedDevice.id);
                    }
                }

                Chip {
                    visible: view.svc?.allowPing ?? true
                    icon: "notifications_active"
                    label: "Ping"
                    onClicked: {
                        if (view.svc?.connectedDevice)
                            view.svc.ping(view.svc.connectedDevice.id);
                    }
                }
            }

            Chip {
                anchors {
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                }
                icon: "settings"
                label: "Einstellungen"
                onClicked: view.openSettings("")
            }
        }
    }
}
