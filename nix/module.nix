# NixOS-Modul: Pakete, Dienste und Schriften der Rice, dazu fuer die Benutzer in
# rice.users die Configs. Die liegen als Kopie in ~/.config - Shell und CLI
# schreiben dort hinein (Farben, Profil, Monitore), im Store ginge das nicht.
self:
{ config, lib, pkgs, ... }:

let
  inherit (lib) mkDefault;
  # Skripte der Shell und CLI, die als `python3` starten
  python = pkgs.python3.withPackages (ps: with ps; [
    pillow materialyoucolor dbus-python pygobject3 evdev
  ]);
  flag = lib.optionalString config.rice.shellOnly " --shell-only";
in
{
  options.rice.users = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [ ];
    example = [ "anna" ];
    description = ''
      Benutzer, die die Rice-Configs bekommen. Was bei ihnen im Weg liegt,
      wandert nach ~/backups. Wer sie aus einem Klon verlinkt hat, bleibt unberuehrt.
    '';
  };

  options.rice.shellOnly = lib.mkEnableOption "nur die Shell, die eigene Hyprland-Config bleibt (gilt fuer alle rice.users)";

  config = {
    programs.hyprland.enable = true;
    programs.dconf.enable = true;
    # Monitoraufnahme ohne Passwortabfrage (cap_sys_admin fuer gsr-kms-server)
    programs.gpu-screen-recorder.enable = true;
    # PAM-Dienst des Sperrbildschirms. Nicht programs.hyprlock: das startet
    # hypridle mit, im Profil "simple" sperrt aber die Shell
    security.pam.services.hyprlock = { };

    networking.networkmanager.enable = mkDefault true;
    hardware.bluetooth.enable = mkDefault true;
    hardware.graphics.enable = mkDefault true;
    hardware.i2c.enable = mkDefault true; # ddcutil (Monitor-Helligkeit)
    security.polkit.enable = true;
    services.pipewire = {
      enable = mkDefault true;
      alsa.enable = mkDefault true;
      pulse.enable = mkDefault true;
    };
    services.upower.enable = mkDefault true;
    services.power-profiles-daemon.enable = mkDefault true;
    services.udisks2.enable = mkDefault true;
    services.gvfs.enable = mkDefault true;

    # Configs vor dem Login und bei jedem Rebuild mit neuem Rice-Stand
    systemd.services = lib.genAttrs' config.rice.users (user: lib.nameValuePair "rice-setup-${user}" {
      description = "Rice-Configs fuer ${user}";
      wantedBy = [ "multi-user.target" ];
      before = [ "systemd-user-sessions.service" ];
      unitConfig.RequiresMountsFor = config.users.users.${user}.home;
      path = [ "/run/current-system/sw" ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        User = user;
        TimeoutStartSec = "3min"; # haelt so lange den Login auf
      };
      script = ''
        shell=$HOME/.config/quickshell/dynamic-island
        stand=$HOME/.local/state/dynamic-island/flake-stand
        [ ! -L "$shell" ] || exit 0
        [ "$(cat "$stand" 2>/dev/null)" != "${self}${flag}" ] || exit 0
        # Einstellungen, die im Repo liegen: die eigenen behalten
        eigene="scenes.json terminal-looks.tsv cli.json"
        cd "$HOME"
        for f in $eigene; do
          [ ! -f ".config/dynamic-island/$f" ] || cp ".config/dynamic-island/$f" ".config/dynamic-island/$f.eigene"
        done
        # meldet auch fehlende Extras als Fehler; es zaehlt, ob die Config steht
        # (mit eigenem D-Bus, sonst kommt das GTK-Theme nicht in dconf an)
        ${pkgs.dbus}/bin/dbus-run-session -- bash ${self}/install.sh --copy -y${flag} || true
        for f in $eigene; do
          [ ! -f ".config/dynamic-island/$f.eigene" ] || mv ".config/dynamic-island/$f.eigene" ".config/dynamic-island/$f"
        done
        [ -f "$shell/shell.qml" ]
        echo "${self}${flag}" > "$stand"
      '';
    });

    # hyprland.lua startet es beim Login (Portale, Dienste der Sitzung)
    systemd.user.targets.hyprland-session = {
      description = "Hyprland session";
      bindsTo = [ "graphical-session.target" ];
      before = [ "graphical-session.target" ];
      wants = [ "graphical-session-pre.target" ];
      after = [ "graphical-session-pre.target" ];
    };

    # Qt/KDE-Apps und Shell-Icons folgen ~/.config/kdeglobals; ohne das
    # KDE-Plugin ignoriert Qt Farben, Schrift und Icon-Theme
    qt.enable = mkDefault true;
    qt.platformTheme = mkDefault "kde";

    # dynamic-island und theme-set verlinkt install.sh nach ~/.local/bin
    environment.localBinInPath = true;
    environment.sessionVariables = {
      # QtWebSockets steckt nicht im Quickshell-Paket, die Shell importiert es
      QML_IMPORT_PATH = "${pkgs.qt6.qtwebsockets}/lib/qt-6/qml";
      # gsettings (Cursor/Theme aus der Hyprland-Config) kennt sonst keine Schemata
      GSETTINGS_SCHEMA_DIR = with pkgs.gsettings-desktop-schemas;
        "${pkgs.gsettings-desktop-schemas}/share/gsettings-schemas/${name}/glib-2.0/schemas";
    };

    fonts.packages = with pkgs; [
      rubik material-symbols noto-fonts noto-fonts-color-emoji
      nerd-fonts.jetbrains-mono nerd-fonts.symbols-only
    ];

    environment.systemPackages = with pkgs; [
      (callPackage ./package.nix { })
      # Pflicht laut install.sh
      quickshell python grim slurp swappy hyprpicker wl-clipboard cliphist
      fuzzel gpu-screen-recorder dart-sass dconf libnotify hyprlock
      curl imagemagick playerctl wireplumber jq git
      lua # Einstellungen > Monitore liest damit monitors.lua
      # optional: ohne sie fehlt nur die jeweilige Einzelheit
      cava ddcutil brightnessctl pulseaudio (tesseract.override { enableLanguages = [ "deu" "eng" ]; })
      trash-cli ffmpeg zbar wtype ydotool glib vips zenity lm_sensors
      hypridle # nur fuer das andere Hypr-Profil, kein Dienst
      openssl psmisc # Nutzerverwaltung, Theme
      (writeShellScriptBin "qdbus6" ''exec ${kdePackages.qttools}/bin/qdbus "$@"'')
      # Terminal
      kitty fastfetch starship eza btop
      # Themes
      kdePackages.breeze kdePackages.breeze-icons adw-gtk3 papirus-icon-theme
    ];
  };
}
