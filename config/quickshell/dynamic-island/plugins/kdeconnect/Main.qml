pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

import qs.modules.launcher
import qs.modules.services.plugins
import qs.modules.settings

// KDE-Connect-Dienst der Shell. Kein eigener Hintergrundprozess: der
// kdeconnectd läuft bereits, wir lesen seinen Zustand über busctl und
// reagieren auf seine D-Bus-Signale. Damit bleibt die Anbindung ereignis-
// getrieben – kein Polling, keine zusätzliche Last im Leerlauf.
QtObject {
    id: root

    required property var plugin

    property var devices: []
    property bool loading: false
    property bool available: false
    property bool actionBusy: false
    property string lastError: ""
    property string message: ""

    property string encryptionFor: ""
    property string encryptionText: ""
    property bool encryptionBusy: false

    readonly property int deviceCount: root.devices.length
    readonly property int pairedCount: root.devices.filter(d => d.paired).length
    readonly property int connectedCount: root.devices.filter(d => d.reachable).length
    readonly property var connectedDevice: root.devices.find(d => d.reachable) ?? null
    readonly property var pairedDevices: root.devices.filter(d => d.paired)
    readonly property var unpairedDevices: root.devices.filter(d => !d.paired)

    // Shell-Funktionen lassen sich in den Einstellungen einzeln abschalten.
    // KDE Connect selbst und seine Geräte bleiben davon unberührt.
    readonly property bool showBadge: root.plugin?.settings?.badge ?? true
    readonly property bool allowText: root.plugin?.settings?.text ?? true
    readonly property bool allowClipboard: root.plugin?.settings?.clipboard ?? true
    readonly property bool allowFiles: root.plugin?.settings?.files ?? true
    readonly property bool allowPing: root.plugin?.settings?.ping ?? true

    readonly property string script: root.plugin.dir + "/status.sh"

    function deviceById(id: string): var {
        return root.devices.find(d => d.id === id) ?? null;
    }

    function statusJson(): string {
        return JSON.stringify({
            available: root.available,
            loading: root.loading,
            devices: root.deviceCount,
            paired: root.pairedCount,
            connected: root.connectedCount,
            error: root.lastError
        });
    }

    function refresh(): void {
        if (statusProc.running) {
            statusAgain = true;
            return;
        }
        root.loading = true;
        statusProc.running = true;
    }

    function discover(): void {
        root.runAction(["kdeconnect-cli", "--refresh"], "Suche nach Geräten");
    }

    function pair(id: string): void {
        if (!id)
            return;
        root.runAction(["kdeconnect-cli", "-d", id, "--pair"], "Kopplungsanfrage gesendet");
    }

    function acceptPairing(id: string): void {
        if (!id)
            return;
        root.runAction(["busctl", "--user", "call", "org.kde.kdeconnect",
                        "/modules/kdeconnect/devices/" + id,
                        "org.kde.kdeconnect.device", "acceptPairing"],
                       "Kopplung angenommen");
    }

    function cancelPairing(id: string): void {
        if (!id)
            return;
        root.runAction(["busctl", "--user", "call", "org.kde.kdeconnect",
                        "/modules/kdeconnect/devices/" + id,
                        "org.kde.kdeconnect.device", "cancelPairing"],
                       "Kopplung abgebrochen");
    }

    function unpair(id: string): void {
        if (!id)
            return;
        root.runAction(["kdeconnect-cli", "-d", id, "--unpair"], "Gerät entkoppelt");
    }

    function ping(id: string): void {
        if (!id)
            return;
        if (!root.allowPing) {
            root.message = "Ping ist in den Einstellungen ausgeschaltet";
            return;
        }
        root.runAction(["kdeconnect-cli", "-d", id, "--ping"], "Ping gesendet");
    }

    function ring(id: string): void {
        if (!id)
            return;
        if (!root.allowPing) {
            root.message = "Klingeln ist in den Einstellungen ausgeschaltet";
            return;
        }
        root.runAction(["kdeconnect-cli", "-d", id, "--ring"], "Gerät klingelt");
    }

    function sendClipboard(id: string): void {
        if (!id)
            return;
        if (!root.allowClipboard) {
            root.message = "Zwischenablage ist in den Einstellungen ausgeschaltet";
            return;
        }
        root.runAction(["kdeconnect-cli", "-d", id, "--send-clipboard"], "Zwischenablage gesendet");
    }

    function lock(id: string): void {
        if (!id)
            return;
        root.runAction(["kdeconnect-cli", "-d", id, "--lock"], "Sperrbefehl gesendet");
    }

    function shareText(id: string, text: string): void {
        if (!id || text.trim() === "")
            return;
        if (!root.allowText) {
            root.message = "Textversand ist in den Einstellungen ausgeschaltet";
            return;
        }
        root.runAction(["kdeconnect-cli", "-d", id, "--share-text", text], "Text gesendet");
    }

    function shareFile(id: string, url: string): void {
        if (!id || !url)
            return;
        if (!root.allowFiles) {
            root.message = "Dateiversand ist in den Einstellungen ausgeschaltet";
            return;
        }
        let path = url;
        if (path.startsWith("file://"))
            path = decodeURIComponent(path.slice(7));
        root.runAction(["kdeconnect-cli", "-d", id, "--share", path], "Datei gesendet");
    }

    function encryptionInfo(id: string): void {
        if (!id || infoProc.running)
            return;
        root.encryptionFor = id;
        root.encryptionText = "";
        root.encryptionBusy = true;
        infoProc.command = ["kdeconnect-cli", "-d", id, "--encryption-info"];
        infoProc.running = true;
    }

    function runAction(command: var, label: string): void {
        if (root.actionBusy) {
            root.message = "Bitte kurz warten …";
            return;
        }
        root.actionBusy = true;
        root.lastError = "";
        root.message = label;
        actionProc.command = command;
        actionProc.running = true;
    }

    function targetScreen(name: string): var {
        if (name)
            return Quickshell.screens.find(s => s.name === name) ?? LauncherState.focusedScreen();
        return LauncherState.focusedScreen();
    }

    function openPanel(screenName: string): void {
        root.refresh();
        LauncherState.showPluginView(root.targetScreen(screenName), "kdeconnect");
    }

    function togglePanel(screenName: string): void {
        root.refresh();
        LauncherState.togglePluginView(root.targetScreen(screenName), "kdeconnect");
    }

    function openSettings(deviceId: string): void {
        LauncherState.close();
        SettingsState.openPage(Plugins.pageSection("kdeconnect/manage"),
                               deviceId ? { device: deviceId } : {});
    }

    function ipc(cmd: string, arg: string): string {
        switch (cmd) {
        case "open":
            root.openPanel(arg);
            return "ok";
        case "toggle":
            root.togglePanel(arg);
            return "ok";
        case "refresh":
            root.discover();
            return "ok";
        case "pair":
            root.pair(arg);
            root.openPanel();
            return "ok";
        case "status":
            return root.statusJson();
        case "settings":
            root.openSettings(arg);
            return "ok";
        default:
            return "unbekannt: open | toggle | refresh | pair <id> | settings [id] | status";
        }
    }

    // ---- Zustand lesen ----------------------------------------------------
    property bool statusAgain: false

    property Process statusProc: Process {
        command: ["bash", root.script]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = text.trim();
                try {
                    const data = JSON.parse(raw);
                    root.available = data.ok === true;
                    if (data.ok === true) {
                        const list = Array.isArray(data.devices) ? data.devices : [];
                        list.sort((a, b) => {
                            if (a.reachable !== b.reachable)
                                return a.reachable ? -1 : 1;
                            if (a.paired !== b.paired)
                                return a.paired ? -1 : 1;
                            return String(a.name).localeCompare(String(b.name));
                        });
                        root.devices = list;
                        root.lastError = "";
                    } else {
                        root.available = false;
                        root.devices = [];
                        root.lastError = data.error ?? "KDE Connect ist nicht erreichbar";
                    }
                } catch (e) {
                    root.available = false;
                    root.devices = [];
                    root.lastError = "KDE-Connect-Status unlesbar";
                    console.log("kdeconnect: Status:", e);
                }
                root.loading = false;
                if (root.statusAgain) {
                    root.statusAgain = false;
                    retryDelay.restart();
                }
            }
        }
        onExited: function (code, status) {
            root.loading = false;
            if (code !== 0 && root.lastError === "")
                root.lastError = "KDE-Connect-Status fehlgeschlagen";
        }
    }

    property Timer retryDelay: Timer {
        interval: 120
        onTriggered: root.refresh()
    }

    // ---- Aktionen ---------------------------------------------------------
    property Process actionProc: Process {
        stdout: StdioCollector {
            id: actionOut
            onStreamFinished: {
                const t = text.trim();
                if (t !== "")
                    root.message = t.split("\n")[0];
            }
        }
        stderr: StdioCollector {
            id: actionErr
            onStreamFinished: {
                const t = text.trim();
                if (t !== "")
                    root.lastError = t.split("\n")[0];
            }
        }
        onExited: function (code, status) {
            root.actionBusy = false;
            if (code !== 0) {
                if (root.lastError === "")
                    root.lastError = "Aktion fehlgeschlagen";
            } else {
                root.lastError = "";
            }
            root.refresh();
        }
    }

    property Process infoProc: Process {
        stdout: StdioCollector {
            onStreamFinished: {
                root.encryptionText = text.trim();
                root.encryptionBusy = false;
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                const t = text.trim();
                if (t !== "")
                    root.encryptionText = t;
            }
        }
        onExited: function (code, status) {
            root.encryptionBusy = false;
            if (code !== 0 && root.encryptionText === "")
                root.encryptionText = "Keine Verschlüsselungsinformationen";
        }
    }

    // ---- Ereignisse -------------------------------------------------------
    // Ein einziger Monitorprozess; Signale werden gebündelt, damit mehrere
    // Änderungen (Name, Akku, Erreichbarkeit) nur einen Statuslauf auslösen.
    property Process monitorProc: Process {
        // timeout begrenzt die Lebensdauer: Falls Quickshell hart beendet
        // wird, bleibt kein dauerhaft verwaister Monitorprozess zurück.
        command: ["timeout", "--kill-after=2", "60",
                  "busctl", "--user", "monitor", "--json=short",
                  "--match=type='signal',sender='org.kde.kdeconnect'"]
        stdout: SplitParser {
            onRead: line => signalDebounce.restart()
        }
        onExited: function (code, status) {
            if (root.plugin?.enabled === true)
                monitorRetry.restart();
        }
    }

    property Timer signalDebounce: Timer {
        interval: 700
        onTriggered: root.refresh()
    }

    property Timer monitorRetry: Timer {
        interval: 1000
        onTriggered: {
            if (!root.monitorProc.running)
                root.monitorProc.running = true;
        }
    }

    Component.onCompleted: {
        root.refresh();
        root.monitorProc.running = true;
    }

    function onDisable(): void {
        root.monitorProc.running = false;
        root.monitorRetry.stop();
        root.signalDebounce.stop();
        root.retryDelay.stop();
        if (root.actionProc.running)
            root.actionProc.running = false;
        if (root.infoProc.running)
            root.infoProc.running = false;
    }
}
