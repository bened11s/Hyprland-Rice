# Hyprland-Rice — Dynamic Island

[English](README.md) · **Deutsch**

> [!WARNING]
> **KI-Hinweis:** Ein grosser Teil dieses Repos — die Quickshell-Oberflaeche,
> die CLI, das Installationsskript und auch diese README — wurde mit KI
> (Claude Code) geschrieben. Ich nutze das selbst taeglich, aber es ist ein
> Hobby-Projekt ohne Review durch Dritte. Das Installationsskript fasst dein
> System an (Symlinks, Verzeichnisse, Farbschema-Dateien fuer GTK/Qt/btop/
> Discord) — lies es durch, bevor du es laufen laesst.

Meine persoenliche Hyprland-Konfiguration mit eigener Quickshell-Oberflaeche
("dynamic-island"): eine schwarze Notch oben in der Mitte, die sich zu
Medien-Player, Schnelleinstellungen, App-Menue, Systemmonitor, Wallpaper- und
Theme-Auswahl aufklappt. Die Farben folgen dem Wallpaper (Material You), und
jedes Wallpaper kann eigene Desktop-Widgets haben. Dazu kommt die CLI
`dynamic-island` fuer Farbschemata, Wallpaper, Screenshots und Aufnahmen.

Das ist die Config genau so, wie sie auf meinen Rechnern laeuft — inklusive
zwei Profilen, die Shells brauchen, die hier nicht drin sind (siehe [Profile](#profile)).

Die Oberflaeche spricht **Englisch** (Vorgabe) und **Deutsch** — umschalten
unter Einstellungen > Sprache & Region.

![Desktop mit Notch, Uhr- und Visualiser-Widget](docs/screenshots/desktop.jpg)

<table>
  <tr>
    <td width="50%"><img src="docs/screenshots/medien.jpg" alt="Medien-Panel"><br><sub><b>Medien</b> — Cover, Songtext, Warteschlange (ueber die Notch)</sub></td>
    <td width="50%"><img src="docs/screenshots/steuerung.jpg" alt="Steuerung"><br><sub><b>Steuerung</b> — Schnelleinstellungen wie bei Android (<code>SUPER + A</code>)</sub></td>
  </tr>
  <tr>
    <td><img src="docs/screenshots/launcher.jpg" alt="App-Menue"><br><sub><b>App-Menue</b> — <code>&gt;</code> fuer Aktionen (<code>SUPER</code>)</sub></td>
    <td><img src="docs/screenshots/system.jpg" alt="System"><br><sub><b>System</b> — CPU, GPU, RAM, Temperaturen (<code>SUPER + I</code>)</sub></td>
  </tr>
  <tr>
    <td><img src="docs/screenshots/wallpaper.jpg" alt="Wallpaper-Auswahl"><br><sub><b>Wallpaper</b> — Farbschema folgt dem Bild</sub></td>
    <td><img src="docs/screenshots/themes.jpg" alt="Theme-Auswahl"><br><sub><b>Themes</b> — fertige und generierte Schemata</sub></td>
  </tr>
</table>

![Tastenkuerzel-Uebersicht](docs/screenshots/tastenkuerzel.jpg)
<sub><b>Tastenkuerzel-Uebersicht</b> (<code>SUPER + K</code>) — live aus Hyprland, Klick fuehrt aus, <code>Strg + E</code> oeffnet den Editor in den Einstellungen</sub>

## Installieren

```sh
git clone https://github.com/Gamecat-HD/Hyprland-Rice.git
cd Hyprland-Rice
./install.sh --install-deps
```

`config/` im Repo spiegelt `~/.config`. Das Skript verteilt daraus `hypr/`,
`quickshell/dynamic-island/` und `dynamic-island/` nach `~/.config` —
standardmaessig als Symlinks, damit ein
`git pull` im Klon sofort gilt. Was dort schon liegt, wandert vorher nach
`~/backups/`, nichts wird geloescht. Ausserdem kopiert es die mitgelieferten
Wallpaper nach `~/Pictures/Wallpapers` (vorhandene Dateien bleiben) und
erzeugt daraus das erste Farbschema. Fuer das durchsichtige Terminal legt es
`config/kitty/dynamic-island.conf` nach `~/.config/kitty/` und haengt an deine
`kitty.conf` einen markierten `include`-Block an (deine Datei bleibt sonst
unangetastet; eigene Werte unter dem Block gewinnen).

Danach:

```sh
hyprctl reload            # Hyprland liest die neue Config
dynamic-island shell -d   # Shell starten
```

Wo der Klon liegt, ist egal.

### NixOS

Ganz ohne Klon. In der eigenen System-Flake (nixos-unstable, x86_64):

```nix
inputs.rice = {
  url = "github:Gamecat-HD/Hyprland-Rice";
  inputs.nixpkgs.follows = "nixpkgs";
};

# `rice` bei den outputs-Argumenten ergaenzen, dann in der modules-Liste des nixosSystem:
rice.nixosModules.default
{ rice.users = [ "dein-benutzer" ]; }
```

Nach `nixos-rebuild switch` in der Hyprland-Sitzung anmelden — Pakete, Dienste,
Schriften und Configs sind da. Was im Weg lag, liegt in `~/backups/`. Den
Login-Screen richtest du selbst ein oder nimmst meinen:

```nix
rice.nixosModules.login-screen
rice.nixosModules.boot-splash    # Animationen beim Hochfahren, Ausschalten und Neustart
rice.nixosModules.amdgpu-initrd  # AMD-Grafik: laedt den Treiber dafuer frueh genug
```

Updates: `nix flake update rice` und neu bauen. Das ersetzt die Dateien aus
diesem Repo in `~/.config` (die alten landen in `~/backups/`); was du im
Einstellungsfenster gesetzt hast, bleibt. Wer die Configs selbst bearbeiten
will, laesst `rice.users` weg, klont das Repo und nimmt `./install.sh`.

### Login-Screen und Animationen unter Arch

Optional, aus dem Klon. Sie ersetzen Login-Manager und Plymouth-Theme; der
Rueckweg steht oben im jeweiligen Skript. Die Animationen brauchen den Hook
`plymouth` in `/etc/mkinitcpio.conf` und `quiet splash` in der Kernel-Zeile.

```sh
sudo pacman -S --needed greetd greetd-regreet cage sway swaybg imagemagick jq plymouth python-numpy python-pillow
sudo arch/login-screen/install.sh   # Login-Screen (greetd)
sudo arch/boot-splash/install.sh    # Animationen beim Hochfahren, Ausschalten und Neustart
```

### Nur die Shell

Eigene `hyprland.lua` behalten und nur die Notch nehmen: `./install.sh --shell-only`
(unter NixOS `{ rice.users = [ "dein-benutzer" ]; rice.shellOnly = true; }`). An
deinen Dateien in `~/.config/hypr` aendert sich nichts, es kommt nur `scheme/`
dazu. Danach den Start und ein paar Tasten in die eigene Config:

```lua
-- hyprland.lua
local home = os.getenv("HOME")
hl.on("hyprland.start", function()
    hl.exec_cmd(home .. "/.local/bin/dynamic-island shell -d")
    hl.exec_cmd("wl-paste --type text --watch cliphist store")  -- Verlauf der Zwischenablage
    hl.exec_cmd("wl-paste --type image --watch cliphist store")
end)
hl.bind("SUPER + Space", hl.dsp.exec_cmd("qs -c dynamic-island ipc call launcher toggle"))
hl.bind("SUPER + A", hl.dsp.exec_cmd("qs -c dynamic-island ipc call launcher control"))
hl.bind("SUPER + X", hl.dsp.exec_cmd("qs -c dynamic-island ipc call launcher power"))
hl.bind("SUPER + L", hl.dsp.exec_cmd(home .. "/.config/dynamic-island/scripts/lock.sh"))
```

Eigene Leiste, Benachrichtigungen, Wallpaper-Programm, Polkit-Agent und hypridle
abschalten, das bringt die Shell alles mit. Die Farben gehen weiter an GTK, Qt,
btop und Discord (abschaltbar unter `theme` in `~/.config/dynamic-island/cli.json`).
Monitor-Einstellungen und Kuerzel-Editor brauchen die ganze Rice.

### Optionen

| Option | Wirkung |
| --- | --- |
| `--install-deps` | fehlende Pakete per `paru`/`yay` mitinstallieren |
| `--copy` | kopieren statt verlinken (nach `git pull` erneut ausfuehren) |
| `--shell-only` | nur die Shell, die eigene Hyprland-Config bleibt (siehe [Nur die Shell](#nur-die-shell)) |
| `--extras` | auch meine hyprlock-Layouts, nvim-, spicetify- und spotify-launcher-Configs verlinken (ersetzt deine, Sicherung in `~/backups/`) |
| `--check` | nur pruefen, nichts aendern |
| `--monitors` | nur `~/.config/hypr/monitors.lua` aus den angeschlossenen Monitoren (neu) schreiben |
| `--dry-run` | zeigen, was passieren wuerde |
| `-y` | ohne Rueckfrage durchlaufen |

## Erste Schritte nach der Installation

Die Config ist auf meinen Rechner zugeschnitten. Ein paar Stellen musst du
fast sicher anpassen. Durch die Symlinks ist `~/.config/hypr` derselbe Ordner
wie `config/hypr/` im Klon — egal wo du bearbeitest, es ist dieselbe Datei.
Nach jeder Aenderung: `hyprctl reload`. Tippfehler meldet Hyprland oben als
rote Leiste.

### 1. Monitore

Die Monitore stehen in `~/.config/hypr/monitors.lua` — eine Datei pro Rechner,
die nicht zum Repo gehoert (steht in `.gitignore`, `git pull` fasst sie also nie
an). `install.sh` schreibt sie aus den gerade angeschlossenen Monitoren, wenn
Hyprland laeuft. Aus einem TTY installiert? Dann einmal in Hyprland:

```sh
./install.sh --monitors   # schreibt monitors.lua aus `hyprctl monitors`
hyprctl reload
```

Einstellungen > Monitore schreibt dieselbe Datei: Anordnung, Aufloesung,
Bildrate und Skalierung, mit Countdown, der eine Einstellung mit schwarzem
Bild von selbst zuruecknimmt.

Ohne die Datei geht trotzdem alles: jeder Monitor bekommt seine bevorzugte
Aufloesung, die Workspace-Gruppen werden von links nach rechts vergeben.

So sieht die Datei aus (Vorlage mit allen Optionen:
`config/hypr/monitors.example.lua`):

```lua
return {
    {
        output     = "DP-1",            -- Name aus `hyprctl monitors`
        mode       = "1920x1080@144",   -- oder "preferred"
        position   = "0x0",
        scale      = 1,
        workspaces = 0,                 -- dieser Monitor hat Workspaces 1-10
    },
    {
        output     = "HDMI-A-1",
        mode       = "preferred",
        position   = "1920x0",
        scale      = 1,
        workspaces = 10,                -- 11-20 (SUPER+1 springt hier nach 11)
    },
}
```

Jeder Monitor bekommt seine eigenen Workspaces 1–10 (in der Leiste als 1–10).

### 2. Tastatur

`kbLayout = "de"` in `config/hypr/rice.lua` — fuer US-Tastatur `"us"`.

### 3. Programme

Ganz oben in `config/hypr/rice.lua` (Block `cfg`) steht, welche Apps die
Tastenkuerzel starten: `kitty` (Terminal), `zen-browser`, `codium` (Editor),
`dolphin` (Dateien), `pavucontrol` (Audio), `fuzzel` (Launcher). Was du nicht
installiert hast, entweder installieren oder durch dein Programm ersetzen —
sonst passiert beim Kuerzel einfach nichts.

### 4. Wallpaper

Meine Sammlung liegt in `wallpapers/` (nach Ordnern sortiert: Cyberpunk
Edgerunners, Miku, Lord of the Mysteries, …) und landet beim Installieren in
`~/Pictures/Wallpapers`. Eigene Bilder einfach dazulegen (auch in
Unterordner) und per `>wallpaper` im App-Menue,
`dynamic-island wallpaper -f BILD` oder ueber die Wallhaven-Suche
(`SUPER + ALT + W`) setzen. Das Farbschema entsteht dabei aus dem Bild.

## Tastenkuerzel

`SUPER` ist die Windows-Taste. Gilt fuer das Profil `simple`. Alle Kuerzel
zeigt `SUPER + K`; neu belegen oder abschalten unter Einstellungen > Tastenkuerzel
(`Strg + E` in der Uebersicht).

| Kuerzel | Was passiert |
| --- | --- |
| `SUPER` (allein) | App-Menue der Shell |
| `SUPER + Space` | fuzzel-Launcher |
| `SUPER + Q` / `W` / `E` / `P` | Terminal / Browser / Dateimanager / Editor |
| `SUPER + C` | Fenster schliessen |
| `ALT + TAB` | naechstes Fenster |
| `SUPER + F` / `SUPER + ALT + F` | Vollbild / maximieren |
| `SUPER + ALT + Space` | Fenster schwebend (floating) |
| `SUPER + Pfeiltasten` | Fokus wechseln |
| `SUPER + SHIFT + Pfeiltasten` | Fenster verschieben |
| `SUPER + linke Maustaste` / `rechte` | Fenster ziehen / Groesse aendern |
| `SUPER + 1…0` | Workspace 1–10 (des Monitors unter dem Fokus) |
| `SUPER + ALT + 1…0` | Fenster auf Workspace 1–10 schieben |
| `CTRL + SUPER + ←/→` | vorheriger / naechster Workspace |
| `SUPER + Tab` | Workspace-Uebersicht |
| `SUPER + S` | Scratchpad-Workspace ein/aus |
| `SUPER + M` | Spotify-Workspace (startet Spotify bei Bedarf) |
| `SUPER + D` | Discord-Workspace |
| `CTRL + SHIFT + Esc` | Systemmonitor (btop) |
| `SUPER + A` / `N` / `I` / `X` | Steuerung / Benachrichtigungen / System / Power |
| `SUPER + K` | Tastenkuerzel-Uebersicht |
| `SUPER + L` / `SUPER + SHIFT + L` | Bildschirm sperren / Standby |
| `SUPER + V` | Zwischenablage-Verlauf |
| `SUPER + .` | Emoji-Picker |
| `Druck` / `SUPER + SHIFT + S` | Screenshot ganzer Bildschirm / Bereich |
| `SUPER + SHIFT + C` | Farbpipette |
| `CTRL + ALT + R` | Bildschirmaufnahme starten/stoppen |
| `SUPER + SHIFT + W` | zufaelliges Wallpaper |
| `CTRL + SUPER + SHIFT + T` | zufaelliges Farbschema |
| `SUPER + ALT + W` | Wallpaper von wallhaven.cc suchen |
| `SUPER + ALT + D` | Desktop-Widgets anordnen (`Esc` = fertig) |
| `CTRL + SUPER + ALT + R` | Shell neu starten |

Die Vorgaben stehen unten in `config/hypr/rice.lua` unter `Keybinds`;
Aenderungen aus den Einstellungen landen in `~/.config/dynamic-island/keybinds.json`.

## Desktop-Widgets und Plugins

Die Desktop-Widgets haengen am Wallpaper: `config/dynamic-island/scenes.json` ordnet
jedem Bild (oder ganzen Ordner, Schluessel mit `/` am Ende) eine Liste von
Widgets mit Position und Stil zu. Die mitgelieferte Datei ist fuer die
mitgelieferten Wallpaper schon angeordnet; fuer eigene Bilder:
`SUPER + ALT + D`, Widgets per Maus verschieben, Rechtsklick fuegt neue hinzu.

Widgets und ein paar Extras sind Plugins (`config/quickshell/dynamic-island/plugins/`),
an- und abschalten unter Einstellungen > Plugins:

| Plugin | Was es macht |
| --- | --- |
| Desktop-Widgets | die Widget-Ebene selbst, dazu Uhr, Visualiser und Songtext |
| Kalender, Wetter, Systemmonitor, Jetzt laeuft | weitere Desktop-Widgets (Wetter von open-meteo, ohne API-Key) |
| Matrix-Regen, Bonsai, Terminal-Widget | Deko: Matrix als GPU-Shader, ASCII-Bonsai, beliebiges Terminal-Programm (cmatrix, cava, btop …) in einem durchsichtigen kitty-Panel |
| Workspace-Uebersicht | alle Workspaces als Kacheln, je Monitor ein Tab — als Vollbild oder in der Notch (`SUPER + Tab`) |
| Wallhaven | wallhaven.cc direkt in der Wallpaper-Auswahl durchsuchen, mit Live-Vorschau |
| Terminal-Looks | starship-Prompt und fastfetch folgen dem Farbschema oder dem Look des Wallpaper-Ordners (standardmaessig aus) |

Plugins lassen sich als `.dip`-Paket exportieren und importieren, in den
Einstellungen oder per `dynamic-island plugin export|import`. Eigene Plugins:
mit `dynamic-island plugin new <id>` anfangen, das Format steht (englisch) in
[`config/quickshell/dynamic-island/plugins/README.md`](config/quickshell/dynamic-island/plugins/README.md).

Die Shell selbst stellt man im Einstellungsfenster ein (`>settings` im
App-Menue): Aussehen und Wallpaper-Bibliothek, die Notch (jeder Teil laesst
sich abschalten), Leiste, Schnelleinstellungs-Kacheln, Benachrichtigungen,
Netzwerk, Bluetooth, Akku, Sperren & Standby, Monitore, Tastenkuerzel, Sprache.
Das schreibt `~/.config/dynamic-island/shell.json`.

## Updates holen

```sh
cd Hyprland-Rice   # dein Klon
git pull
hyprctl reload
```

Hast du selbst Dateien geaendert (z. B. das Tastaturlayout), kann `git pull`
meckern. Dann so:

```sh
git stash && git pull && git stash pop
```

Oder unter Einstellungen > Info > Updates: holt die Aenderungen, legt eigene
Commits obendrauf und startet die Shell neu.

Pushen geht nicht, das Repo ist fuer andere nur lesbar. Wenn du deine
Aenderungen selbst auf GitHub sichern willst: oben rechts auf **Fork**, dann
deinen Fork klonen.

## Wenn was nicht geht

* **Was fehlt?** `./install.sh --check`
* **Keine Leiste / kein Wallpaper:** `CTRL + SUPER + ALT + R` startet die
  Shell neu. Fehlermeldungen: `qs -c dynamic-island log`.
* **Fehler in `rice.lua`:** Dann gibt es nur `SUPER + Q` (Terminal) und
  `CTRL + ALT + Entf` (abmelden). Fehler beheben, danach `hyprctl reload`.
* **Leere Kaestchen statt Icons:** die Schrift Material Symbols fehlt
  (`ttf-material-symbols-variable-git` aus dem AUR).
* **Benachrichtigungen kommen nicht an:** ein anderer Daemon (mako, dunst,
  swaync) belegt den DBus-Namen — abschalten, die Shell bringt ihren eigenen mit.
* **Bildschirm teilen (Discord, OBS) geht nicht:** Hyprland startet beim
  Login `hyprland-session.target`. Die Datei fehlt bei dir noch, einmal
  anlegen:

  ```sh
  mkdir -p ~/.config/systemd/user
  cat > ~/.config/systemd/user/hyprland-session.target <<'EOF'
  [Unit]
  Description=Hyprland session
  BindsTo=graphical-session.target
  Before=graphical-session.target
  Wants=graphical-session-pre.target
  After=graphical-session-pre.target
  EOF
  systemctl --user daemon-reload
  ```

  Danach einmal ab- und wieder anmelden.

## Voraussetzungen

Hyprland **mit Lua-Konfiguration** (getestet mit 0.56) — die Config ist
`config/hypr/hyprland.lua`, keine `hyprland.conf`. Dazu Quickshell (getestet mit
0.3.1), Python mit `pillow` und `materialyoucolor`, die Material-Symbols-
Schrift und die ueblichen Wayland-Werkzeuge.

Mehrere Anzeigen haengen an Systemdiensten, mit denen die Shell ueber DBus
redet: **NetworkManager** (WLAN), **bluez** (Bluetooth), **upower** (Akku) und
**power-profiles-daemon** (Energieprofile). Optional sind `cava` (Balken im
Medien-Player), `ddcutil` (Helligkeit ueber DDC/CI), `nordvpn` und `warp-cli`
(waehlbare Anbieter der VPN-Kachel) — ohne sie faellt nur die jeweilige
Einzelheit aus.

`./install.sh --check` sagt, was davon fehlt.

## Credits und Lizenz

* Die CLI in `config/dynamic-island/` ist von
  [caelestia-cli](https://github.com/caelestia-dots/cli) abgeleitet und steht
  wie diese unter der **GPL-3.0** ([`config/dynamic-island/LICENSE`](config/dynamic-island/LICENSE)).
* Der Rest des Repos steht ebenfalls unter der **GPL-3.0** ([`LICENSE`](LICENSE)),
  ausgenommen die Wallpaper (siehe unten) und `config/nvim/` (Apache-2.0, aus dem LazyVim-Starter).
* Die Optik der Notch ist von saneAspects "Dynamite" inspiriert.
* Die Wallpaper gehoeren ihren jeweiligen Kuenstlerinnen und Kuenstlern
  (gesammelt u. a. auf [wallhaven.cc](https://wallhaven.cc)), siehe
  [`wallpapers/README.md`](wallpapers/README.md).
