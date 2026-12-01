# HYPR Connect — Integrationsplan

Stand: 2026-12-01 · Repository: `bened11s/Hyprland-Rice` · Quickshell 0.3.2

Dieses Dokument ist Phase 1 des Master-Prompts: Audit des tatsächlichen
Repositories und daraus abgeleiteter Integrationsplan. Es erfindet keine
Pfade oder APIs — alle genannten Dateien existieren im Arbeitsbaum.

## 1. Audit: wie die Rice tatsächlich gebaut ist

### Shell und Fenster

| Bereich | Datei | Befund |
|---|---|---|
| Einstieg | `config/quickshell/dynamic-island/shell.qml` | `ShellRoot` instanziiert `Wallpaper`, `Bar`, `Osd`, `SettingsWindow`, `MonitorWindow`, `Lock`, `IdleDim`, `ScreenshotOverlay`; `IpcHandler target: "shell"` |
| Leiste | `modules/bar/Bar.qml` | Drei Layouts über `Config.appearance.layout`: `insel`, `notch`, `leiste`. Im Leisten-Layout tragen `BarStats`, `BarClock`, `StatusBar`, `Settings` (`alignRight`) die Oberfläche; die Notch ist nur bei Launcher/Datum/Auth sichtbar (`Bar.qml:391`) |
| Dynamic Island | `modules/bar/components/notch/Notch.qml` | Eingeklappt: Workspaces links, Uhr mittig, `compactRight` rechts (KI-Knopf, Aufnahme-Punkt, Nachrichten-Zähler, Datum/Visualizer). Breite der Seiten wird aus `compactLeft`/`compactRight.implicitWidth` berechnet — ein zusätzliches Element in `compactRight` verbreitert die Notch automatisch |
| Notch-Ansichten | `LauncherState.mode`, Loader in `Notch.qml:1461 ff.` | `apps`, `wallpaper`, `theme`, `power`, `keys`, `clipboard`, `media`, `control`, `notifications`, `system`, `plugin`; Plugin-Ansichten laufen über `mode === "plugin"` + `LauncherState.pluginView` |
| Untermenü-Gerüst | `modules/launcher/ViewPanel.qml` | Titelzeile + Inhalt, `contentWidth/contentHeight/maxContentHeight`; wird von Medien/Steuerung/System genutzt |
| Schnelleinstellungen | `modules/bar/components/settings/Settings.qml` + `SettingsTiles.qml` | Die Karte lädt Kacheln aus `QuickLayout.rows`; Plugin-Kacheln kommen als `<plugin>.<tile>` über `Plugins.tiles` → `QuickLayout.extraTiles` |
| Kachel-Layout | `modules/services/config/QuickLayout.qml`, Defaults in `Config.qml:873` und `config/dynamic-island/shell.example.json` | Kachel-IDs (`wifi`, `bluetooth`, …) plus Plugin-Kacheln; unbekannte IDs fallen beim Parsen raus und kommen beim Nachladen zurück |
| Einstellungen | `modules/settings/SettingsWindow.qml`, `SettingsCard.qml`, `SettingsState.qml` | Gruppen aus `Config.meta`; Plugin-Gruppen als `plugin:<id>`; eigene Plugin-Seite über Manifest `pages` (`SettingsState.openPage` / IPC `settings page`) |
| Design | `Colors.qml`, `Appearance.qml`, `modules/settings/GroupCard.qml`, `QuickTile.qml` | Material-You-Farben, `Colors.alpha(Colors.fgSurface, 0.04)` als Kartenfläche, Radius 16, `Appearance.fadeDuration`/`morphDuration`, Material Symbols |

### Plugin-System (api 1)

- Ein Plugin ist ein Ordner `plugins/<id>/` mit `plugin.json`.
  `Main.qml` läuft als Dienst, solange das Plugin an ist.
- Beiträge: `tiles` (Schnellkacheln), `panels.notch` (eigene Notch-Ansicht),
  `pages` (eigene Seite im Einstellungsfenster), `settings` (automatisch
  gerenderte Zeilen), `keybinds`, `builtin`.
- Zustand: `~/.config/dynamic-island/plugins.json`; Einstellungen über
  `plugin.set(key, value)`.
- Kontext: `plugin.main`, `plugin.settings`, `plugin.url(rel)`,
  `plugin.statePath/cachePath`, `plugin.id`.
- Verträge sind dokumentiert in `plugins/README.md` (Abschnitte „Tiles",
  „Notch views", „Sections", „Main.qml").
- `builtin: true` markiert mitgelieferte Plugins (bisher nur `desktop`);
  sie lassen sich nur ein-/ausschalten, nicht entfernen.

### IPC und externe Prozesse

- `Quickshell.Io` in 0.3.2 bietet `Process`, `FileView`, `StdioCollector` —
  **keinen Socket-Typ** (`/usr/lib/qt6/qml/Quickshell/Io/qmldir`).
- Bestehende Muster: `Process` + `StdioCollector` für kurze Kommandos
  (`plugins/weather/Main.qml`), `FileView { watchChanges: true }` für
  beobachteten Zustand (`Config.qml`, `Plugins.qml`, `Scenes.qml`).
- `IpcHandler`-Ziele: u. a. `shell`, `settings`, `plugins`, `system`,
  `notifications`, `bluetooth`.
- Clipboard-Dienst existiert bereits: `modules/services/clipboard/Clipboard.qml`
  (Verlauf, `wl-paste`); Hybrid-Clipboard, `wl-copy`/`wl-paste` sind im System.

### Rust

- Workspace: `config/dynamic-island/rust/Cargo.toml`
  (Mitglieder: `idle-helper`, `bluetooth-agent`, `common`, `cli`, `looks`).
  Edition 2024, `tokio`, `serde_json`, `zbus` als Workspace-Deps.
- Build: `cargo build --release -p <crate>`; Binaries landen in
  `config/dynamic-island/bin/` (das Verzeichnis ist im Repo).
- Toolchain vorhanden: Rust 1.98, `protoc` installiert, crates.io erreichbar.

### Werkzeuge im System

- `qrencode` vorhanden (QR-PNG für Pairing).
- `hyprctl`, `qs`, `nmcli`, `wl-copy`/`wl-paste` vorhanden.
- Kein permanenter Daemon für Connect — wird neu gebaut.

## 2. Architekturentscheidungen

1. **HYPR Connect ist ein Builtin-Plugin** (`plugins/connect/`), keine
   zweite Anwendung und keine eigene Shell. Damit sind Aktivierung,
   Kachel, Notch-Ansicht, Einstellungsseite und Tastenkuerzel genau die
   vorhandenen Plugin-Wege; die Rice bleibt unverändert optisch.
2. **UI = QML**, ausschließlich bestehende Bausteine: `QuickTile`,
   `ViewPanel`-Anmutung (eigene Titelzeile), `Surface`-Optik, `Colors`,
   `Appearance`, Material Symbols, `GroupCard`-Kartenstil.
3. **Netzwerk-Core = Rust** als Workspace-Mitglied `connect/`
   (Binaries `hypr-connectd` und `hypr-connect`), keine eigene GUI.
4. **IPC ohne neuen Socket-Typ in QML**:
   - Kommandos: `Process` ruft `hypr-connect ctl …` (kurzlebig, nur bei
     Aktionen).
   - Ereignisse/Zustand: Daemon schreibt atomar
     `~/.local/state/hypr-connect/state.json`; QML liest per
     `FileView { watchChanges: true }`. Fortschritt wird gedrosselt
     (max. ~4 Schreibvorgänge/s), keine Poll-Schleifen.
   - Der Zustandsread ist reine Anzeige; Befehle sind explizit.
5. **Transport**: QUIC (quinn + rustls), ALPN `hypr-connect/1`.
   Direct = QUIC im LAN nach mDNS-Fund; Relay = QUIC zum selbst gehosteten
   `hypr-connect-relay`, der nur opaque, Ende-zu-Ende-verschlüsselte Frames
   weiterleitet und nichts speichert.
6. **Vertrauen**: Geräteidentität = Ed25519-Schlüsselpaar
   (`~/.local/state/hypr-connect/identity.json`, 0600). Pairing per QR mit
   Geräte-ID, Public-Key-Fingerprint, Host/Port und kurzlebigem Code;
   danach Pin des Gegenübers in `devices.json`. Kein Passwort, kein
   selbstgebautes Krypto-Verfahren — TLS 1.3 + geprüfte Bibliotheken.
7. **Protokoll**: Protobuf (`proto/hypr_connect.proto`), Nachrichten
   versioniert, `msg_id` + Session-Nonce + Zähler gegen Replay.
8. **Ressourcen**: mDNS-Browse nur bei aktivem Connect; Daemon schläft,
   wenn nichts passiert; Dateitransfer läuft in eigenen Tasks und blockiert
   die Shell nicht.

## 3. Dateikarte

### Phase 2 — UI (dieser Schritt)

| Datei | Zweck |
|---|---|
| `plugins/connect/plugin.json` | Manifest: Kachel, Notch-Ansicht, Settings-Seite, Einstellungen, Keybind |
| `plugins/connect/Main.qml` | Dienst mit Mock-Zustand (Geräte, Transfer, Pairing, Relay, Clipboard); Schnittstelle für Phase 3 |
| `plugins/connect/Tile.qml` | Schnellkachel: Master-Schalter, Gerätezahl, Transfer-Fortschritt; Klick öffnet Panel |
| `plugins/connect/NotchView.qml` | Kompaktes Gerätepanel in der Notch |
| `plugins/connect/SettingsPage.qml` | Geräteverwaltung, Modus, Relay, Berechtigungen, Verlauf |
| `modules/bar/components/notch/ConnectBadge.qml` | Status in der eingeklappten Notch (Geräte/Transfer/Fehler) |
| `modules/bar/components/leiste/ConnectPill.qml` | Statuspille im Leisten-Layout |
| `modules/bar/components/notch/Notch.qml` | Badge in `compactRight` einhängen |
| `modules/bar/Bar.qml` | Leisten-Pille einhängen |
| `modules/services/config/QuickLayout.qml`, `Config.qml`, `shell.example.json` | Kachel `connect.status` in die Vorgaben |
| `i18n/en.js` | englische Texte der neuen Oberfläche |

Mock-Daten sind bewusst als solche markiert (`main.mock === true`), damit
Phase 3 nur die Datenquelle tauscht und die UI unverändert bleibt.

### Phase 3 — Linux-Core

```
config/dynamic-island/rust/connect/
  Cargo.toml
  build.rs                 # prost-build aus proto/
  proto/hypr_connect.proto
  src/main.rs              # hypr-connectd + `ctl`-Subkommandos
  src/state.rs             # state.json atomar schreiben, drosseln
  src/ipc.rs               # ctl-Kommandos, Antwort-JSON
  src/identity.rs          # Ed25519-Identität, Fingerprint
  src/discovery.rs         # mdns-sd
  src/transport.rs         # quinn/rustls, Pinning
  src/transfer.rs          # chunked streams, Fortschritt, Abbruch
  src/clipboard.rs         # wl-paste/wl-copy, Loop-Schutz
  src/relay.rs             # Relay-Client
  src/protocol.rs          # Envelope, Replay-Schutz
```

### Phase 4–7

- Pairing-Rendezvous, QR-Erzeugung (Rust, `qrcode`), Schlüsselwiderruf.
- Direkter Transfer + Fortschritt + Benachrichtigung.
- Clipboard/Text/Links, Benachrichtigungs- und Medien-Sync (nur bei
  ausdrücklich erteilter Berechtigung).
- Relay-Server (`hypr-connect-relay`) + Fallback-Logik + Deployment-Doku.

### Phase 8 — Android

Kotlin-App mit demselben `.proto`, QUIC (z. B. cronet/quic-kt), QR-Scan,
identische Pairing- und Berechtigungslogik. Kein Code in diesem Repo.

## 4. UI-Verhalten

**Dynamic Island (eingeklappt)**

- Badge rechts in `compactRight`: Symbol `devices`, Gerätezahl, kleiner
  Fortschrittsring bei Transfer; rot bei Fehler. Nur sichtbar, wenn Connect
  an ist und es etwas zu zeigen gibt.
- Klick öffnet `plugins/connect/NotchView.qml`.

**Quick Settings**

- Kachel `connect.status`: aktiv = Connect an; Untertitel = „2 Geräte" /
  „Überträgt 1 Datei"; Klick toggelt, langes Ziel (eigener Tap) öffnet das
  Panel. Kachel erscheint in der Vorgabe neben WLAN/Bluetooth.

**Notch-Panel**

- Kopf: Statuspunkt, „HYPR Connect", Modus-Chip (Direct/Relay/Aus).
- Gerätezeilen: Name, Verbindung, Akku (falls vorhanden), Aktionen
  „Datei senden", „Clipboard", „Mehr" (führt in die Einstellungsseite).
- Ohne Geräte: ruhiger Leerzustand + „Gerät koppeln".
- Pairing: QR-Code (echtes PNG via `qrencode`, URI kommt später vom Core)
  und 6-stelliger Code.
- Laufender Transfer: Dateiname, Fortschrittsbalken, Tempo, Abbrechen.
- Fußzeile: kompakte Schalter für Clipboard, Benachrichtigungen, Medien.

**Einstellungsseite**

- Karten im `GroupCard`-Stil: Geräte (umbenennen/entfernen/widerrufen),
  Verbindung (Modus, Relay-URL), Funktionen (einzeln), Berechtigungen je
  Gerät, Übertragungsverlauf (löschen).
- Sensible Aktionen (Gerät entfernen, Schlüssel widerrufen, Verlauf
  löschen) mit Rückfrage.

## 5. Qualitätssicherung je Phase

1. `qs -p config/quickshell/dynamic-island` (zweite Instanz) starten und
   `log.qslog` auf QML-Fehler prüfen.
2. `python3 config/quickshell/dynamic-island/i18n/check.py` (fehlende
   englische Texte).
3. Sichtprüfung per `grim` (Notch, Leiste, Kachel, Panel, Seite).
4. Phase 3+: `cargo build --release`, `cargo test`, `hypr-connect ctl
   status`, Zustandsdatei prüfen, zwei lokale Instanzen für Transfer-Test.
5. Bestehende Shell-Funktionen (Launcher, Steuerung, WLAN/BT) nach jeder
   Phase gegenprüfen; keine bestehenden Bindings entfernen.

## 6. Offene Punkte / Grenzen

- Quickshell 0.3.2 hat keinen Socket-Client → Zustandsdatei-Watcher statt
  Push-Socket. Latenz ist inotify-basiert (ms-Bereich), Last minimal.
- Ein echter Zwei-Geräte-Test (QUIC, mDNS) ist auf diesem Rechner nur mit
  zwei Prozessen/Containern möglich; Direct-Transfer wird lokal gegen den
  eigenen Daemon getestet, echtes LAN-Pairing braucht ein zweites Gerät.
- Android bleibt Phase 8 und ist nicht Teil dieses Repos.

## 7. Umsetzungsstand

**Phase 1 und 2 (Commit `fb15513`)**

- Audit und Architekturentscheidungen in diesem Dokument.
- Eingebettetes Plugin `plugins/connect/` mit Kacheln für Status,
  Clipboard und Pairing, Notch-Panel und Einstellungsseite.
- Status in Dynamic Island (`ConnectBadge`) und Leiste (`ConnectPill`).
- Standard-Kacheln in `quick.rows`; Demo-Daten zunächst im QML-Modell.

**Phase 3 (Rust-Core und Zustands-IPC)**

- Workspace-Member `config/dynamic-island/rust/connect`:
  `hypr-connectd` (Daemon) und `hypr-connect` (CLI), keine eigene UI.
- Ed25519-Identität unter `~/.local/state/hypr-connect/identity.json`
  (0600), Zustand atomar in `state.json` (0600).
- Unix-Socket-IPC `ctl …`; QML liest `state.json` per `FileView`
  (`watchChanges`), schreibt nur über das CLI. Kein Polling.
- Protobuf-Schema mit `msg_id`, Session-Nonce und Zähler als
  Replay-Schutz; QUIC/ALPN `hypr-connect/1` für Phase 4/5 vorbereitet.
- Demo-Daten nur auf Befehl: `hypr-connect ctl demo`; `ctl reset`
  entfernt sie wieder. Die ausgelieferte UI startet leer.

Wichtige Befehle:

```sh
hypr-connect ctl status
hypr-connect ctl start | stop | toggle
hypr-connect ctl set-mode auto|direct|relay
hypr-connect ctl pair | cancel-pair
hypr-connect ctl demo | reset
```

Noch nicht umgesetzt (Phasen 4–8): mDNS-Discovery, echter
Pairing-Handshake mit Schlüssel-Pinning, QUIC-Transport und Dateitransfer,
Clipboard-Sync über das Netz, Relay-Server/Fallback, Android-App.
