# Boot-Animation mit dem Rice-Logo statt der [ OK ]-Zeilen (Esc zeigt sie),
# dazu eigene Animationen fuer Ausschalten und Neustart.
# Umschalten: Einstellungen > Aussehen, oder `boot-splash <name>`,
# `boot-splash aus <name>`, `boot-splash neustart <name>`.
{ config, lib, pkgs, ... }:
let
  inherit (config.boot-splash) monitorMs;

  # Bilder bis zur Schleife / gesamt (25 pro Sekunde), Bilder des Fortschrittsrings
  looks = {
    netz = { intro = 85; count = 145; rings = 0; };
    welle = { intro = 35; count = 95; rings = 0; };
    orbit = { intro = 35; count = 80; rings = 0; };
    fortschritt = { intro = 25; count = 75; rings = 120; };
  };

  python = pkgs.python3.withPackages (p: [ p.numpy p.pillow ]);

  themes = pkgs.runCommand "boot-splash-themes"
    { nativeBuildInputs = [ python ]; }
    (''
      dir=$out/share/plymouth/themes
      python3 ${./render.py} $dir
    '' + lib.concatStrings (lib.mapAttrsToList (name: l: ''
      substitute ${./splash.script} $dir/${name}/${name}.script \
        --subst-var-by name ${name} --subst-var-by count ${toString l.count} \
        --subst-var-by intro ${toString l.intro} --subst-var-by rings ${toString l.rings} \
        --subst-var-by wait ${toString (monitorMs / 20)}
      printf '%s\n' '[Plymouth Theme]' Name=${name} ModuleName=script "" '[script]' \
        ImageDir=/etc/plymouth/themes/${name} \
        ScriptFile=/etc/plymouth/themes/${name}/${name}.script > $dir/${name}/${name}.plymouth
    '') looks));

  exitFrames = pkgs.runCommand "exit-frames"
    { nativeBuildInputs = [ python ]; }
    ''
      cp ${./render.py} render.py
      cp ${./ausschalten.py} ausschalten.py
      python3 ausschalten.py $out
    '';

  # Die Wahl steht in /var/lib/boot-splash und landet als plymouth.splash=
  # in den Boot-Eintraegen; so braucht das Umschalten keinen Neubau.
  # Ausschalten/Neustart: /var/lib/boot-splash-{aus,neustart}, gelesen von exit-animation.
  boot-splash = pkgs.writeShellApplication {
    name = "boot-splash";
    runtimeInputs = with pkgs; [ coreutils gnused ];
    text = ''
      case ''${1:-} in
        aus) kind=aus look=punkte dir=${exitFrames}/aus-; shift ;;
        neustart) kind=neustart look=kreisel dir=${exitFrames}/neustart-; shift ;;
        *) kind="" look=netz dir=${themes}/share/plymouth/themes/ ;;
      esac
      state=/var/lib/boot-splash''${kind:+-$kind}
      saved=$(cat "$state" 2>/dev/null || true)
      if [ -n "$saved" ] && [ -d "$dir$saved" ]; then look=$saved; fi
      case ''${1:-} in
        "") echo "$look"; exit ;;
        --apply) ;;
        *[!a-z]*) echo "ungueltiger Name: $1" >&2; exit 2 ;;
        *) look=$1 ;;
      esac
      [ -d "$dir$look" ] || { echo "gibt es nicht: $look" >&2; exit 2; }
      [ "$(id -u)" = 0 ] ||
        SHELL=/bin/sh exec /run/wrappers/bin/pkexec /run/current-system/sw/bin/boot-splash ''${kind:+"$kind"} "$1"

      if [ -z "$kind" ]; then
        for entry in /boot/loader/entries/nixos-*.conf; do
          sed -i -E "/^options /{s/ plymouth\.splash=[^ ]*//g;s/\$/ plymouth.splash=$look/}" "$entry"
        done
        sync -f /boot
      fi
      echo "$look" > "$state"
      chmod 644 "$state"
    '';
  };

  # `exit-animation poweroff|reboot`: laeuft noch in der Sitzung (session-exit.sh
  # im Rice, Login-Screen). Mit Plymouth ging es nicht: nach dem Ende von Hyprland
  # brauchen die Monitore Sekunden, bis sie wieder ein Bild zeigen.
  exit-animation = pkgs.writeShellApplication {
    name = "exit-animation";
    text = ''
      case ''${1:-} in
        poweroff) kind=aus EXIT_COUNT=55 EXIT_LOOP=0 EXIT_TEXT="Wird heruntergefahren" ;;
        reboot) kind=neustart EXIT_COUNT=75 EXIT_LOOP=1 EXIT_TEXT=Neustart ;;
        *) echo "Aufruf: exit-animation poweroff|reboot" >&2; exit 2 ;;
      esac
      EXIT_DIR=${exitFrames}/$kind-$(${lib.getExe boot-splash} $kind)
      export EXIT_DIR EXIT_COUNT EXIT_LOOP EXIT_TEXT QS_DISABLE_CRASH_HANDLER=1
      exec ${lib.getExe' pkgs.quickshell "qs"} --no-color -p ${./exit-animation.qml}
    '';
  };
in
{
  options.boot-splash.monitorMs = lib.mkOption {
    type = lib.types.int;
    default = 3000;
    description = ''
      So lange (ms) bleibt der Monitor nach dem Laden des Grafiktreibers dunkel,
      weil er sich neu einstellt. Die Animation faengt erst danach an. Fehlt ihr
      Anfang: groesser; ist es davor unnoetig lange schwarz: kleiner.
    '';
  };

  config = {
    boot.plymouth = {
      enable = true;
      theme = "netz";
      themePackages = [ themes ];
    };
    # das Modul packt sonst nur das eine eingestellte Theme in die initrd
    boot.initrd.systemd.contents."/etc/plymouth/themes".source =
      lib.mkForce "${themes}/share/plymouth/themes";

    # Der Grafiktreiber kommt schon in der initrd (amdgpu.nix). Mit dem Login
    # warten, bis er da ist (hoechstens 10 s).
    systemd.services.gpu-ready = {
      wantedBy = [ "multi-user.target" ];
      before = [ "plymouth-quit.service" "greetd.service" ];
      serviceConfig.Type = "oneshot";
      script = ''
        for _ in {1..100}; do
          # das Firmware-Bild (simpledrm) hat keinen Hersteller
          for v in /sys/class/drm/card*/device/vendor; do
            if [ -e "$v" ]; then exit 0; fi
          done
          sleep 0.1
        done
        echo "keine Grafikkarte gefunden, weiter ohne"
      '';
    };

    # Ohne schwarze Luecke in den Login: die Animation laeuft weiter, waehrend
    # sich der Login (login-screen) unsichtbar vorlaedt. Ist er so weit, startet er
    # animation-ende: "deactivate" gibt nur die Grafikkarte frei, das letzte Bild
    # bleibt stehen, bis der Login darueber zeichnet. Plymouth selbst geht erst
    # danach (fest 12 s), sonst waere das Bild weg.
    services.greetd.greeterManagesPlymouth = true;
    systemd.services.animation-ende = {
      serviceConfig.Type = "oneshot";
      script = ''
        # die Animation einmal ganz zeigen: 3,4 s plus Anlauf, sobald der Monitor zeigt
        ganz=${toString (4000 + monitorMs)}
        for v in /sys/class/drm/card*/device/vendor; do
          card=''${v%/device/vendor}
          rest=$(( ganz - $(date +%s%3N) + $(stat -c %.3W "/dev/dri/''${card##*/}" | tr -d .,) ))
          if [ $rest -gt 0 ] && [ $rest -le $ganz ]; then
            sleep "$(printf '%d.%03d' $((rest / 1000)) $((rest % 1000)))"
          fi
          break
        done
        ${config.boot.plymouth.package}/bin/plymouth deactivate
      '';
    };
    # Plymouth hoert nur auf root, der Login laeuft als greeter
    security.polkit.enable = true;
    security.polkit.extraConfig = ''
      polkit.addRule(function(action, subject) {
        if (action.id == "org.freedesktop.systemd1.manage-units" &&
            action.lookup("unit") == "animation-ende.service" &&
            action.lookup("verb") == "start" && subject.user == "greeter")
          return polkit.Result.YES;
      });
    '';
    systemd.services.plymouth-quit = {
      after = [ "greetd.service" ];
      serviceConfig = {
        ExecStartPre = "${pkgs.coreutils}/bin/sleep 12";
        ExecStart = [ "" "-${config.boot.plymouth.package}/bin/plymouth quit --retain-splash" ];
      };
    };
    boot.kernelParams = [ "quiet" ];
    boot.consoleLogLevel = 3;

    boot.loader.systemd-boot.extraInstallCommands = "${lib.getExe boot-splash} --apply";
    environment.systemPackages = [ boot-splash exit-animation ];

    # Nach der Animation bleibt der Bildschirm dunkel: Konsolenfarben auf Schwarz,
    # sonst stuende zwischen Sitzungsende und Ausschalten kurz Text da.
    systemd.services.exit-blank = {
      wantedBy = [ "poweroff.target" "reboot.target" ];
      unitConfig.DefaultDependencies = false;
      serviceConfig.Type = "oneshot";
      script = ''
        for c in 0 1 2 3 4 5 6 7 8 9 A B C D E F; do
          printf '\033]P%s000000' "$c"
        done > /dev/tty1
      '';
    };
    systemd.services.plymouth-poweroff.enable = false;
    systemd.services.plymouth-reboot.enable = false;
  };
}
