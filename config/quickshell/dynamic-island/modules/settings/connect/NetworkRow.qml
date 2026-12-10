pragma ComponentBehavior: Bound
import QtQuick

import qs
import qs.modules.services.network
import qs.modules.settings.system

// Ein WLAN oder Kabelanschluss aus dem Network-Dienst. `key` ist die SSID bzw.
// "dev:<geraet>" (wie Network.phaseOf); die Daten sucht sich die Zeile selbst,
// damit ein neuer Scan sie nicht neu baut (Passwort, aufgeklappte Details).
DeviceRow {
    id: row

    required property string key
    // Auf- bzw. zuklappen: den Stand haelt der Verwender, offen ist nur eine
    signal toggle()

    readonly property bool wired: row.key.startsWith("dev:")
    readonly property var dev: row.wired ? Network.wired.find(d => `dev:${d.device}` === row.key) ?? null : null
    readonly property var net: row.wired ? null : Network.networks.find(n => n.ssid === row.key) ?? null
    readonly property string phase: Network.phaseOf(row.key)
    readonly property bool saved: row.net?.saved ?? false
    readonly property bool secured: row.net?.secured ?? false
    readonly property bool reachable: row.wired ? row.dev?.available ?? false : row.net?.inRange ?? false
    // Ohne Nachfrage nach dem Passwort verbindbar
    readonly property bool ready: row.reachable && (row.wired || row.saved || !row.secured)

    function connectNow(): void {
        if (row.wired)
            Network.connectWired(row.dev);
        else
            Network.connect(row.net, "");
    }

    icon: row.wired ? "lan" : row.phase === "connect" ? WifiStatus.icon : row.net ? Network.signalIcon(row.net) : "wifi"
    title: !row.wired ? row.key : row.active && row.dev.connection !== "" ? row.dev.connection : "LAN"
    subtitle: {
        const phase = Network.phaseText(row.key);
        if (phase !== "")
            return phase;
        if (row.wired)
            return row.dev ? Network.wiredStateText(row.dev) : "";
        if (!row.net)
            return "";
        const parts = [row.active ? I18n.tr("Verbunden") : row.saved ? I18n.tr("Gespeichert")
                     : row.secured ? I18n.tr("Gesichert") : I18n.tr("Offen")];
        parts.push(row.reachable ? `${row.net.signal} %` : I18n.tr("nicht in Reichweite"));
        if (!row.tile) {
            parts.push(row.net.band, row.net.security);
            if (row.net.duplicate)
                parts.push(I18n.tr("%1 Profile").arg(row.net.profiles.length));
        }
        return parts.filter(p => p !== "").join(" · ");
    }
    active: row.wired ? row.dev?.connected ?? false : row.net?.active ?? false
    busy: ["connect", "disconnect", "forget"].includes(row.phase) || (row.dev?.connecting ?? false)
    failed: row.phase === "failed"
    dim: !row.reachable
    action: row.active ? I18n.tr("Trennen") : !row.tile && row.ready ? I18n.tr("Verbinden") : ""
    expandable: !row.tile && (row.wired ? row.active : row.saved || row.secured)

    onTapped: {
        if (row.expandable)
            row.toggle();
        else if (row.busy || row.active)
            return;
        else if (row.ready)
            row.connectNow();
        else if (row.reachable)
            row.toggle();   // Schnelleinstellungen: nach dem Passwort fragen
    }
    onActionTapped: {
        if (!row.active)
            row.connectNow();
        else if (row.wired)
            Network.disconnectWired(row.dev);
        else
            Network.disconnect(row.net);
    }
    // Gespeichertes Passwort passt nicht mehr: gleich neu fragen
    onFailedChanged: if (row.failed && row.tile && row.visible && row.secured && !row.active && !row.expanded) row.toggle()

    body: row.tile ? passwordBody : detailBody

    Component {
        id: passwordBody

        PasswordLine {
            autoFocus: true
            onSubmitted: password => {
                Network.connect(row.net, password);
                row.toggle();
            }
            onEscaped: row.toggle()
        }
    }

    Component {
        id: detailBody

        Column {
            id: details

            readonly property var info: row.active ? Network.details[row.wired ? row.dev.device : Network.wifiDevice] ?? null : null

            bottomPadding: 10

            Repeater {
                model: details.info ? [
                    [I18n.tr("IP-Adresse"), details.info.ip4.join(", ")],
                    ["IPv6", details.info.ip6[0] ?? ""],
                    [I18n.tr("Router"), details.info.gateway],
                    ["DNS", details.info.dns.join(", ")],
                    [I18n.tr("Geschwindigkeit"), details.info.speed],
                    [I18n.tr("MAC-Adresse"), details.info.mac]
                ].filter(l => l[1] !== "") : []

                InfoLine {
                    required property var modelData
                    required property int index

                    height: 34
                    label: modelData[0]
                    value: modelData[1]
                    last: true
                }
            }

            SwitchLine {
                visible: row.saved
                label: I18n.tr("Automatisch verbinden")
                checked: row.net ? Network.autoConnects(row.net) : false
                onToggled: Network.setAutoConnect(row.net, !checked)
            }

            PasswordLine {
                visible: row.secured && row.reachable
                placeholder: row.saved ? I18n.tr("Neues Passwort") : I18n.tr("Passwort")
                autoFocus: !row.saved
                onSubmitted: password => Network.connect(row.net, password)
            }

            Row {
                visible: row.saved
                x: 14
                topPadding: 6
                spacing: 8

                ConfirmButton {
                    text: I18n.tr("Vergessen")
                    question: I18n.tr("Wirklich vergessen?")
                    onConfirmed: Network.forget(row.net)
                }

                TextButton {
                    visible: (row.net?.duplicate ?? false) && row.net.stale.length > 0
                    label: I18n.tr("%1 doppeltes Profil entfernen").arg(row.net?.stale.length ?? 0)
                    onClicked: Network.dropStale(row.net)
                }
            }
        }
    }
}
