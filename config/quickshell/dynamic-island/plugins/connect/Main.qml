import QtQuick
import Quickshell
import Quickshell.Io

import qs.modules.launcher
import qs.modules.services.config

// Dienst des Plugins `connect`. Die Oberflaeche kennt nur dieses Objekt; die
// Daten kommen aus dem Rust-Core (`hypr-connectd`), der `state.json` atomar
// schreibt. Aktionen laufen als kurze `hypr-connect ctl …`-Prozesse.
// Kein Polling: FileView/watchChanges liest nur, wenn der Daemon schreibt.
QtObject {
    id: root

    required property var plugin

    // ---- Zustand aus dem Core ---------------------------------------------
    property bool mock: false
    property var devices: []
    property var transfers: []
    property var history: []
    property var pairing: null
    property string qrSource: ""
    property string clipboardText: ""
    property string clipboardFrom: ""
    property string clipboardAt: ""
    property string coreError: ""
    property bool coreSeen: false

    // Lokale Hinweise (z. B. Funktion noch nicht im Core) ueberlagern den
    // Core-Fehler, bis die naechste Aktion ihn loescht.
    property string localError: ""
    readonly property string error: root.localError !== "" ? root.localError : root.coreError

    readonly property bool active: root.plugin?.settings?.enabled ?? true
    readonly property string mode: root.plugin?.settings?.mode ?? "auto"
    readonly property bool filesOn: root.plugin?.settings?.files ?? true
    readonly property bool clipboardOn: root.plugin?.settings?.clipboard ?? true
    readonly property bool notificationsOn: root.plugin?.settings?.notifications ?? false
    readonly property bool mediaOn: root.plugin?.settings?.media ?? false
    readonly property string relayUrl: root.plugin?.settings?.relayUrl ?? ""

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
            return root.localError !== "" ? "Hinweis" : "Verbindungsfehler";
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

    // ---- Core-Pfade und Prozesse ------------------------------------------
    readonly property string stateHome: {
        const xdg = Quickshell.env("XDG_STATE_HOME");
        return (xdg && xdg !== "") ? xdg : Quickshell.env("HOME") + "/.local/state";
    }
    readonly property string statePath: root.stateHome + "/hypr-connect/state.json"
    readonly property string coreBin: Quickshell.env("HOME") + "/.config/dynamic-island/bin/hypr-connect"

    property FileView stateView: FileView {
        id: stateFile

        path: root.statePath
        watchChanges: true
        blockLoading: true
        printErrors: false
        onLoaded: root.applyState(stateFile.text())
        onLoadFailed: root.coreSeen = true
        onFileChanged: reload()
    }

    // Start ist synchron im CLI (wartet auf den Socket). Erst danach werden
    // Modus und Funktionen uebertragen, damit nichts ins Leere laeuft.
    property Process startProc: Process {
        command: [root.coreBin, "ctl", "start"]

        onExited: function (code, status) {
            if (code !== 0) {
                root.plugin?.log("HYPR Connect: Core-Start fehlgeschlagen (" + code + ")");
                root.localError = "Core konnte nicht gestartet werden";
                return;
            }
            root.syncCore();
        }
    }

    Component.onCompleted: {
        if (root.active) {
            root.startProc.running = true;
        } else {
            Quickshell.execDetached([root.coreBin, "ctl", "stop"]);
        }
    }

    // Das automatisch gerenderte Plugin-Einstellungsfenster kann Modus,
    // Relay und Funktionen direkt aendern.
    property Connections settingsWatcher: Connections {
        target: root.plugin

        function onSettingsChanged(): void {
            if (root.active)
                root.syncCore();
        }
    }

    function applyState(raw: string): void {
        if (!raw || raw.trim() === "")
            return;
        let data;
        try {
            data = JSON.parse(raw);
        } catch (error) {
            root.coreError = "Zustandsdatei ist unlesbar";
            return;
        }

        root.coreSeen = true;
        root.mock = data.mock === true;
        root.coreError = data.error ?? "";
        root.devices = data.devices ?? [];
        root.transfers = (data.transfers ?? []).map(transfer => Object.assign({}, transfer, {
            state: "running",
            bytesDone: transfer.bytes ?? 0,
            bytesTotal: transfer.total ?? 0,
            total: 100
        }));
        root.history = data.history ?? [];

        const nextPairing = data.pairing ?? null;
        if ((root.pairing?.uri ?? "") !== (nextPairing?.uri ?? ""))
            root.pairing = nextPairing;

        const clipboard = data.clipboard ?? {};
        root.clipboardText = clipboard.text ?? "";
        root.clipboardFrom = clipboard.from ?? "";
        root.clipboardAt = clipboard.at ?? "";
    }

    function deviceById(id: string): var {
        return root.devices.find(d => d.id === id) ?? null;
    }

    // ---- Aktionen ----------------------------------------------------------
    function toggleMaster(): void {
        root.localError = "";
        const next = !root.active;
        root.plugin.set("enabled", next);
        if (next) {
            root.startProc.running = true;
        } else {
            root.pairing = null;
            root.qrSource = "";
            root.transfers = [];
            Quickshell.execDetached([root.coreBin, "ctl", "stop"]);
        }
    }

    function setMode(value: string): void {
        root.plugin.set("mode", value);
        Quickshell.execDetached([root.coreBin, "ctl", "set-mode", value]);
    }

    // Gemeinsamer Weg fuer die Schalter in Panel, Kacheln und Seite.
    function setSetting(key: string, value): void {
        root.plugin.set(key, value);
        if (key === "relayUrl") {
            Quickshell.execDetached([root.coreBin, "ctl", "set-relay", String(value)]);
        } else if (key === "files" || key === "clipboard"
                   || key === "notifications" || key === "media") {
            Quickshell.execDetached([root.coreBin, "ctl", "set-feature", key, value ? "on" : "off"]);
        }
    }

    // Uebertraegt die QML-Einstellungen nach einem Core-Start.
    function syncCore(): void {
        Quickshell.execDetached([root.coreBin, "ctl", "set-mode", root.mode]);
        Quickshell.execDetached([root.coreBin, "ctl", "set-relay", root.relayUrl]);
        Quickshell.execDetached([root.coreBin, "ctl", "set-feature", "files", root.filesOn ? "on" : "off"]);
        Quickshell.execDetached([root.coreBin, "ctl", "set-feature", "clipboard", root.clipboardOn ? "on" : "off"]);
        Quickshell.execDetached([root.coreBin, "ctl", "set-feature", "notifications", root.notificationsOn ? "on" : "off"]);
        Quickshell.execDetached([root.coreBin, "ctl", "set-feature", "media", root.mediaOn ? "on" : "off"]);
    }

    function startPairing(): void {
        if (!root.active)
            return;
        root.localError = "";
        Quickshell.execDetached([root.coreBin, "ctl", "pair"]);
    }

    function cancelPairing(): void {
        root.pairing = null;
        root.qrSource = "";
        Quickshell.execDetached([root.coreBin, "ctl", "cancel-pair"]);
    }

    function cancelTransfer(id: string): void {
        root.transfers = root.transfers.filter(t => t.id !== id);
        Quickshell.execDetached([root.coreBin, "ctl", "cancel-transfer", id]);
    }

    function sendFile(deviceId: string): void {
        const device = root.deviceById(deviceId);
        if (!device || !device.connected || !root.filesOn)
            return;
        // Der QUIC-Transfer kommt in Phase 5; bis dahin ehrlich anzeigen,
        // statt einen Fortschritt zu erfinden.
        root.localError = "Dateiübertragung folgt mit dem QUIC-Transport (Phase 5)";
    }

    function syncClipboard(): void {
        root.localError = "";
        if (!root.active || !root.clipboardOn)
            return;
        Quickshell.execDetached([root.coreBin, "ctl", "sync-clipboard"]);
    }

    function renameDevice(id: string, name: string): void {
        const trimmed = name.trim();
        if (trimmed === "")
            return;
        // Sofort in der Anzeige, der Core bestaetigt ueber state.json.
        root.devices = root.devices.map(d => d.id === id ? Object.assign({}, d, { name: trimmed }) : d);
        Quickshell.execDetached([root.coreBin, "ctl", "rename", id, trimmed]);
    }

    function forgetDevice(id: string): void {
        root.devices = root.devices.filter(d => d.id !== id);
        Quickshell.execDetached([root.coreBin, "ctl", "forget", id]);
    }

    function setPermission(id: string, key: string, on: bool): void {
        root.devices = root.devices.map(d => {
            if (d.id !== id)
                return d;
            const permissions = Object.assign({}, d.permissions);
            permissions[key] = on;
            return Object.assign({}, d, { permissions });
        });
        Quickshell.execDetached([root.coreBin, "ctl", "permission", id, key, on ? "on" : "off"]);
    }

    function clearHistory(): void {
        root.history = [];
        Quickshell.execDetached([root.coreBin, "ctl", "clear-history"]);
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
            if ((cmd === "enable") !== root.active)
                root.toggleMaster();
            return "ok";
        }
        if (cmd === "pair") {
            root.startPairing();
            root.openPanel();
            return root.pairing ? root.pairing.code : "wartet";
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

    // ---- QR-Code ----------------------------------------------------------
    readonly property string qrDir: Quickshell.env("HOME") + "/.cache/hypr-connect"
    readonly property string qrFile: root.qrDir + "/pairing.png"

    onPairingChanged: {
        if (root.pairing === null) {
            root.qrSource = "";
            return;
        }
        root.qrSource = "";
        qrDirProc.running = true;
    }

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
