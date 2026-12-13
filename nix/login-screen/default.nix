# Eigener Login-Screen (Quickshell in sway) vor greetd, Stil "Streifen" oder
# ein eigener (README.md). Startet er nicht, kommt ReGreet.
# Einstellungen: Dynamic Island > Login-Screen, oder `login-screen`.
{ config, lib, pkgs, ... }:
let
  cfg = config.login-screen;
  dir = "/var/lib/login-screen";
  layout = config.services.xserver.xkb.layout;
  sessions = pkgs.runCommand "login-sessions.json" { } ''
    ${lib.getExe pkgs.python3} ${./sessions.py} ${config.services.displayManager.sessionData.desktops} > $out
  '';

  # Das Wallpaper deckt das Schwarz ab, bis Quickshell gestartet ist.
  # Beim Schliessen von sway ist kurz tty1 zu sehen, deshalb vorher leeren
  shell = pkgs.writeShellScript "login-screen-shell" ''
    wall=${dir}/users/$(${lib.getExe pkgs.jq} -r .user ${dir}/state/last.json)/wallpaper.jpg
    [ -s "$wall" ] || wall=${./shell/fallback.jpg}
    ${lib.getExe pkgs.swaybg} -m fill -i "$wall" &
    ${lib.getExe' pkgs.quickshell "qs"} --no-color -p ${./shell}
    [ -n "$LOGIN_WARM" ] || printf '\033[2J\033[H' > /dev/tty1
    ${pkgs.sway}/bin/swaymsg exit
  '';

  swayConfig = pkgs.writeText "login-screen-sway" ''
    input * xkb_layout ${layout}
    input * xkb_numlock enabled
    ${lib.concatStringsSep "\n" (lib.mapAttrsToList (name: conf: "output ${name} ${conf}") cfg.outputs)}
    seat * xcursor_theme breeze_cursors 24
    default_border none
    xwayland disable
    exec ${shell}
  '';

  # ohne eigenes Zutun nie ausgesperrt: bricht der Login-Screen ab, ohne
  # jemanden angemeldet zu haben, uebernimmt ReGreet
  greeter = pkgs.writeShellScript "login-screen-greeter" ''
    ok=$XDG_RUNTIME_DIR/login-screen-ok
    rm -f "$ok"
    # /var/empty ist nicht beschreibbar: das KDE-Theme meldet das in einem
    # Fenster und haelt den Login-Screen so lange an
    export HOME=$XDG_RUNTIME_DIR/home
    mkdir -p "$HOME/.config"
    export XDG_CACHE_HOME=$XDG_RUNTIME_DIR/cache XCURSOR_PATH=/run/current-system/sw/share/icons
    export LOGIN_SESSIONS=${sessions} LOGIN_MONITOR=${lib.escapeShellArg cfg.monitor} QS_DISABLE_CRASH_HANDLER=1
    export PATH=$PATH:${pkgs.sway}/bin # swaymsg fuer shell.qml
    # nur fuer Rechner ohne GPU (VM); mit GPU wirkungslos
    export WLR_RENDERER_ALLOW_SOFTWARE=1
    # Laeuft noch die Startanimation (../boot-splash): alles einmal unsichtbar
    # starten, damit es gleich aus dem Speicher kommt, erst dann uebernehmen
    if [ -e /run/plymouth/pid ]; then
      LOGIN_WARM=1 LOGIN_DEMO=1 WLR_BACKENDS=headless \
        ${pkgs.coreutils}/bin/timeout -k 1 6 ${pkgs.sway}/bin/sway --config ${swayConfig} > /dev/null 2>&1
      # klappt das nicht, gibt Plymouth 12 s nach greetd von selbst auf
      ${pkgs.coreutils}/bin/timeout 8 ${pkgs.systemd}/bin/systemctl --no-ask-password start animation-ende || ${pkgs.coreutils}/bin/sleep 12
    fi
    ${pkgs.sway}/bin/sway --config ${swayConfig}
    [ -e "$ok" ] || exec ${lib.getExe pkgs.cage} -s -d -m last -- ${lib.getExe config.services.displayManager.regreet.package}
  '';

  # Laeuft als der jeweilige Nutzer: legt ab, was der Login-Screen zeigt, denn
  # in fremde Home-Ordner darf er nicht schauen
  sync = pkgs.writeShellApplication {
    name = "login-screen-sync";
    runtimeInputs = with pkgs; [ coreutils imagemagick jq ];
    text = ''
      dir=${dir}/users/$(id -un)
      state=$HOME/.local/state/dynamic-island
      [ -w "$dir" ] || exit 0
      umask 022

      wall=$(readlink -f "$state/wallpaper/current" || true)
      # fehlt das Wallpaper oder ist es kaputt, zeigt der Login-Screen fallback.jpg
      if [ -f "$wall" ]; then
        stamp="$wall $(stat -c %Y "$wall")"
        if [ "$stamp" != "$(cat "$dir/stamp" 2>/dev/null)" ]; then
          if magick "''${wall}[0]" -auto-orient -resize '2560x1440^>' -quality 92 "jpg:$dir/wallpaper.new"; then
            mv "$dir/wallpaper.new" "$dir/wallpaper.jpg"
            echo "$stamp" > "$dir/stamp"
          else
            rm -f "$dir/wallpaper.new" "$dir/wallpaper.jpg" "$dir/stamp"
          fi
        fi
      else
        rm -f "$dir/wallpaper.jpg" "$dir/stamp"
      fi
      face=$HOME/.face icon=/var/lib/AccountsService/icons/$(id -un)
      if [ "$icon" -nt "$face" ]; then face=$icon; fi # vom Administrator gesetzt
      if [ -f "$face" ]; then
        magick "''${face}[0]" -resize '256x256^' -gravity center -extent 256x256 "png:$dir/face.new"
        mv "$dir/face.new" "$dir/face.png"
      fi
      jq -r '"#" + .colours.primary' "$state/scheme.json" > "$dir/accent" 2>/dev/null || true

      # Einstellungen aus der Shell; config.json gehoert der Gruppe wheel
      conf=$(jq -ce '.login // empty' "$HOME/.config/dynamic-island/shell.json" 2>/dev/null || true)
      if [ -n "$conf" ] && [ -w ${dir}/config.json ]; then
        printf '%s\n' "$conf" > ${dir}/config.json
      fi
    '';
  };

  cli = pkgs.writeShellApplication {
    name = "login-screen";
    runtimeInputs = with pkgs; [ coreutils findutils quickshell ];
    text = ''
      dir=${dir}/screens
      die() { echo "login-screen: $*" >&2; exit 1; }
      root() {
        [ "$(id -u)" = 0 ] && return
        SHELL=/bin/sh exec /run/wrappers/bin/pkexec /run/current-system/sw/bin/login-screen "$@"
      }
      case ''${1:-} in
        list)
          echo streifen
          find "$dir" -mindepth 1 -maxdepth 1 -type d ! -name '.*' -printf '%f\n' | sort ;;
        install)
          [ $# = 2 ] || die "Aufruf: login-screen install <ordner>"
          src=$(realpath -e -- "$2") || die "Ordner nicht gefunden: $2"
          [ -f "$src/Login.qml" ] || die "Login.qml fehlt in $src"
          # ein Verweis ins Home koennte den geprueften Code spaeter austauschen
          [ -z "$(find "$src" ! -type f ! -type d -print -quit)" ] || die "nur normale Dateien erlaubt (keine Verknuepfungen)"
          name=$(basename "$src" | tr 'A-Z ' 'a-z-')
          [[ $name =~ ^[a-z0-9_-]+$ && $name != streifen ]] || die "ungueltiger Name: $name"
          root install "$src"
          rm -rf "''${dir:?}/.new"
          cp -r --no-preserve=all "$src" "$dir/.new"
          chmod -R u=rwX,go=rX "$dir/.new"
          rm -rf "''${dir:?}/$name"
          mv "$dir/.new" "$dir/$name"
          echo "$name" ;;
        remove)
          [[ ''${2:-} =~ ^[a-z0-9_-]+$ && -d $dir/$2 ]] || die "kein eigener Login-Screen: ''${2:-}"
          root remove "$2"
          rm -rf "''${dir:?}/$2" ;;
        preview)
          export LOGIN_DEMO=1 LOGIN_SESSIONS=${sessions}
          if [ -n "''${2:-}" ]; then
            src=$(realpath -e -- "$2")
            [ -f "$src/Login.qml" ] || die "Login.qml fehlt in $src"
            # Ordner direkt zeigen, ohne ihn zu installieren
            export LOGIN_FILE=$src/Login.qml
          fi
          exec qs -p ${./shell} ;;
        *) die "Aufruf: login-screen list | install <ordner> | remove <name> | preview [ordner]" ;;
      esac
    '';
  };
in
{
  # Rechnereigenes gehoert in configuration.nix; ohne Angaben waehlt sway selbst
  options.login-screen = {
    outputs = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      example = { DP-2 = "mode 2560x1440@120Hz pos 2560 0"; };
      description = "Monitore im Login-Screen, Werte wie hinter `output <name>` in sway.";
    };
    monitor = lib.mkOption {
      type = lib.types.str;
      default = "";
      example = "DP-2";
      description = "Monitor mit dem Passwortfeld, solange in den Einstellungen „automatisch“ steht. Leer: der erste.";
    };
  };

  config = {
    services.displayManager.regreet.enable = true;
    services.greetd.settings.default_session.command = lib.mkForce
      # ins Journal statt auf tty1, sonst blitzen die Meldungen beim Anmelden auf
      "${pkgs.systemd}/bin/systemd-cat -t login-screen ${pkgs.dbus}/bin/dbus-run-session ${pkgs.coreutils}/bin/env XKB_DEFAULT_LAYOUT=${layout} ${greeter}";

    # "idle" wartet auf alle laufenden Dienste (NetworkManager-wait-online),
    # bis zu 5 s schwarzer Bildschirm
    systemd.services.greetd.serviceConfig.Type = lib.mkForce "simple";

    environment.systemPackages = [ cli ];

    # screens gehoert root: der Code darin sieht Passwoerter
    systemd.tmpfiles.rules = [
      "d ${dir} 0755 root root -"
      "d ${dir}/screens 0755 root root -"
      "d ${dir}/users 0755 root root -"
      "d ${dir}/state 0755 greeter greeter -"
      "f ${dir}/config.json 0664 root wheel - {}"
    ];

    # Ordner und Profilbild je Nutzer, auch fuer Konten aus der Nutzerverwaltung,
    # die nicht in der Konfiguration stehen. Nutzer wie in shell/Backend.qml.
    systemd.services.login-screen-users = {
      description = "Nutzer-Ordner fuer den Login-Screen";
      wantedBy = [ "multi-user.target" ];
      before = [ "greetd.service" ];
      unitConfig.StartLimitIntervalSec = 0;
      path = with pkgs; [ imagemagick util-linux ];
      serviceConfig.Type = "oneshot";
      script = ''
        while IFS=: read -r name _ uid gid _ _ shell; do
          [ "$uid" -ge 1000 ] && [ "$uid" -lt 30000 ] || continue
          case $shell in *nologin|*false) continue ;; esac
          d=${dir}/users/$name
          install -d -m 755 -o "$uid" -g "$gid" "$d"
          icon=/var/lib/AccountsService/icons/$name
          if [ "$icon" -nt "$d/face.png" ]; then
            # fremdes Bild: nicht als root oeffnen
            setpriv --reuid "$uid" --regid "$gid" --clear-groups ${pkgs.runtimeShell} -c \
              'magick "$1[0]" -resize "256x256^" -gravity center -extent 256x256 "png:$2/face.new" && mv "$2/face.new" "$2/face.png"' \
              sh "$icon" "$d" || true
          fi
        done < /etc/passwd
      '';
    };
    systemd.paths.login-screen-users = {
      wantedBy = [ "multi-user.target" ];
      pathConfig.PathChanged = [ "/etc/passwd" "/var/lib/AccountsService/icons" ];
    };

    systemd.user.services.login-screen-sync = {
      description = "Wallpaper und Farben fuer den Login-Screen";
      wantedBy = [ "default.target" ];
      unitConfig = { ConditionUser = "!@system"; StartLimitIntervalSec = 0; };
      serviceConfig = { Type = "oneshot"; ExecStart = lib.getExe sync; };
    };
    systemd.user.paths.login-screen-sync = {
      wantedBy = [ "default.target" ];
      unitConfig.ConditionUser = "!@system";
      pathConfig.PathChanged = [
        "%h/.local/state/dynamic-island/wallpaper/path.txt"
        "%h/.local/state/dynamic-island/scheme.json"
        "%h/.config/dynamic-island/shell.json"
        "%h/.face"
      ];
    };
  };
}
