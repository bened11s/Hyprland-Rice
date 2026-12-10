pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

import qs.modules.services.core

import qs

// WLAN-Dienst auf nmcli-Basis: sichtbare Netze, gespeicherte Profile,
// Verbinden/Trennen/Vergessen.
//
// Zwei Dinge sind bewusst so gebaut, damit keine doppelten Netze entstehen:
//
//  1. Ein Netz erscheint EINMAL. Ein Accesspoint pro Band/Repeater bringt
//     denselben SSID mehrfach in die Scan-Liste (hier z.B. "Gastwlan" mit 79%
//     und 42%) – zusammengefasst wird auf den staerksten.
//  2. Verbunden wird ueber das gespeicherte Profil (`connection up uuid`),
//     nicht ueber `device wifi connect <ssid>`. Letzteres legt ein NEUES
//     Profil an, wenn es das vorhandene nicht wiederverwenden kann – so
//     entsteht "WLAN2 1" neben "WLAN2", ohne brauchbares Passwort, und der
//     NetworkManager nimmt beim naechsten Mal das falsche.
//
// Profile, die nie zu einer Verbindung gefuehrt haben (`timestamp 0`), sind
// genau dieser Muell; die Oberflaeche zeigt sie an und raeumt sie nach einem
// gescheiterten Versuch selbst weg.
//
// Benutzung:  import qs.modules.services.network
Singleton {
    id: root

    // [{ ssid, signal, security, secured, band, active, inRange,
    //    profiles: [{ uuid, name, timestamp, autoconnect }], saved, duplicate, stale }]
    property var networks: []
    // Kabelanschluesse: [{ device, state, connection, ip,
    //                      connected, connecting, available }]
    property var wired: []
    property bool radioOn: true
    property bool loaded: false
    // Verbundenes WLAN-Geraet ("wlp9s0"), leer ohne
    property string wifiDevice: ""

    // Adressen und Tempo je Geraet fuer die Netzwerk-Seite der Einstellungen:
    // { wlp9s0: { mac, speed, gateway, ip4: [], ip6: [], dns: [] } }. Wird nur
    // mitgelesen, solange jemand detailDemand anfordert.
    property var details: ({})
    readonly property Demand detailDemand: Demand {}

    // Laeuft gerade ein nmcli-Kommando, und was hat es zuletzt gemeldet
    property bool busy: false
    property string status: ""

    // Die Oberflaeche schaltet das ein, solange sie offen ist – nur dann wird
    // regelmaessig nachgesehen.
    // (per DemandRequest – WifiPanel gibt es je Monitor und Einbauort)
    readonly property Demand demand: Demand {}
    readonly property bool watching: root.demand.active

    readonly property var activeNetwork: root.networks.find(n => n.active) ?? null

    // ---- Rueckmeldung je Zeile ----
    // Woran gerade gearbeitet wird, damit die Zeile selbst zeigt, dass etwas
    // passiert (`connection up` blockiert bis zur fertigen Verbindung, gern
    // mehrere Sekunden). Ziel ist die SSID bzw. "dev:<geraet>" fuer LAN,
    // Art "connect" | "disconnect" | "forget" | "password" | "cleanup".
    property string pendingTarget: ""
    property string pendingKind: ""
    // Kurz nach dem Ende: gelungen (Haken) oder gescheitert (rot + Wackeln)
    property string doneTarget: ""
    property string doneKind: ""
    property string failedTarget: ""
    // Zaehlt hoch, damit dieselbe Zeile auch zweimal hintereinander wackelt
    property int failCount: 0

    // WLAN-Verbindungsaufbau aus dieser Oberflaeche (fuer Leiste und Kachel)
    readonly property string connectingSsid: root.pendingKind === "connect"
        && !root.pendingTarget.startsWith("dev:") ? root.pendingTarget : ""

    // ---- Auftragsliste ----
    // nmcli-Aufrufe laufen nacheinander. Eigene Liste statt `sh -c "a && b"`,
    // damit Passwoerter nicht durch eine Shell-Zeile muessen (Anfuehrungs-
    // zeichen, $, ` ...).
    property var queue: []

    function run(cmd: var, note: string, target: string, kind: string, env: var): void {
        root.queue = root.queue.concat([{ cmd, note, target, kind, env: env ?? ({}) }]);
        root.pump();
    }

    function pump(): void {
        if (root.busy || root.queue.length === 0)
            return;

        const job = root.queue[0];
        root.queue = root.queue.slice(1);
        // Das Aufraeumen nach einem Fehlversuch laesst dessen Meldung stehen
        if (job.kind !== "cleanup")
            root.status = job.note;
        root.pendingTarget = job.target ?? "";
        // Passwort setzen gehoert schon zum Verbinden – die Zeile soll nicht
        // zwischen zwei Zustaenden springen
        root.pendingKind = job.kind === "password" ? "connect" : (job.kind ?? "");
        root.busy = true;
        action.command = job.cmd;
        action.environment = job.env;
        action.running = true;
    }

    // Laeuft gerade eine Funk-Suche nach neuen Netzen
    readonly property bool scanning: rescanProc.running

    // ---- Abfragen ----
    // Zweistufig: `--rescan yes` blockiert ~6 s, bevor nmcli ueberhaupt etwas
    // liefert. Deshalb zuerst SOFORT die zwischengespeicherte Liste (~60 ms),
    // und die Suche nach neuen Netzen laeuft daneben in rescanProc; ist sie
    // fertig, wird einmal nachgelesen.
    function refresh(rescan: bool): void {
        scan.rescan = "no";
        if (scan.running)
            scan.pending = true;
        else
            scan.running = true;

        if (rescan && !rescanProc.running) {
            rescanProc.running = true;
        }
    }

    // Wie refresh(false), aber nur wenn die Liste aelter als `maxAge` ms ist.
    // Fuers Vorladen beim Oeffnen der Steuerung: wer sie schnell hinterein-
    // ander auf- und zumacht, startet nicht jedes Mal den nmcli-Lauf (~70 ms CPU).
    property real lastScan: 0

    function refreshIfStale(maxAge: int): void {
        if (Date.now() - root.lastScan > maxAge)
            root.refresh(false);
    }

    // ---- Aktionen ----
    function setRadio(on: bool): void {
        root.run(["nmcli", "radio", "wifi", on ? "on" : "off"],
                 on ? I18n.tr("WLAN wird eingeschaltet…") : I18n.tr("WLAN wird ausgeschaltet…"), "", "radio");
    }

    // Passwort ohne Prozessliste: nmcli liest es aus stdin; in argv steht es
    // nie, `ps` zeigt es also nicht. Die Umgebung eines Prozesses ist nur fuer
    // dieselbe UID lesbar.
    function pskEdit(selector: string, value: string): var {
        return ["sh", "-c",
            'printf "set 802-11-wireless-security.key-mgmt wpa-psk\\nset 802-11-wireless-security.psk %s\\nsave\\nquit\\n" "$PSK" | nmcli connection edit ' + selector + ' "$1" >/dev/null',
            "nmcli-psk", value];
    }

    // Neues WLAN mit Passwort. `device wifi connect` kennt kein passwd-file
    // (nur `connection up`), deshalb: Profil ohne Secret anlegen, PSK per
    // stdin in den Editor schreiben, dann aktivieren.
    function pskConnect(ssid: string): var {
        return ["sh", "-c",
            'nmcli connection add type wifi con-name "$1" ssid "$1" >/dev/null || exit 1; '
            + 'u=$(nmcli -g connection.uuid connection show "$1") || exit 1; '
            + 'printf "set 802-11-wireless-security.key-mgmt wpa-psk\\nset 802-11-wireless-security.psk %s\\nsave\\nquit\\n" "$PSK" | nmcli connection edit uuid "$u" >/dev/null || { nmcli connection delete uuid "$u" >/dev/null; exit 1; }; '
            + 'nmcli connection up uuid "$u"',
            "nmcli-psk", ssid];
    }

    // Verbinden. Gibt es ein Profil, wird DAS genommen – auch wenn ein
    // Passwort mitkommt (dann vorher gesetzt). Nur fuer ein voellig
    // unbekanntes Netz darf nmcli selbst ein Profil anlegen.
    function connect(net: var, password: string): void {
        if (!net)
            return;

        // Doppelklick waehrend des Verbindens stellt nicht nochmal an
        if (root.pendingTarget === net.ssid && root.pendingKind === "connect")
            return;

        const profile = root.bestProfile(net);
        const note = I18n.tr("Verbinde mit %1…").arg(net.ssid);
        // Zeilenumbrueche koennten aus dem nmcli-Editor ausbrechen
        const psk = (password ?? "").replace(/[\r\n]/g, "");

        if (profile && psk) {
            root.run(root.pskEdit("uuid", profile.uuid), I18n.tr("Passwort für %1 wird gesetzt…").arg(net.ssid),
                     net.ssid, "password", { PSK: psk });
            root.run(["nmcli", "connection", "up", "uuid", profile.uuid], note, net.ssid, "connect");
        } else if (profile) {
            root.run(["nmcli", "connection", "up", "uuid", profile.uuid], note, net.ssid, "connect");
        } else if (psk) {
            // Neues Netz: nmcli legt das Profil an. Scheitert es, raeumen wir
            // den dabei entstandenen Rest gleich wieder weg (siehe cleanupSsid).
            scan.cleanupSsid = net.ssid;
            root.run(root.pskConnect(net.ssid), note, net.ssid, "connect", { PSK: psk });
        } else {
            scan.cleanupSsid = net.ssid;
            root.run(["nmcli", "device", "wifi", "connect", net.ssid], note, net.ssid, "connect");
        }
    }

    function disconnect(net: var): void {
        const profile = root.bestProfile(net);
        if (profile)
            root.run(["nmcli", "connection", "down", "uuid", profile.uuid], I18n.tr("Trenne %1…").arg(net.ssid),
                     net.ssid, "disconnect");
    }

    function forget(net: var): void {
        if (!net || net.profiles.length === 0)
            return;
        // Alle Profile des Netzes, sonst bleibt ein Rest liegen und verbindet
        // beim naechsten Mal von selbst wieder
        for (const profile of net.profiles)
            root.run(["nmcli", "connection", "delete", "uuid", profile.uuid],
                     I18n.tr("%1 wird vergessen…").arg(net.ssid), net.ssid, "forget");
    }

    // Netz, das seinen Namen nicht sendet – taucht in der Liste nie auf
    function connectHidden(ssid: string, password: string): void {
        scan.cleanupSsid = ssid;
        root.run(["nmcli", "device", "wifi", "connect", ssid].concat(password !== "" ? ["password", password] : [], ["hidden", "yes"]),
                 I18n.tr("Verbinde mit %1…").arg(ssid), ssid, "connect");
    }

    function autoConnects(net: var): bool {
        return net.profiles.some(p => p.autoconnect);
    }

    // Ohne Ziel: geht sofort, die Zeile soll nicht „Verbunden“ aufblitzen
    function setAutoConnect(net: var, on: bool): void {
        for (const profile of net.profiles)
            root.run(["nmcli", "connection", "modify", "uuid", profile.uuid, "connection.autoconnect", on ? "yes" : "no"],
                     "", "", "modify");
    }

    // LAN laeuft ueber das Geraet, nicht ueber ein Profil: `device connect`
    // nimmt das passende Profil selbst (oder legt per DHCP eins an).
    // `device disconnect` sperrt das automatische Verbinden, bis man wieder
    // verbindet – gewollt, sonst waere Trennen nach Sekunden zurueckgenommen.
    function connectWired(dev: var): void {
        root.run(["nmcli", "device", "connect", dev.device], I18n.tr("Verbinde %1…").arg(dev.device),
                 `dev:${dev.device}`, "connect");
    }

    function disconnectWired(dev: var): void {
        root.run(["nmcli", "device", "disconnect", dev.device], I18n.tr("Trenne %1…").arg(dev.device),
                 `dev:${dev.device}`, "disconnect");
    }

    // Zustand einer Zeile fuer die Oberflaeche: "connect" | "disconnect" |
    // "forget" (laeuft), "done" (eben gelungen), "failed" oder ""
    function phaseOf(target: string): string {
        if (target === "")
            return "";
        // Aufraeumen nach einem Fehlversuch laeuft still – sonst wuerde es
        // das "Fehlgeschlagen" der Zeile gleich wieder ueberdecken
        if (root.pendingTarget === target && root.pendingKind !== "cleanup")
            return root.pendingKind;
        if (root.failedTarget === target)
            return "failed";
        if (root.doneTarget === target)
            return "done";
        return "";
    }

    // Dasselbe als Text, "" ohne laufenden oder eben beendeten Vorgang
    function phaseText(target: string): string {
        switch (root.phaseOf(target)) {
        case "connect":
            return I18n.tr("Verbinde…");
        case "disconnect":
            return I18n.tr("Trenne…");
        case "forget":
            return I18n.tr("Wird vergessen…");
        case "failed":
            return I18n.tr("Fehlgeschlagen");
        case "done":
            return root.doneKind === "connect" ? I18n.tr("Verbunden") : root.doneKind === "disconnect" ? I18n.tr("Getrennt") : "";
        default:
            return "";
        }
    }

    function wiredStateText(dev: var): string {
        if (dev.connected)
            return I18n.tr("Verbunden");
        if (dev.connecting)
            return I18n.tr("Verbinde…");
        if (dev.state === "unavailable")
            return I18n.tr("Kein Kabel");
        return I18n.tr("Getrennt");
    }

    // Die Profile wegwerfen, die nie zu einer Verbindung gefuehrt haben – und
    // das benutzte behalten.
    function dropStale(net: var): void {
        for (const profile of net.stale)
            root.run(["nmcli", "connection", "delete", "uuid", profile.uuid],
                     I18n.tr("Doppeltes Profil \"%1\" wird entfernt…").arg(profile.name), net.ssid, "cleanup");
    }

    // Das Profil, ueber das verbunden werden soll: das zuletzt benutzte.
    function bestProfile(net: var): var {
        if (!net || net.profiles.length === 0)
            return null;
        return net.profiles.reduce((a, b) => b.timestamp > a.timestamp ? b : a);
    }

    function signalIcon(net: var): string {
        if (!net.inRange)
            return "wifi_off";
        if (net.signal >= 70)
            return "wifi";
        if (net.signal >= 45)
            return "network_wifi_3_bar";
        if (net.signal >= 25)
            return "network_wifi_2_bar";
        return "network_wifi_1_bar";
    }

    function bandOf(mhz: int): string {
        return mhz >= 5925 ? "6 GHz" : mhz >= 5000 ? "5 GHz" : mhz > 0 ? "2.4 GHz" : "";
    }

    // nmcli -t trennt mit ':' und maskiert echte Doppelpunkte als '\:'
    function splitTerse(line: string): var {
        const out = [];
        let cur = "";
        for (let i = 0; i < line.length; i++) {
            const c = line[i];
            if (c === "\\" && i + 1 < line.length)
                cur += line[++i];
            else if (c === ":") {
                out.push(cur);
                cur = "";
            } else
                cur += c;
        }
        out.push(cur);
        return out;
    }


    Process {
        id: action

        stderr: StdioCollector {}

        onExited: (code, status) => {
            root.busy = false;
            const target = root.pendingTarget;
            const kind = root.pendingKind;
            root.pendingTarget = "";
            root.pendingKind = "";

            if (code === 0) {
                if (kind !== "cleanup")
                    root.status = "";
                // Erst nach dem letzten Schritt (Passwort setzen -> verbinden)
                // ist die Zeile fertig
                if (root.queue.length === 0 && target !== "" && kind !== "cleanup") {
                    root.failedTarget = "";
                    root.doneTarget = target;
                    root.doneKind = kind;
                    doneFlash.restart();
                }
            } else {
                // nmcli schreibt "Error: ..." nach stderr
                const msg = action.stderr.text.trim().split("\n").pop();
                root.status = msg !== "" ? msg : I18n.tr("Fehlgeschlagen (Code %1)").arg(code);
                // Gescheitert: die restlichen Schritte bauen darauf auf
                root.queue = [];
                if (target !== "") {
                    root.doneTarget = "";
                    root.failedTarget = target;
                    root.failCount++;
                    failFlash.restart();
                    // Neu lesen baut die Zeilen der Liste neu auf – erst
                    // nachdem die Zeile fertig gewackelt hat
                    failRefresh.restart();
                    return;
                }
            }

            root.refresh(false);
            root.pump();
        }
    }

    Timer {
        id: failRefresh

        interval: 400
        onTriggered: root.refresh(false)
    }

    Timer {
        id: doneFlash

        interval: 2200
        onTriggered: root.doneTarget = ""
    }

    Timer {
        id: failFlash

        interval: 4000
        onTriggered: root.failedTarget = ""
    }

    // Funk-Suche, die erst endet, wenn die Suche fertig ist (~6–8 s), dann
    // genau einmal nachlesen. Frueher: `wifi rescan` (kehrt sofort zurueck)
    // + blindes Nachlesen nach 2,5/5 s – beides vor dem Ende der Suche, neue
    // Netze kamen erst mit dem naechsten 5-s-Takt.
    Process {
        id: rescanProc

        command: ["nmcli", "-t", "-f", "SSID", "device", "wifi", "list", "--rescan", "yes"]
        onExited: root.refresh(false)
    }

    Process {
        id: scan

        // Kam waehrend eines Laufs eine weitere Anfrage, danach nochmal
        property bool pending: false
        property string rescan: "no"
        // Nach einem gescheiterten Versuch: die neu entstandenen, nie
        // benutzten Profile dieses Netzes wieder loswerden
        property string cleanupSsid: ""

        command: ["sh", "-c",
            'export LC_ALL=C;'
            + ' echo "RADIO $(nmcli -t radio wifi)";'
            + ' nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY,FREQ device wifi list --rescan ' + scan.rescan + ' | sed "s/^/AP /";'
            + ' nmcli -t -g UUID,TYPE connection show | while IFS=: read -r uuid type; do'
            + '   [ "$type" = "802-11-wireless" ] || continue;'
            + '   printf "PROFILE %s\t%s\n" "$uuid"'
            + '     "$(nmcli -t -g connection.id,802-11-wireless.ssid,connection.timestamp,connection.autoconnect connection show "$uuid" | tr "\\n" "\t")";'
            + ' done;'
            + ' nmcli -t -f DEVICE,TYPE,STATE,CONNECTION device | sed "s/^/DEV /";'
            + ' nmcli -t -f DEVICE,TYPE,STATE device | while IFS=: read -r dev type state; do'
            + '   [ "$type" = "ethernet" ] && [ "$state" = "connected" ] &&'
            + '     echo "IP $dev $(nmcli -t -g IP4.ADDRESS device show "$dev" | head -n1)";'
            + ' done']

        stdout: StdioCollector {
            onStreamFinished: {
                const byName = {};      // SSID -> Eintrag
                const profiles = [];
                const wired = [];
                let wifiDevice = "";
                const ips = {};         // Geraet -> IPv4 (mit /Praefix)

                for (const line of text.split("\n")) {
                    if (line.startsWith("RADIO ")) {
                        root.radioOn = line.slice(6).trim() === "enabled";
                    } else if (line.startsWith("AP ")) {
                        const f = root.splitTerse(line.slice(3));
                        const ssid = f[1] ?? "";
                        if (ssid === "")
                            continue;   // versteckte Netze

                        const entry = {
                            ssid,
                            signal: parseInt(f[2] ?? "0") || 0,
                            security: (f[3] ?? "").trim(),
                            band: root.bandOf(parseInt(f[4] ?? "0") || 0),
                            active: (f[0] ?? "").trim() === "*",
                            inRange: true
                        };

                        // Derselbe SSID kommt pro Band/Repeater mehrfach –
                        // der staerkste gewinnt, verbunden schlaegt alles
                        const seen = byName[ssid];
                        if (!seen || entry.active || (!seen.active && entry.signal > seen.signal))
                            byName[ssid] = Object.assign(seen ?? {}, entry);
                    } else if (line.startsWith("PROFILE ")) {
                        const f = line.slice(8).split("\t");
                        if (f.length < 4)
                            continue;
                        profiles.push({
                            uuid: f[0],
                            name: f[1],
                            ssid: f[2],
                            timestamp: parseInt(f[3]) || 0,
                            autoconnect: f[4] === "yes"
                        });
                    } else if (line.startsWith("DEV ")) {
                        const f = root.splitTerse(line.slice(4));
                        if (f[1] === "wifi" && f[2] === "connected")
                            wifiDevice = f[0];
                        if (f[1] !== "ethernet" || f[2] === "unmanaged")  // z. B. vboxnet0
                            continue;
                        const state = f[2] ?? "";
                        // `veth*` sind Docker-Container-Interfaces (unmanaged),
                        // Karten ohne Kabel sind `unavailable`. Beides fuellt
                        // die Karte, bis die WLAN-Liste keinen Platz mehr hat
                        // (WifiPanel zieht die LAN-Hoehe von listHeight ab).
                        if (state === "unmanaged" || state === "unavailable")
                            continue;
                        wired.push({
                            device: f[0],
                            state,
                            connection: f[3] ?? "",
                            connected: state === "connected",
                            connecting: state.startsWith("connecting"),
                            available: state !== "unavailable"
                        });
                    } else if (line.startsWith("IP ")) {
                        const f = line.slice(3).split(" ");
                        ips[f[0]] = f[1] ?? "";
                    }
                }

                for (const dev of wired)
                    dev.ip = (ips[dev.device] ?? "").split("/")[0];
                root.wired = wired;
                root.wifiDevice = wifiDevice;

                // Gespeicherte Netze ausserhalb der Reichweite trotzdem
                // zeigen – sonst kann man sie weder aendern noch loeschen
                for (const p of profiles)
                    if (p.ssid !== "" && !byName[p.ssid])
                        byName[p.ssid] = {
                            ssid: p.ssid,
                            signal: 0,
                            security: "",
                            band: "",
                            active: false,
                            inRange: false
                        };

                const list = [];
                for (const ssid in byName) {
                    const net = byName[ssid];
                    const own = profiles.filter(p => p.ssid === ssid);

                    net.profiles = own;
                    net.saved = own.length > 0;
                    net.duplicate = own.length > 1;
                    net.stale = own.filter(p => p.timestamp === 0);
                    net.secured = net.security !== "";
                    list.push(net);
                }

                list.sort((a, b) => (b.active ? 1 : 0) - (a.active ? 1 : 0)
                    || (b.saved ? 1 : 0) - (a.saved ? 1 : 0)
                    || b.signal - a.signal
                    || a.ssid.localeCompare(b.ssid));

                root.networks = list;
                root.loaded = true;
                root.lastScan = Date.now();

                if (root.detailDemand.active)
                    detailProc.running = true;

                if (scan.pending) {
                    scan.pending = false;
                    Qt.callLater(() => scan.running = true);
                }

                // Aufraeumen nach einem Fehlversuch (siehe connect)
                if (scan.cleanupSsid !== "") {
                    const net = list.find(n => n.ssid === scan.cleanupSsid);
                    scan.cleanupSsid = "";
                    if (net && net.stale.length > 0 && !net.active) {
                        root.dropStale(net);
                        root.status += I18n.tr(" · unbrauchbares Profil entfernt");
                    }
                }
            }
        }
    }

    // Mehrzeilig je Geraet, ohne Maskierung (-e no): Schluessel bis zum ersten ':'
    Process {
        id: detailProc

        command: ["sh", "-c", "LC_ALL=C exec nmcli -t -e no -f GENERAL.DEVICE,GENERAL.HWADDR,CAPABILITIES.SPEED,IP4,IP6 device show"]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = {};
                let dev = null;
                for (const line of text.split("\n")) {
                    const i = line.indexOf(":");
                    const key = line.slice(0, i).replace(/\[\d+\]$/, "");
                    const value = line.slice(i + 1);
                    if (key === "GENERAL.DEVICE")
                        dev = out[value] = { mac: "", speed: "", gateway: "", ip4: [], ip6: [], dns: [] };
                    if (!dev || value === "")
                        continue;
                    if (key === "GENERAL.HWADDR")
                        dev.mac = value;
                    else if (key === "CAPABILITIES.SPEED" && value !== "unknown")
                        dev.speed = value.replace("Mb/s", "Mbit/s");
                    else if (key === "IP4.GATEWAY")
                        dev.gateway = value;
                    else if (key === "IP4.ADDRESS")
                        dev.ip4.push(value.split("/")[0]);
                    else if (key === "IP6.ADDRESS" && !value.startsWith("fe80"))
                        dev.ip6.push(value.split("/")[0]);
                    else if (key === "IP4.DNS" || key === "IP6.DNS")
                        dev.dns.push(value);
                }
                root.details = out;
            }
        }
    }

    // Nur nachsehen, solange jemand hinschaut
    Timer {
        interval: 5000
        running: root.watching
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!root.busy)
            root.refresh(false)
    }
}
