pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.UPower

import qs.modules.services.audio
import qs.modules.services.bluetooth
import qs.modules.services.brightness
import qs.modules.services.core
import qs.modules.services.network
import qs.modules.services.notifications
import qs.modules.services.plugins
import qs.modules.services.record
import qs.modules.services.system
import qs.modules.services.vpn

import qs.modules.monitors
import qs.modules.services.monitors
import qs.modules.settings
import qs.modules.bar.components.settings.edit

import qs
import qs.modules.services.config

// Kacheln fuer das aufgeklappte Settings-Feld (Vorlage: Control-Center).
//
// WELCHE Kacheln in WELCHER Reihe stehen, sagt QuickLayout.rows (aus
// Config.quick.rows, im Einstellungs-Menue per Drag and Drop zusammen-
// gestellt). Jede Kachel ist hier eine Component; ein Loader je Platz baut
// sie nach der Reihenfolge auf. Pillen teilen sich die Reihe, Kreise sind
// 54 px, breite Kacheln (Aufnahme, Regler) stehen allein.
//
// Die No-Sleep-Pille traegt einen Dauer-Dropdown (Standard: nichts gewaehlt
// = unbegrenzt); das Menue haengt aus der Karte heraus, Bar.qml haelt es in
// der Eingabe-Maske offen und Settings zaehlt seinen Hover zur Karte dazu.
//
// Hintergruenge zu den Aktionen:
//   - WLAN/Bluetooth: WifiStatus (nmcli monitor) bzw. BluetoothService
//   - VPN: der Vpn-Service mit NordVPN oder Cloudflare WARP
//   - No-Sleep/Game-Mode: SessionModes (systemd-inhibit bzw. hyprctl eval)
//   - DND: unterdrueckt das Aufpoppen der Pille, die Shell sammelt weiter
//     (Notifications.dnd aus Config.notifications.dnd)
ColumnLayout {
    id: root

    readonly property string monitorName: root.QsWindow.window?.screen?.name ?? ""

    spacing: 10

    // Raster: `unit` ist eine Spalte breit, eine Kachel belegt `span` davon
    // (plus die Luecken dazwischen). Reihen mit weniger belegten Spalten
    // bleiben rechts frei – so sieht man im Editor, wo noch Platz ist.
    readonly property real gridSpacing: 10
    readonly property real unit: (root.width - root.framePad * 2 - root.gridSpacing * (QuickLayout.columns - 1)) / QuickLayout.columns

    function cellWidth(span: int): real {
        return root.unit * span + root.gridSpacing * (span - 1);
    }

    // Breite des Eintrags `i` einer Reihe, wie sie gerade zu sehen ist: beim
    // Ziehen am Griff die Vorschau, und eine Luecke direkt dahinter schrumpft
    // um das, was die Kachel waechst (wie QuickLayout.resize)
    function shownSpan(entries: var, i: int): int {
        const e = entries[i];
        if (!e)
            return 0;
        const prev = entries[i - 1];
        if (e.id === QuickLayout.gap && prev && prev.id === root.edit.resizeId) {
            const grow = root.edit.resizeSpan - prev.span;
            return grow > 0 ? Math.max(0, e.span - grow) : e.span;
        }
        return root.edit.previewSpan(e.id, e.span);
    }

    // ---------- Kachel-Editor (nur im Einstellungs-Menue) ----------
    // Vorbild Android 16 "Kacheln bearbeiten": Kacheln werden an Ort und
    // Stelle gewaehlt, gezogen und in der Breite geaendert, im Modus "Layout"
    // die Reihen als Bloecke verschoben. Zustand und Trefferrechnung:
    // QuickEdit (edit/). Nur QuickTilesEditor setzt `editable` – dann ist der
    // Modus immer an; Steuerung und Settings-Pille bleiben unveraendert.
    property bool editable: false
    readonly property QuickEdit edit: QuickEdit {
        editable: root.editable
        frame: frame
        grid: grid
        rows: rowsRepeater
        tray: available.item
        rowGap: root.spacing
        slotGap: root.gridSpacing
    }
    // Im Bearbeitungsmodus bekommt das Raster einen Rahmen mit Polster
    property real framePad: 10

    Behavior on framePad {
        NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
    }

    // Offene Dropdowns schliessen, sobald bearbeitet wird – die Kacheln
    // sind dann stumm, ein haengendes Menue waere verwirrend
    Connections {
        target: root.edit

        function onEditingChanged(): void {
            root.updateKeyboardFocus();
            if (!root.edit.editing)
                return;
            root.closeMenus();
        }
    }

    // Der Pfeil auf der Wi-Fi-Pille fuehrt in die Netzliste; die Karte
    // (Settings.qml) schaltet daraufhin ihre Ansicht um.
    signal openWifi()
    signal openBluetooth()
    signal openAudio()

    // ---------- Zustaende ----------
    // WLAN-Status, No-Sleep und Game-Mode liegen in Singletons – diese
    // Kacheln gibt es je Monitor und Einbauort (Pille + Steuerung), alle
    // sollen dasselbe zeigen und nicht je eigene Poller/Inhibitoren starten.
    readonly property bool wifiOn: WifiStatus.radioOn
    readonly property string wifiStatus: !WifiStatus.loaded ? "…"
        : !WifiStatus.radioOn ? I18n.tr("Aus")
        : WifiStatus.connecting ? (WifiStatus.connectingSsid !== ""
                                   ? I18n.tr("Verbinde mit %1…").arg(WifiStatus.connectingSsid) : I18n.tr("Verbinde…"))
        : !WifiStatus.connected ? I18n.tr("Getrennt")
        : WifiStatus.ssid + " · " + WifiStatus.signal + "%"

    readonly property bool btOn: BluetoothService.enabled

    readonly property bool gameMode: SessionModes.gameMode
    readonly property bool noSleep: SessionModes.noSleep

    // Gewaehlte Dauer in Sekunden; -1 = nichts gewaehlt (Standard),
    // 0 = unbegrenzt. sleepRemaining ist die Restlaufzeit in Sekunden.
    readonly property int sleepDurationSec: SessionModes.sleepDurationSec
    readonly property int sleepRemaining: SessionModes.sleepRemaining

    // Dropdown-Zustand der No-Sleep-Pille (das Menue haengt aus der Karte
    // heraus und wird ueber Settings/Bar in die Eingabe-Maske gehaengt)
    // Die Menue-Panels leben in den Kachel-Components; die Kacheln melden sie
    // beim Aufbau hier an (null, solange die Kachel ausgeblendet ist).
    property bool sleepMenuOpen: false
    property Item sleepMenu: null
    // Maus ueber dem herausragenden Menue – Settings muss das kennen, sonst
    // klappt die Karte unter der Maus zu, sobald man ins Menue faehrt
    property bool sleepMenuHovered: false

    property bool vpnMenuOpen: false
    property Item vpnMenu: null
    property bool vpnMenuHovered: false

    property bool powerMenuOpen: false
    property Item powerMenu: null
    property bool powerMenuHovered: false
    // Zeiger ueber einem offenen Kachel-Menue: alle Kachel-Handler aus.
    // Qt 6 reicht einen Druck auch an die Pointer-Handler der Items DARUNTER
    // weiter (handlersOnly), selbst wenn das Menue ihn angenommen hat – sonst
    // schaltet ein Klick in die Liste die Kachel darunter.
    readonly property bool menuOver: root.sleepMenuOpen && root.sleepMenuHovered
        || root.vpnMenuOpen && root.vpnMenuHovered
        || root.powerMenuOpen && root.powerMenuHovered

    // Tastaturfokus im Raster (ID der markierten Kachel). Der Ring erscheint
    // erst, sobald eine Pfeiltaste benutzt wurde – Mausnutzer bleiben unberuehrt.
    property string focusedTile: ""
    property bool keyboardNav: false
    // Geladene Kachel-Items nach ID (fuer die Tastatur-Aktivierung von
    // Plugin-Kacheln). Kein Binding, wird nur beim Ausloesen gelesen.
    property var slotItems: ({})


    // Kachel-ID -> Component (siehe QuickLayout.tiles fuer die IDs)
    readonly property var tileComponents: ({
        "wifi": wifiComponent,
        "bluetooth": bluetoothComponent,
        "vpn": vpnComponent,
        "nosleep": noSleepComponent,
        "gamemode": gameModeComponent,
        "monitors": monitorsComponent,
        "airplane": airplaneComponent,
        "settings": settingsComponent,
        "record": recordComponent,
        "volume": volumeComponent,
        "mic": micComponent,
        "power": powerComponent,
        "brightness": brightnessComponent,
        "screenshot": screenshotComponent,
        "dnd": dndComponent,
        "lock": lockComponent
    })

    // Status nur lesen lassen, solange die Kacheln zu sehen sind
    DemandRequest {
        demand: WifiStatus.demand
        active: root.visible
    }
    DemandRequest {
        demand: Brightness.demand
        active: root.visible
    }
    DemandRequest {
        demand: Vpn.demand
        active: root.visible
    }
    DemandRequest {
        demand: Airplane.demand
        active: root.visible
    }

    // ---------- Aktionen ----------
    function toggleWifi(): void {
        WifiStatus.setRadio(!root.wifiOn);
    }

    function toggleBt(): void {
        BluetoothService.setEnabled(!root.btOn);
    }

    function toggleNoSleep(): void {
        SessionModes.toggleNoSleep();
    }

    // Klappt das Menue einer Kachel auf oder zu; es ist immer nur eines offen
    function toggleMenu(name: string): void {
        const open = !root[name + "MenuOpen"];
        root.closeMenus();
        root[name + "MenuOpen"] = open;
    }

    function closeMenus(): void {
        root.sleepMenuOpen = false;
        root.vpnMenuOpen = false;
        root.powerMenuOpen = false;
    }

    // ---------- Tastatur ----------
    // Alle Kacheln in Reihenfolge (Luecken raus), mit Reihe/Spalte fuer die
    // 2D-Navigation. Bewusst aus QuickLayout.rows statt aus den Loadern: die
    // Spalten sind dort schon berechnet.
    function focusables(): var {
        const out = [];
        const rows = QuickLayout.rows;
        for (let r = 0; r < rows.length; r++) {
            const cols = QuickLayout.columnsOf(rows[r]);
            for (let i = 0; i < rows[r].length; i++) {
                const t = rows[r][i];
                if (t.id === QuickLayout.gap)
                    continue;
                out.push({ id: t.id, row: r, index: i, col: cols[i], span: t.span });
            }
        }
        return out;
    }

    function focusCurrent(): void {
        const all = root.focusables();
        if (all.length === 0) {
            root.focusedTile = "";
            return;
        }
        if (!all.some(t => t.id === root.focusedTile))
            root.focusedTile = all[0].id;
    }

    function moveFocus(dx: int, dy: int): void {
        const all = root.focusables();
        if (all.length === 0)
            return;
        let cur = all.find(t => t.id === root.focusedTile);
        if (!cur) {
            root.focusedTile = all[0].id;
            return;
        }

        if (dx !== 0) {
            const row = all.filter(t => t.row === cur.row);
            const pos = row.findIndex(t => t.id === cur.id);
            const next = row[pos + dx];
            if (next)
                root.focusedTile = next.id;
            return;
        }

        if (dy !== 0) {
            const center = cur.col + cur.span / 2;
            const rows = [...new Set(all.map(t => t.row))].sort((a, b) => a - b);
            const nextRow = rows[rows.indexOf(cur.row) + dy];
            if (nextRow === undefined)
                return;
            let best = null;
            let bestDist = Infinity;
            for (const t of all.filter(t => t.row === nextRow)) {
                const dist = Math.abs(t.col + t.span / 2 - center);
                if (dist < bestDist) {
                    bestDist = dist;
                    best = t;
                }
            }
            if (best)
                root.focusedTile = best.id;
        }
    }

    // Enter oeffnet die Unterseite bzw. das Dropdown, Leertaste schaltet den
    // Zustand direkt (Wi-Fi/Bluetooth/No-Sleep/VPN). Bei den einfachen
    // Kacheln ist beides dasselbe.
    function activateTile(id: string, secondary: bool): void {
        if (root.edit.editing || id === "")
            return;
        switch (id) {
        case "wifi":
            if (secondary) root.toggleWifi(); else root.openWifi();
            return;
        case "bluetooth":
            if (secondary) root.toggleBt(); else root.openBluetooth();
            return;
        case "vpn":
            if (secondary) Vpn.toggle(); else root.toggleMenu("vpn");
            return;
        case "nosleep":
            if (secondary) root.toggleNoSleep(); else root.toggleMenu("sleep");
            return;
        case "gamemode": root.toggleGameMode(); return;
        case "monitors": MonitorState.toggleOnFocused(); return;
        case "airplane": Airplane.toggle(); return;
        case "settings": SettingsState.toggleOnFocused(); return;
        case "record": Recorder.toggle(); return;
        case "screenshot": root.takeScreenshot(false, false); return;
        case "dnd": Notifications.toggleDnd(); return;
        case "lock": Quickshell.execDetached([Quickshell.env("HOME") + "/.config/dynamic-island/scripts/lock.sh"]); return;
        case "power": root.toggleMenu("power"); return;
        case "volume":
        case "mic": root.openAudio(); return;
        case "brightness": return;
        }

        // Plugin-Kacheln: deren eigenes toggled(), sofern vorhanden
        const item = root.slotItems[id];
        if (item && item.toggled)
            item.toggled();
    }

    // Ring auf der markierten Kachel. Die Kacheln selbst tragen ihn (eigene
    // Kinder eines Loaders werden nicht mitgerendert), deshalb hier per
    // Zuweisung an alle geladenen Kacheln.
    function updateKeyboardFocus(): void {
        for (const id in root.slotItems) {
            const item = root.slotItems[id];
            if (item && item.keyboardFocused !== undefined) {
                item.keyboardFocused = root.keyboardNav && !root.edit.editing
                                       && root.focusedTile === id;
            }
        }
    }

    onFocusedTileChanged: root.updateKeyboardFocus()
    onKeyboardNavChanged: root.updateKeyboardFocus()

    function handleKey(event): bool {
        // Ein offenes Kachel-Menue hat Vorrang vor dem Raster
        const menu = root.sleepMenuOpen ? root.sleepMenu
                   : root.vpnMenuOpen ? root.vpnMenu
                   : root.powerMenuOpen ? root.powerMenu
                   : null;
        if (menu) {
            switch (event.key) {
            case Qt.Key_Up: menu.move(-1); return true;
            case Qt.Key_Down: menu.move(1); return true;
            case Qt.Key_Return:
            case Qt.Key_Enter:
            case Qt.Key_Space: menu.activate(); return true;
            case Qt.Key_Escape:
            case Qt.Key_Left: root.closeMenus(); return true;
            }
            return true;
        }

        if (root.edit.editing)
            return false;

        switch (event.key) {
        case Qt.Key_Left:
            root.keyboardNav = true;
            root.moveFocus(-1, 0);
            return true;
        case Qt.Key_Right:
            root.keyboardNav = true;
            root.moveFocus(1, 0);
            return true;
        case Qt.Key_Up:
            root.keyboardNav = true;
            root.moveFocus(0, -1);
            return true;
        case Qt.Key_Down:
            root.keyboardNav = true;
            root.moveFocus(0, 1);
            return true;
        case Qt.Key_Tab:
            root.keyboardNav = true;
            root.moveFocus(1, 0);
            return true;
        case Qt.Key_Backtab:
            root.keyboardNav = true;
            root.moveFocus(-1, 0);
            return true;
        case Qt.Key_Return:
        case Qt.Key_Enter:
            root.keyboardNav = true;
            root.focusCurrent();
            root.activateTile(root.focusedTile, false);
            return true;
        case Qt.Key_Space:
            root.keyboardNav = true;
            root.focusCurrent();
            root.activateTile(root.focusedTile, true);
            return true;
        }
        return false;
    }

    function toggleGameMode(): void {
        SessionModes.toggleGameMode();
    }

    function fmtRemaining(sec: int): string {
        if (sec >= 3600) {
            const h = Math.floor(sec / 3600);
            const m = Math.round((sec % 3600) / 60);
            return m > 0 ? h + " h " + m + " min" : h + " h";
        }
        return Math.max(1, Math.round(sec / 60)) + " min";
    }

    // ---------- Screenshot ----------
    // grim speichert nach ~/Bilder/Bildschirmfotos und wl-copy legt das Bild
    // zusätzlich in die Zwischenablage (Plasma/GNOME-Verhalten). Das Kopieren
    // braucht ein Shell-Rohr ("wl-copy < Datei"), deshalb laufen grim und
    // Kopieren kontrolliert in einem sh -c; Monitor/Geometrie/Pfad kommen als
    // Argumente ($1..$3), nicht als Text ins Skript.
    property string shotFeedback: ""
    property int shotCountdown: -1

    Timer {
        id: shotFeedbackReset

        interval: 3500
        onTriggered: root.shotFeedback = ""
    }

    // 5-Sekunden-Verzoegerung; der fokussierte Monitor gilt beim Ausloesen
    Timer {
        id: shotDelay

        interval: 1000
        repeat: true
        onTriggered: {
            if (root.shotCountdown <= 1) {
                stop();
                root.shotCountdown = -1;
                root.fireShot("-o", Hyprland.focusedMonitor?.name ?? "");
            } else {
                root.shotCountdown--;
                root.shotFeedback = "Screenshot in " + root.shotCountdown + " s …";
            }
        }
    }

    Process {
        id: shotProc

        stdout: StdioCollector {
            onStreamFinished: if (text.trim() !== "")
                root.shotDone("Gespeichert · in der Zwischenablage")
        }
        onExited: (code) => {
            if (code !== 0)
                root.shotDone("Screenshot fehlgeschlagen (" + code + ")");
        }
    }

    Process {
        id: slurpProc

        // Nur die Geometrie ("x,y BreitexHoehe") kommt hier an
        stdout: StdioCollector {
            onStreamFinished: {
                const geom = text.trim();
                if (geom !== "")
                    root.fireShot("-g", geom);
            }
        }
        onExited: (code) => {
            if (code !== 0)
                root.shotFeedback = "";   // Auswahl abgebrochen (Esc/Rechtsklick)
        }
    }

    function shotDone(msg: string): void {
        root.shotFeedback = msg;
        shotFeedbackReset.restart();
    }

    // kind: "-o" (Monitorname) oder "-g" (slurp-Geometrie); leerer Wert =
    // ganzer virtueller Bildschirm. $1 = kind-Ziel, $2 = Pfad, $3 = Ordner.
    function fireShot(kind: string, value: string): void {
        const dir = Quickshell.env("HOME") + "/Bilder/Bildschirmfotos";
        const path = dir + "/Screenshot_" + Qt.formatDateTime(new Date(), "yyyyMMdd_hhmmss") + ".png";
        const target = value !== "" ? kind + ' "$1" ' : "";
        const script = 'mkdir -p "$3" && grim ' + target + '"$2" '
                     + '&& wl-copy -t image/png < "$2" && echo "$2"';
        shotProc.command = ["sh", "-c", script, "sh", value, path, dir];
        shotProc.running = false;
        shotProc.running = true;
    }

    function takeScreenshot(region: bool, delayed: bool): void {
        if (region) {
            // Bereich zuerst waehlen, dann sofort; die Verzoegerung gilt
            // nur fuer Vollbild-Screenshots
            root.shotFeedback = "Rahmen ziehen …";
            slurpProc.running = false;
            slurpProc.running = true;
        } else if (delayed) {
            root.shotCountdown = 5;
            root.shotFeedback = "Screenshot in 5 s …";
            shotDelay.restart();
        } else {
            root.fireShot("-o", Hyprland.focusedMonitor?.name ?? "");
        }
    }

    // ---------- Kacheln ----------
    component Tile: Rectangle {
        id: tile
        // Kachel-Menue darueber (root.menuOver, vom Loader bzw. Verwender gesetzt)
        property bool blocked: false

        property string icon
        property string title
        property string subtitle
        property bool active
        // Tastaturfokus aus SettingsTiles (Ring)
        property bool keyboardFocused: false

        // Farbe des aktiven Zustands. Standard ist die Themenfarbe; die
        // Aufnahme-Kachel setzt hier das feste Rot aus Colors.qml.
        property color accent: Colors.primary
        property color onAccent: Colors.fgPrimary

        // false = die Kachel togglet nicht selbst (No-Sleep hat einen
        // eigenen Guard, damit Dropdown-Klicks nicht doppelt ausloesen)
        property bool tapEnabled: true
        // Platz rechts fuer einen Zusatzknopf – Titel und Unterzeile enden davor
        property real trailing: 0
        signal toggled()

        // Schmale Zelle (eine Rasterspalte): nur das Symbol, mittig; Texte,
        // Pfeile und Zusatzknoepfe sind dann weg – wie im Android-Tray
        readonly property bool compact: width < 150

        // Android-Tray: aktiv = die ganze Kachel in der Akzentfarbe, inaktiv
        // = neutrale Flaeche. Alles darauf (Texte, Pfeile, Knoepfe) nimmt die
        // passende Vordergrundfarbe – die Zusatzknoepfe holen sie sich hier.
        readonly property color fg: tile.active ? tile.onAccent : Colors.fgBackground
        readonly property color fgDim: tile.active ? Colors.alpha(tile.onAccent, 0.78) : Colors.fgSurfaceVariant
        readonly property color controlColor: tile.active ? Colors.alpha(tile.onAccent, 0.18) : Colors.alpha(Colors.fgSurface, 0.1)
        readonly property color controlHover: tile.active ? Colors.alpha(tile.onAccent, 0.3) : Colors.alpha(Colors.fgSurface, 0.18)

        implicitHeight: 60
        radius: Math.min(height / 2, 20)
        color: tile.active ? tile.accent : Colors.alpha(Colors.fgSurface, 0.08)
        border.width: tile.keyboardFocused ? 2 : 0
        border.color: tile.active ? Colors.fgPrimary : Colors.primary

        Behavior on color {
            ColorAnimation { duration: 140 }
        }

        // Hover-Schleier
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: Colors.alpha(tile.fg, tileHover.hovered ? 0.06 : 0)

            Behavior on color {
                ColorAnimation { duration: 120 }
            }
        }

        RowLayout {
            anchors.fill: parent
            anchors.margins: 10
            anchors.rightMargin: tile.compact ? 10 : 10 + tile.trailing
            anchors.leftMargin: tile.compact ? (tile.width - 28) / 2 : 16
            spacing: 12

            Item {
                Layout.preferredWidth: 28
                Layout.preferredHeight: 28

                Text {
                    anchors.centerIn: parent

                    text: tile.icon
                    font.family: "Material Symbols Outlined"
                    font.pixelSize: 22
                    color: tile.active ? tile.onAccent : Colors.fgSurfaceVariant

                    Behavior on color {
                        ColorAnimation { duration: 140 }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                visible: !tile.compact

                Text {
                    font.family: Config.font
                    text: tile.title
                    color: tile.fg
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }

                Text {
                    font.family: Config.font
                    text: tile.subtitle
                    color: tile.fgDim
                    font.pixelSize: 11
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                    visible: text !== ""
                }
            }
        }

        TapHandler {
            enabled: !tile.blocked && (tile.tapEnabled)
            onTapped: tile.toggled()
        }

        HoverHandler {
            id: tileHover

            cursorShape: Qt.PointingHandCursor
        }
    }

    // Kleiner Knopf auf einer Kachel. Wi-Fi und Bluetooth bauen sich ihren
    // Pfeil noch von Hand; hier lohnt das Bauteil, weil zwei nebeneinander
    // stehen und beide gleich aussehen sollen.
    component MiniButton: Rectangle {
        id: mini
        // Kachel-Menue darueber (root.menuOver, vom Loader bzw. Verwender gesetzt)
        property bool blocked: false

        property string icon
        // Farben der Kachel, auf der der Knopf sitzt (tile.controlColor usw.)
        property color bg: Colors.alpha(Colors.fgSurface, 0.1)
        property color bgHover: Colors.alpha(Colors.fgSurface, 0.18)
        property color fg: Colors.fgBackground
        signal tapped()

        implicitWidth: 34
        implicitHeight: 34
        radius: height / 2
        opacity: enabled ? 1 : 0.4
        color: miniHover.hovered ? mini.bgHover : mini.bg

        Behavior on color {
            ColorAnimation { duration: 120 }
        }

        Behavior on opacity {
            NumberAnimation { duration: 140 }
        }

        Text {
            anchors.centerIn: parent

            text: mini.icon
            font.family: "Material Symbols Outlined"
            font.pixelSize: 18
            color: mini.fg
        }

        HoverHandler {
            id: miniHover

            cursorShape: Qt.PointingHandCursor
        }

        TapHandler {
            enabled: !mini.blocked
            gesturePolicy: TapHandler.ReleaseWithinBounds   // exklusiv: kein Kachel-Toggle
            onTapped: mini.tapped()
        }
    }

    component CircleToggle: Rectangle {
        id: circle
        // Kachel-Menue darueber (root.menuOver, vom Loader bzw. Verwender gesetzt)
        property bool blocked: false

        property string icon
        property bool active
        property bool keyboardFocused: false
        signal toggled()

        implicitWidth: 54
        implicitHeight: 54
        radius: 27
        color: circle.active ? Colors.primary : Colors.alpha(Colors.fgSurface, 0.08)
        border.width: circle.keyboardFocused ? 2 : 0
        border.color: circle.active ? Colors.fgPrimary : Colors.primary

        Behavior on color {
            ColorAnimation { duration: 140 }
        }

        Text {
            anchors.centerIn: parent

            text: circle.icon
            font.family: "Material Symbols Outlined"
            font.pixelSize: 22
            color: circle.active ? Colors.fgPrimary : Colors.fgSurfaceVariant

            Behavior on color {
                ColorAnimation { duration: 140 }
            }
        }

        TapHandler {
            enabled: !circle.blocked
            onTapped: circle.toggled()
        }

        HoverHandler {
            cursorShape: Qt.PointingHandCursor
        }
    }

    // ---------- Die Kacheln als Components ----------
    // Der Loader im Platz unten setzt Breite und Hoehe; Layout-Attached-
    // Properties am Kachel-Root greifen deshalb nicht mehr.

    Component {
        id: wifiComponent

        Tile {
            id: wifiTile

            tapEnabled: false   // Toggle macht der bewachte TapHandler unten
            trailing: 38

            icon: !root.wifiOn ? "wifi_off" : WifiStatus.connecting ? WifiStatus.icon : "wifi"
            title: "Wi-Fi"
            subtitle: root.wifiStatus
            active: root.wifiOn
            onToggled: root.toggleWifi()

            // Links schaltet den Funk, rechts fuehrt der Pfeil in die Liste
            // (dasselbe Muster wie bei der No-Sleep-Pille)
            TapHandler {
                enabled: !root.menuOver
                id: wifiTap

                onTapped: {
                    // Ganze Kachel oeffnet die Liste; nur das Symbol links
                    // schaltet den Funk (Fehlklicks schalteten sonst WLAN aus).
                    if (!wifiTile.compact && wifiTap.point.position.x < 52)
                        root.toggleWifi();
                    else
                        root.openWifi();
                }
            }

            Rectangle {
                anchors {
                    right: parent.right
                    rightMargin: 8
                    verticalCenter: parent.verticalCenter
                }
                visible: !wifiTile.compact
                width: 34
                height: 34
                radius: height / 2
                color: wifiMore.containsMouse ? wifiTile.controlHover
                                              : wifiTile.controlColor

                Behavior on color {
                    ColorAnimation { duration: 120 }
                }

                Text {
                    anchors.centerIn: parent

                    text: "chevron_right"
                    font.family: "Material Symbols Outlined"
                    font.pixelSize: 18
                    color: wifiTile.fg
                }

                MouseArea {
                    id: wifiMore

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.openWifi()
                }
            }
        }
    }

    Component {
        id: bluetoothComponent

        Tile {
            id: bluetoothTile

            tapEnabled: false
            trailing: 38
            icon: root.btOn ? "bluetooth" : "bluetooth_disabled"
            title: "Bluetooth"
            subtitle: !root.btOn ? I18n.tr("Aus")
                      : BluetoothService.summary || I18n.tr("An")
            active: root.btOn
            onToggled: root.toggleBt()

            TapHandler {
                enabled: !root.menuOver
                id: bluetoothTap

                onTapped: {
                    if (bluetoothTile.compact || bluetoothTap.point.position.x < bluetoothTile.width - 46)
                        root.toggleBt();
                }
            }

            Rectangle {
                anchors {
                    right: parent.right
                    rightMargin: 8
                    verticalCenter: parent.verticalCenter
                }
                visible: !bluetoothTile.compact
                width: 34
                height: 34
                radius: 17
                color: bluetoothMore.containsMouse ? bluetoothTile.controlHover
                                                    : bluetoothTile.controlColor

                Text {
                    anchors.centerIn: parent
                    text: "chevron_right"
                    font.family: "Material Symbols Outlined"
                    font.pixelSize: 18
                    color: bluetoothTile.fg
                }

                MouseArea {
                    id: bluetoothMore

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.openBluetooth()
                }
            }
        }
    }

    Component {
        id: gameModeComponent

        CircleToggle {
            icon: "sports_esports"
            active: root.gameMode
            onToggled: root.toggleGameMode()
        }
    }

    // Bildschirm-Manager: oeffnet das Monitor-Fenster (modules/monitors).
    // Zeigt, wie viele Monitore aktiv sind; der Punkt leuchtet akzentfarben,
    // solange Aenderungen noch nicht angewandt sind.
    Component {
        id: monitorsComponent

        Tile {
            icon: "monitor"
            title: "Bildschirm"
            subtitle: MonitorState.open ? "Fenster offen"
                     : Monitors.loaded
                       ? Monitors.monitors.filter(m => !Monitors.eff(m.name, "enabled", !m.disabled)).length === 0
                         ? Monitors.monitors.length + " Monitore aktiv"
                         : Monitors.monitors.filter(m => Monitors.eff(m.name, "enabled", !m.disabled)).length
                           + " von " + Monitors.monitors.length + " aktiv"
                       : "Ausrichtung & Modus"
            active: MonitorState.open || Monitors.dirty
            onToggled: MonitorState.toggleOnFocused()

            // Status nur lesen, solange die Karte sichtbar ist
            DemandRequest {
                demand: Monitors.demand
                active: root.visible
            }
        }
    }

    Component {
        id: airplaneComponent

        CircleToggle {
            icon: "flight"
            active: Airplane.active
            onToggled: Airplane.toggle()
        }
    }

    Component {
        id: vpnComponent

        Tile {
            id: vpnTile

            tapEnabled: false
            trailing: 38
            icon: Vpn.connected ? "vpn_key" : "vpn_key_off"
            title: Vpn.providerName
            subtitle: Vpn.statusText
            active: Vpn.connected
            onToggled: Vpn.toggle()

            TapHandler {
                enabled: !root.menuOver
                id: vpnTap

                onTapped: {
                    if (vpnTile.compact || vpnTap.point.position.x < vpnTile.width - 46)
                        Vpn.toggle();
                }
            }

            MiniButton {

                blocked: root.menuOver
                anchors {
                    right: parent.right
                    rightMargin: 8
                    verticalCenter: parent.verticalCenter
                }
                visible: !vpnTile.compact
                bg: root.vpnMenuOpen ? vpnTile.controlHover : vpnTile.controlColor
                bgHover: vpnTile.controlHover
                fg: vpnTile.fg
                icon: root.vpnMenuOpen ? "expand_less" : "expand_more"
                onTapped: root.toggleMenu("vpn")
            }

            TileMenu {
                id: vpnMenuPanel

                Component.onCompleted: root.vpnMenu = vpnMenuPanel
                Component.onDestruction: {
                    if (root.vpnMenu === vpnMenuPanel)
                        root.vpnMenu = null;
                    root.vpnMenuHovered = false;
                }

                visible: root.vpnMenuOpen
                anchors {
                    top: parent.bottom
                    topMargin: 4
                    left: parent.left
                    leftMargin: 10
                }
                width: 250
                entries: Vpn.providers.map(p => ({
                    text: p.name,
                    icon: p.icon,
                    current: Vpn.provider === p.id,
                    action: () => Vpn.selectProvider(p.id)
                })).concat([
                    { separator: true },
                    { text: I18n.tr("Eigenen Anbieter hinzufügen…"), icon: "add", action: () => SettingsState.openPage("vpn", {}) }
                ])
                onHoveredChanged: root.vpnMenuHovered = hovered
                onPicked: root.vpnMenuOpen = false
            }
        }
    }

    Component {
        id: noSleepComponent

        Tile {
            id: noSleepTile

            tapEnabled: false   // Toggle macht der bewachte TapHandler unten
            trailing: 38

            icon: "coffee"
            title: "No Sleep"
            subtitle: !root.noSleep ? I18n.tr("Aus")
                     : root.sleepDurationSec === -1 ? I18n.tr("Aktiv (unbegrenzt)")
                     : root.sleepDurationSec === 0 ? I18n.tr("Unendlich")
                     : I18n.tr("Noch %1").arg(root.fmtRemaining(root.sleepRemaining))
            active: root.noSleep
            onToggled: root.toggleNoSleep()

            TapHandler {
                enabled: !root.menuOver
                id: pillTap

                // Taps auf den Pfeil (rechts) gehoeren dem Menue
                onTapped: {
                    if (noSleepTile.compact || pillTap.point.position.x < noSleepTile.width - 46)
                        root.toggleNoSleep();
                }
            }

            MiniButton {

                blocked: root.menuOver
                anchors {
                    right: parent.right
                    rightMargin: 8
                    verticalCenter: parent.verticalCenter
                }
                visible: !noSleepTile.compact
                bg: root.sleepMenuOpen ? noSleepTile.controlHover : noSleepTile.controlColor
                bgHover: noSleepTile.controlHover
                fg: noSleepTile.fg
                icon: root.sleepMenuOpen ? "expand_less" : "expand_more"
                onTapped: root.toggleMenu("sleep")
            }

            // Das Menue haengt unter dem Pfeil und ragt aus der Karte heraus –
            // Bar.qml haengt es in die Eingabe-Maske
            TileMenu {
                id: sleepMenuPanel

                Component.onCompleted: root.sleepMenu = sleepMenuPanel
                Component.onDestruction: {
                    if (root.sleepMenu === sleepMenuPanel)
                        root.sleepMenu = null;
                    root.sleepMenuHovered = false;
                }

                visible: root.sleepMenuOpen
                anchors {
                    top: parent.bottom
                    topMargin: 4
                    right: parent.right
                    rightMargin: 10
                }
                width: 150
                entries: [
                    { sec: 1800, text: "30 min" },
                    { sec: 3600, text: "1 h" },
                    { sec: 14400, text: "4 h" },
                    { sec: 0, text: I18n.tr("Unendlich") }
                ].map(d => ({
                    text: d.text,
                    current: root.sleepDurationSec === d.sec,
                    action: () => SessionModes.pickDuration(d.sec)
                }))
                onHoveredChanged: root.sleepMenuHovered = hovered
                onPicked: root.sleepMenuOpen = false
            }
        }
    }

    Component {
        id: settingsComponent

        CircleToggle {
            icon: "tune"
            active: SettingsState.open
            onToggled: SettingsState.toggleOnFocused()
        }
    }

    Component {
        id: recordComponent

        Tile {
            id: recordTile

            tapEnabled: false   // Toggle macht der bewachte TapHandler unten
            trailing: 78

            icon: Recorder.active ? "stop_circle" : "screen_record"
            title: I18n.tr("Aufnahme")
            subtitle: Recorder.active
                      ? I18n.tr("Läuft · %1").arg(Recorder.elapsedLabel)
                      : I18n.tr(Recorder.sound ? "%1 · mit Ton" : "%1 · ohne Ton")
                        .arg(I18n.tr(Recorder.region ? "Bereich" : "Vollbild"))
            active: Recorder.active
            accent: Colors.record
            onAccent: Colors.fgRecord
            onToggled: Recorder.toggle()

            // Links schaltet die Aufnahme, rechts sitzen die beiden Schalter
            TapHandler {
                enabled: !root.menuOver
                id: recordTap

                onTapped: {
                    if (recordTile.compact || recordTap.point.position.x < recordTile.width - 86)
                        Recorder.toggle();
                }
            }

            // Modus und Ton. Beide gelten ab der naechsten Aufnahme – waehrend
            // einer laufenden bekommt gpu-screen-recorder nichts mehr gesagt,
            // deshalb sind sie dann ausgegraut.
            Row {
                anchors {
                    right: parent.right
                    rightMargin: 8
                    verticalCenter: parent.verticalCenter
                }
                visible: !recordTile.compact
                spacing: 6

                MiniButton {

                    blocked: root.menuOver
                    bg: recordTile.controlColor
                    bgHover: recordTile.controlHover
                    fg: recordTile.fg
                    // Vollbild = fokussierter Monitor, Bereich = Rahmen mit slurp
                    enabled: !Recorder.active
                    icon: Recorder.region ? "screenshot_region" : "fullscreen"
                    onTapped: Recorder.region = !Recorder.region
                }

                MiniButton {

                    blocked: root.menuOver
                    bg: recordTile.controlColor
                    bgHover: recordTile.controlHover
                    fg: recordTile.fg
                    // Desktop-Ton (default_output), nicht das Mikrofon
                    enabled: !Recorder.active
                    icon: Recorder.sound ? "volume_up" : "volume_off"
                    onTapped: Recorder.sound = !Recorder.sound
                }
            }
        }
    }

    Component {
        id: screenshotComponent

        Tile {
            id: shotTile

            tapEnabled: false   // Ausloesen macht der bewachte TapHandler unten

            // Modus wie bei der Aufnahme-Kachel: die Knoepfe rechts waehlen,
            // die Kachel selbst loest aus (links tippen)
            property bool region: false
            property bool delayed: false

            icon: "screenshot"
            title: "Screenshot"
            subtitle: root.shotFeedback !== "" ? root.shotFeedback
                      : shotTile.region ? "Bereich wählen · Zwischenablage"
                      : shotTile.delayed ? "Vollbild · in 5 s"
                      : "Vollbild · sofort · Zwischenablage"
            // Waehrend des Countdowns leuchtet die Kachel auf
            active: root.shotCountdown > 0

            TapHandler {
                id: shotTap

                onTapped: {
                    if (shotTile.compact || shotTap.point.position.x < shotTile.width - 90)
                        root.takeScreenshot(shotTile.region, shotTile.delayed);
                }
            }

            Row {
                anchors {
                    right: parent.right
                    rightMargin: 8
                    verticalCenter: parent.verticalCenter
                }
                visible: !shotTile.compact
                spacing: 6

                MiniButton {
                    bg: shotTile.controlColor
                    bgHover: shotTile.controlHover
                    fg: shotTile.fg
                    // Vollbild = fokussierter Monitor, Bereich = Rahmen mit slurp
                    icon: shotTile.region ? "screenshot_region" : "fullscreen"
                    onTapped: shotTile.region = !shotTile.region
                }

                MiniButton {
                    bg: shotTile.controlColor
                    bgHover: shotTile.controlHover
                    fg: shotTile.fg
                    // 5 Sekunden Vorlauf, um Menues aufzubekommen
                    icon: shotTile.delayed ? "timer" : "photo_camera"
                    onTapped: shotTile.delayed = !shotTile.delayed
                }
            }
        }
    }

    Component {
        id: dndComponent

        Tile {
            icon: Notifications.dnd ? "notifications_off" : "notifications_active"
            title: "Nicht stören"
            subtitle: Notifications.dnd ? "An · Nachrichten kommen still" : "Aus"
            active: Notifications.dnd
            onToggled: Notifications.toggleDnd()
        }
    }

    Component {
        id: lockComponent

        // Action-Knopf ohne Zustand – deshalb bleibt active aus
        CircleToggle {
            icon: "lock"
            active: false
            onToggled: Quickshell.execDetached([Quickshell.env("HOME") + "/.config/dynamic-island/scripts/lock.sh"])
        }
    }

    Component {
        id: volumeComponent

        LevelSlider {
            title: I18n.tr("Lautstärke")
            icon: Audio.muted ? "volume_off"
                               : Audio.volume >= 0.5 ? "volume_up" : "volume_down"
            value: Audio.volume
            accent: Audio.muted ? Colors.error : Colors.primary
            foreground: Audio.muted ? Colors.fgError : Colors.fgPrimary
            detailsAvailable: true
            iconClickable: true
            onAdjusted: value => Audio.setVolume(value)
            onDetailsRequested: root.openAudio()
            onIconClicked: Audio.toggleMute()
        }
    }

    // Mikrofon: Eingangspegel des gewaehlten Eingabegeraets. Klick aufs
    // Symbol schaltet stumm, der Pfeil oeffnet die Geraeteauswahl.
    Component {
        id: micComponent

        LevelSlider {
            title: I18n.tr("Mikrofon")
            icon: Audio.sourceMuted ? "mic_off" : "mic"
            value: Audio.sourceVolume
            accent: Audio.sourceMuted ? Colors.error : Colors.secondary
            foreground: Audio.sourceMuted ? Colors.fgError : Colors.fgSecondary
            detailsAvailable: true
            iconClickable: true
            onAdjusted: value => Audio.setSourceVolume(value)
            onDetailsRequested: root.openAudio()
            onIconClicked: Audio.toggleSourceMute()
        }
    }

    // Energieprofil (power-profiles-daemon): Klick oeffnet ein Dropdown mit
    // Sparen / Ausgewogen / Leistung. Aktiv (Akzentflaeche) ausser im
    // Standardprofil "Ausgewogen".
    Component {
        id: powerComponent

        // Nur mit Systemakku waehlbar (Laptop) – am Desktop gesperrt und
        // gedimmt, mit Hinweis statt Profilname
        Tile {
            id: powerTile

            readonly property var current: Power.profiles.find(p => p.value === Power.profile) ?? Power.profiles[1]
            readonly property bool usable: Power.hasSystemBattery
            // Ohne Leistungsprofil (Treiber bietet keins) nur die beiden anderen
            readonly property var choices: Power.hasPerformance ? Power.profiles
                : Power.profiles.filter(p => p.value !== PowerProfile.Performance)

            icon: current.icon
            title: I18n.tr("Energie")
            subtitle: usable ? current.label : I18n.tr("Nur mit Akku")
            active: usable && Power.profile !== PowerProfile.Balanced
            tapEnabled: usable
            opacity: usable ? 1 : 0.45
            trailing: usable ? 38 : 0
            onToggled: root.toggleMenu("power")

            // Pfeil als Hinweis aufs Dropdown – die ganze Kachel oeffnet es
            Rectangle {
                anchors {
                    right: parent.right
                    rightMargin: 8
                    verticalCenter: parent.verticalCenter
                }
                visible: !powerTile.compact && powerTile.usable
                width: 34
                height: 34
                radius: 17
                color: root.powerMenuOpen ? powerTile.controlHover : powerTile.controlColor

                Behavior on color {
                    ColorAnimation { duration: 140 }
                }

                Text {
                    anchors.centerIn: parent
                    text: root.powerMenuOpen ? "expand_less" : "expand_more"
                    font.family: "Material Symbols Outlined"
                    font.pixelSize: 18
                    color: powerTile.fg
                }
            }

            TileMenu {
                id: powerMenuPanel

                Component.onCompleted: root.powerMenu = powerMenuPanel
                Component.onDestruction: {
                    if (root.powerMenu === powerMenuPanel)
                        root.powerMenu = null;
                    root.powerMenuHovered = false;
                }

                visible: root.powerMenuOpen
                anchors {
                    top: parent.bottom
                    topMargin: 4
                    right: parent.right
                    rightMargin: 10
                }
                entries: powerTile.choices.map(p => ({
                    text: p.label,
                    icon: p.icon,
                    current: Power.profile === p.value,
                    action: () => Power.setProfile(p.value)
                }))
                onHoveredChanged: root.powerMenuHovered = hovered
                onPicked: root.powerMenuOpen = false
            }
        }
    }

    Component {
        id: brightnessComponent

        LevelSlider {
            title: I18n.tr("Helligkeit")
            icon: "brightness_6"
            value: Brightness.valueFor(root.monitorName)
            accent: value > 0.5
                    ? Colors.alpha(Colors.primary, 0.78) : Colors.primaryDim
            foreground: value > 0.5 ? Colors.fgPrimary : Colors.fgBackground
            enabled: Brightness.readyFor(root.monitorName)
            opacity: enabled ? 1 : 0.5
            onAdjusted: value => Brightness.setValueFor(root.monitorName, value)
        }
    }

    // ---------- Bearbeiten: Zuruecksetzen / Entfernen ----------
    Loader {
        Layout.fillWidth: true
        active: root.editable
        visible: active && root.edit.editing

        sourceComponent: EditHeader {
            edit: root.edit
        }
    }

    // ---------- Die Reihen aus QuickLayout.rows ----------
    // Im Bearbeitungsmodus bekommt das Raster einen Rahmen (frame); im Modus
    // "Layout" weicht es den Reihen-Bloecken.
    Rectangle {
        id: frame

        Layout.fillWidth: true
        implicitHeight: (root.edit.layoutMode ? blocks.implicitHeight : grid.implicitHeight) + root.framePad * 2
        radius: 20
        color: root.edit.editing ? Colors.alpha(Colors.fgSurface, 0.04) : "transparent"
        border.width: root.edit.editing ? 1 : 0
        border.color: Colors.alpha(Colors.outline, 0.25)
        // Beim Ziehen ueber die Ablage darunter liegen: dort wohnt der Geist
        z: root.edit.dragging ? 5 : 0

        Behavior on color {
            ColorAnimation { duration: 160 }
        }

        // Tippen neben die Kacheln hebt die Wahl auf
        TapHandler {
            enabled: !root.menuOver && (root.edit.editing)
            onTapped: root.edit.selectedId = ""
        }

        ColumnLayout {
            id: grid

            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                margins: root.framePad
            }
            spacing: root.spacing
            visible: !root.edit.layoutMode

            Repeater {
                id: rowsRepeater

                // Nur die Anzahl als Modell: ein neues rows-Array (jede
                // Aenderung) baut so nicht alle Kacheln neu, die Plaetze
                // lesen ihren Eintrag selbst und laden nur bei neuer ID
                model: QuickLayout.rows.length

                RowLayout {
                    id: tileRow

                    required property int index
                    // Array von { id, span }; id "_" = Luecke
                    readonly property var entries: QuickLayout.rows[tileRow.index] ?? []
                    readonly property var starts: QuickLayout.columnsOf(tileRow.entries)

                    readonly property alias slots: slotRepeater

                    Layout.fillWidth: true
                    spacing: root.gridSpacing
                    readonly property var ids: tileRow.entries.map(t => t.id)
                    // Reihe mit offenem Dropdown ueber die darunter liegenden heben
                    z: (root.sleepMenuOpen && tileRow.ids.includes("nosleep"))
                       || (root.vpnMenuOpen && tileRow.ids.includes("vpn"))
                       || (root.powerMenuOpen && tileRow.ids.includes("power")) ? 100 : 0

                    Repeater {
                        id: slotRepeater

                        model: tileRow.entries.length

                        // Eingebaute Kacheln kommen aus tileComponents, Plugin-Kacheln
                        // ("<plugin>.<kachel>") als QML-Datei aus Plugins.tiles – die
                        // bekommt `plugin` (Kontext) und, wenn sie es kennt, `tileId`
                        // (QuickTile in modules/widgets hat beides).
                        Loader {
                            id: slot

                            required property int index
                            readonly property var modelData: tileRow.entries[slot.index] ?? ({ id: "", span: 1 })

                            readonly property string tileId: slot.modelData.id
                            readonly property bool isGap: slot.tileId === QuickLayout.gap
                            // Nur der Pfad als Abhaengigkeit: Plugins.tiles wird bei
                            // jeder Plugin-Aenderung neu gebaut, die Kachel soll aber
                            // nur neu laden, wenn ihre Datei wechselt
                            readonly property string pluginUrl: Plugins.tiles[slot.tileId]?.url ?? ""

                            Layout.fillWidth: false
                            // Beim Ziehen am Griff zeigt der Platz die neue Breite live
                            readonly property int shownSpan: root.shownSpan(tileRow.entries, slot.index)

                            Layout.preferredWidth: root.cellWidth(slot.shownSpan)
                            Layout.preferredHeight: slot.item?.implicitHeight ?? 60
                            // Die gezogene Kachel bleibt blass zurueck, der Geist wandert
                            opacity: root.edit.dragId === slot.tileId ? 0.35 : 1
                            // Eine ganz aufgebrauchte Luecke nimmt keinen Platz mehr
                            visible: slot.shownSpan > 0
                            // Ring und Griff der gewaehlten Kachel ragen in die Luecke –
                            // ueber die Nachbarn heben
                            z: root.edit.selectedId === slot.tileId ? 2 : 0

                            Behavior on opacity {
                                NumberAnimation { duration: 120 }
                            }

                            // Tastatur-Markierung sitzt in der jeweiligen Kachel
                            // (Tile/CircleToggle/LevelSlider/QuickTile): eigene
                            // Kinder eines Loaders werden nicht mitgerendert.
                            // Gesetzt wird sie in root.updateKeyboardFocus().

                            // Bearbeitungs-Schicht ueber der Kachel (nur eingebettet):
                            // langer Druck, Auswahl-Ring, Griff, Ziehen – und im Modus
                            // schluckt sie jede Eingabe, damit die Kachel nicht schaltet
                            Loader {
                                anchors.fill: parent
                                z: 1
                                active: root.editable && !slot.isGap

                                sourceComponent: TileEditOverlay {
                                    edit: root.edit
                                    tileId: slot.tileId
                                    span: slot.modelData.span
                                    step: root.unit + root.gridSpacing
                                }
                            }

                            function rebuild(): void {
                                if (slot.pluginUrl !== "")
                                    slot.setSource(slot.pluginUrl, { plugin: Plugins.tiles[slot.tileId].plugin });
                                else
                                    slot.sourceComponent = slot.isGap ? gapCells : root.tileComponents[slot.tileId] ?? null;
                            }

                            Component.onCompleted: slot.rebuild()
                            // Neue Kachel auf diesem Platz (Reihe umgestellt): nach dem
                            // Binding neu laden, nicht mitten drin (sonst Binding-Schleife)
                            onTileIdChanged: Qt.callLater(slot.rebuild)
                            onPluginUrlChanged: slot.rebuild()
                            onLoaded: {
                                if (slot.item && "blocked" in slot.item)
                                    slot.item.blocked = Qt.binding(() => root.menuOver);
                                if (slot.pluginUrl !== "" && slot.item && "tileId" in slot.item)
                                    slot.item.tileId = slot.tileId.slice(slot.tileId.indexOf(".") + 1);
                                if (slot.item)
                                    root.slotItems[slot.tileId] = slot.item;
                                Qt.callLater(root.updateKeyboardFocus);
                            }
                            onStatusChanged: {
                                if (slot.status === Loader.Error) {
                                    console.warn(`Kachel ${slot.tileId}: ${slot.pluginUrl} laedt nicht`);
                                    slot.sourceComponent = brokenTile;
                                }
                            }

                            // Luecke: im Editor je Spalte eine Blase, sonst leer
                            Component {
                                id: gapCells

                                Row {
                                    spacing: root.gridSpacing

                                    Repeater {
                                        model: root.editable ? slot.shownSpan : 0

                                        CellBubble {
                                            required property int index

                                            width: root.cellWidth(1)
                                            edit: root.edit
                                            rowIndex: tileRow.index
                                            column: (tileRow.starts[slot.index] ?? 0) + index
                                        }
                                    }
                                }
                            }

                            // Ersatz fuer eine Plugin-Kachel, deren QML-Datei nicht
                            // laedt – das Raster behaelt seinen Platz, und man sieht,
                            // welche Kachel es ist
                            Component {
                                id: brokenTile

                                Tile {
                                    icon: "error"
                                    title: Plugins.tiles[slot.tileId]?.label ?? slot.tileId
                                    subtitle: I18n.tr("Kachel lädt nicht")
                                    active: false
                                    tapEnabled: false
                                    opacity: 0.6
                                }
                            }
                        }
                    }

                    // Editor: der freie Rest der Reihe als Blasen. Breitenziehen
                    // zaehlt mit der Vorschau-Breite, die Blasen weichen live.
                    Repeater {
                        id: restCells

                        readonly property int used: tileRow.entries.reduce(
                            (sum, t, i) => sum + root.shownSpan(tileRow.entries, i), 0)

                        model: root.editable ? Math.max(0, QuickLayout.columns - restCells.used) : 0

                        CellBubble {
                            required property int index

                            edit: root.edit
                            Layout.preferredWidth: root.cellWidth(1)
                            Layout.preferredHeight: 54
                            Layout.alignment: Qt.AlignVCenter
                            rowIndex: tileRow.index
                            column: restCells.used + index
                        }
                    }

                    // Rest der Reihe bleibt frei
                    Item {
                        Layout.fillWidth: true
                    }
                }
            }
        }

        // Modus "Layout": Reihen als Bloecke
        Loader {
            id: blocks

            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                margins: root.framePad
            }
            active: root.edit.layoutMode
            visible: active

            sourceComponent: RowBlocks {}
        }

        // Geist und Markierung beim Ziehen
        Loader {
            anchors.fill: parent
            active: root.editable && root.edit.dragging

            sourceComponent: DragOverlay {
                edit: root.edit
            }
        }
    }

    // ---------- Bearbeiten: Ablage "Verfuegbar" ----------
    Loader {
        id: available

        Layout.fillWidth: true
        active: root.editable
        visible: active && root.edit.tilesMode

        sourceComponent: EditAvailable {
            edit: root.edit
        }
    }

    // ---------- Ansicht-Pille ----------
    Loader {
        Layout.fillWidth: true
        active: root.editable
        visible: active

        sourceComponent: EditFooter {
            edit: root.edit
        }
    }
}
