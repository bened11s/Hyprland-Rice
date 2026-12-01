import QtQuick
import Quickshell
import Quickshell.Io

import qs.modules.launcher

// Dienst des Plugins `connect` (Manifest `main`). Laeuft, solange das Plugin
// an ist. In Phase 2 haelt er ausschliesslich Mock-Daten, damit die
// Oberflaeche in Notch, Schnelleinstellungen und Einstellungen vollstaendig
// bedienbar ist. Phase 3 ersetzt `mock` durch den Rust-Core: derselbe
// Zustand (devices, transfers, pairing, relay, clipboard, history) kommt
// dann aus state.json und die Methoden rufen `hypr-connect ctl …`.
//
// Wichtig fuer die UI: dieses Objekt ist die einzige Datenquelle. Die
// sichtbaren Komponenten kennen keinen Core und keine Dateien.
QtObject {
    id: root

    required property var plugin

    // Phase 3: false, sobald der Daemon den Zustand liefert
    readonly property bool mock: true

    readonly property bool active: root.plugin?.settings?.enabled ?? true
    readonly property string mode: root.plugin?.settings?.mode ?? "auto"
    readonly property bool filesOn: root.plugin?.settings?.files ?? true
    readonly property bool clipboardOn: root.plugin?.settings?.clipboard ?? true
    readonly property bool notificationsOn: root.plugin?.settings?.notifications ?? false
    readonly property bool mediaOn: root.plugin?.settings?.media ?? false
    readonly property string relayUrl: root.plugin?.settings?.relayUrl ?? ""

    // ---- Zustand -----------------------------------------------------------
    property var devices: [
        {
            id: "lap-7f3a", name: "ThinkPad X1", kind: "laptop", icon: "laptop_mac",
            connected: true, battery: 78, address: "192.168.1.42", lastSeen: "jetzt",
            permissions: { clipboard: true, files: true, notifications: false, media: false }
        },
        {
            id: "pix-91c2", name: "Pixel 9", kind: "phone", icon: "smartphone",
            connected: true, battery: 64, address: "192.168.1.57", lastSeen: "jetzt",
            permissions: { clipboard: true, files: true, notifications: false, media: true }
        },
        {
            id: "tab-2d10", name: "Galaxy Tab", kind: "tablet", icon: "tablet_mac",
            connected: false, battery: -1, address: "", lastSeen: "gestern",
            permissions: { clipboard: false, files: true, notifications: false, media: false }
        }
    ]
    property var transfers: [
        {
            id: "t-1", device: "ThinkPad X1", name: "Urlaub-Fotos.zip", direction: "send",
            done: 38, total: 100, bytesDone: 176160768, bytesTotal: 463470592,
            speed: "42,6 MB/s", state: "running"
        }
    ]
    property var history: [
        { name: "Notizen.md", device: "Pixel 9", direction: "recv", size: "12 KB", when: "heute, 09:14", ok: true },
        { name: "Wallpaper.png", device: "ThinkPad X1", direction: "send", size: "8,4 MB", when: "gestern, 18:02", ok: true },
        { name: "setup.log", device: "Pixel 9", direction: "recv", size: "—", when: "gestern, 11:40", ok: false }
    ]
    // { code, uri, created } – null = kein Pairing offen
    property var pairing: null
    property string qrSource: ""
    property string clipboardText: "https://quickshell.org/docs"
    property string clipboardFrom: "Pixel 9"
    property string clipboardAt: "vor 2 Minuten"
    property string error: ""

    readonly property int connectedCount: root.devices.filter(d => d.connected).length
    readonly property int deviceCount: root.devices.length
    readonly property bool transferring: root.transfers.some(t => t.state === "running")
    readonly property var runningTransfers: root.transfers.filter(t => t.state === "running")

    readonly property bool hasActivity: root.active && root.connectedCount > 0
    readonly property bool hasBadge: root.active
        && (root.connectedCount > 0 || root.transfers.length > 0 || root.error !== "")

    readonly property string stateLabel: {
        if (!root.active)
            return "Aus";
        if (root.error !== "")
            return "Verbindungsfehler";
        if (root.transferring)
            return root.runningTransfers.length === 1 ? "Überträgt 1 Datei"
                                                     : `Überträgt ${root.runningTransfers.length} Dateien`;
        if (root.connectedCount === 1)
            return "1 Gerät verbunden";
        if (root.connectedCount > 1)
            return `${root.connectedCount} Geräte verbunden`;
        return "Bereit";
    }

    readonly property string modeLabel: root.mode === "direct" ? "Direct"
                                     : root.mode === "relay" ? "Relay" : "Auto"
    readonly property string modeIcon: root.mode === "direct" ? "wifi_tethering"
                                     : root.mode === "relay" ? "cloud" : "auto_mode"

    function deviceById(id: string): var {
        return root.devices.find(d => d.id === id) ?? null;
    }

    // ---- Aktionen ----------------------------------------------------------
    function toggleMaster(): void {
        root.plugin.set("enabled", !root.active);
        if (root.active) {
            root.pairing = null;
            root.qrSource = "";
            root.transfers = [];
        }
    }

    function setMode(value: string): void {
        root.plugin.set("mode", value);
    }

    // Gemeinsamer Weg fuer die Schalter in Panel, Kacheln und Seite
    function setSetting(key: string, value): void {
        root.plugin.set(key, value);
    }

    function startPairing(): void {
        if (!root.active)
            return;
        const code = String(Math.floor(100000 + Math.random() * 900000));
        const id = Quickshell.env("HOSTNAME") || "linux";
        root.pairing = {
            code,
            created: Date.now(),
            uri: `hypr-connect://pair?v=1&id=${id}&pk=demo&h=192.168.1.10&p=47100&c=${code}`
        };
        root.qrSource = "";
        qrDirProc.running = true;
    }

    function cancelPairing(): void {
        root.pairing = null;
        root.qrSource = "";
    }

    function cancelTransfer(id: string): void {
        root.transfers = root.transfers.filter(t => t.id !== id);
    }

    function sendFile(deviceId: string): void {
        const d = root.deviceById(deviceId);
        if (!d || !d.connected || !root.filesOn)
            return;
        const n = root.transfers.length + 1;
        root.transfers = root.transfers.concat([{
            id: `t-${Date.now()}`,
            device: d.name,
            name: n === 1 ? "Screenshot.png" : `Datei ${n}.zip`,
            direction: "send",
            done: 0, total: 100,
            bytesDone: 0, bytesTotal: 2411724,
            speed: "—",
            state: "running"
        }]);
    }

    function syncClipboard(): void {
        if (!root.active || !root.clipboardOn)
            return;
        root.clipboardAt = "gerade eben";
        root.clipboardFrom = root.devices.find(d => d.connected)?.name ?? "Gerät";
    }

    function renameDevice(id: string, name: string): void {
        const trimmed = name.trim();
        if (trimmed === "")
            return;
        root.devices = root.devices.map(d => d.id === id ? Object.assign({}, d, { name: trimmed }) : d);
    }

    function forgetDevice(id: string): void {
        root.devices = root.devices.filter(d => d.id !== id);
    }

    function setPermission(id: string, key: string, on: bool): void {
        root.devices = root.devices.map(d => {
            if (d.id !== id)
                return d;
            const permissions = Object.assign({}, d.permissions);
            permissions[key] = on;
            return Object.assign({}, d, { permissions });
        });
    }

    function clearHistory(): void {
        root.history = [];
    }

    function openPanel(): void {
        LauncherState.showPluginView(LauncherState.focusedScreen(), "connect");
    }

    // ---- IPC:  qs -c dynamic-island ipc call plugins call connect <cmd> ----
    function ipc(cmd: string, arg: string): string {
        if (cmd === "toggle") {
            if (LauncherState.open && LauncherState.pluginView === "connect")
                LauncherState.close();
            else
                root.openPanel();
            return "ok";
        }
        if (cmd === "enable" || cmd === "disable") {
            root.plugin.set("enabled", cmd === "enable");
            return "ok";
        }
        if (cmd === "pair") {
            root.startPairing();
            root.openPanel();
            return root.pairing ? root.pairing.code : "aus";
        }
        if (cmd === "status") {
            return JSON.stringify({
                active: root.active, mock: root.mock, mode: root.mode,
                devices: root.deviceCount, connected: root.connectedCount,
                transfers: root.runningTransfers.length,
                relay: root.relayUrl, error: root.error
            });
        }
        return "unbekannt: toggle | enable | disable | pair | status";
    }

    // ---- QR-Code (Phase 2: qrencode; Phase 4 erzeugt ihn der Core) ---------
    readonly property string qrDir: Quickshell.env("HOME") + "/.cache/hypr-connect"
    readonly property string qrFile: root.qrDir + "/pairing.png"

    property Process qrDirProc: Process {
        command: ["mkdir", "-p", root.qrDir]

        onExited: function (code, status) {
            if (code !== 0 || root.pairing === null)
                return;
            qrProc.command = ["qrencode", "-t", "PNG", "-s", "6", "-m", "2",
                              "-o", root.qrFile, root.pairing.uri];
            qrProc.running = true;
        }
    }

    property Process qrProc: Process {
        onExited: function (code, status) {
            if (code === 0)
                root.qrSource = "file://" + root.qrFile + "?v=" + Date.now();
            else
                root.plugin.log("qrencode fehlgeschlagen: " + code);
        }
    }
}
