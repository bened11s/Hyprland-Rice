# VM-Test: nix build .#checks.x86_64-linux.login-screen
# Falsches Passwort, Nutzerwechsel, Anmeldung, kaputter eigener Stil, Sitzungswahl, Mausstart, Rueckfall.
{ pkgs }:
let
  # Attrappen statt Hyprland und GNOME
  desktop = id: name: file: (pkgs.writeTextDir "share/wayland-sessions/${id}.desktop" ''
    [Desktop Entry]
    Name=${name}
    Exec=${pkgs.writeShellScript "${id}-session" ''echo TEXTMUELL; touch /tmp/${file}-$USER; sleep 600''}
    DesktopNames=${name}
  '').overrideAttrs { passthru.providedSessions = [ id ]; };
  pic = c: pkgs.runCommand "wall.jpg" { nativeBuildInputs = [ pkgs.imagemagick ]; }
    "magick -size 1280x800 gradient:${c} jpg:$out";
in
pkgs.testers.runNixOSTest {
  name = "login-screen";
  nodes.machine = { lib, ... }: {
    imports = [ ./default.nix ];
    # das KDE-Theme schreibt beim Start in $HOME
    qt.enable = true;
    qt.platformTheme = "kde";
    virtualisation.memorySize = 3072;
    virtualisation.cores = 4;
    virtualisation.qemu.options = [ "-vga none -device virtio-gpu-pci,xres=1280,yres=800" ];
    hardware.graphics.enable = true;
    services.displayManager.regreet.enable = true;
    services.displayManager.sessionPackages = [ (desktop "test" "Test" "session") (desktop "zweite" "Zweite" "zweite") ];
    environment.systemPackages = [ pkgs.kdePackages.breeze ];
    fonts.packages = [ pkgs.rubik pkgs.material-symbols ];
    users.groups.anna = { };
    users.users = {
      anna = { isNormalUser = true; group = "anna"; description = "Anna"; password = "geheim"; extraGroups = [ "wheel" ]; };
      ben = { isNormalUser = true; description = "Ben"; password = "anders"; };
    };
    # Bilder wie vom Sync-Dienst abgelegt
    systemd.tmpfiles.rules = lib.mkAfter [
      "C /var/lib/login-screen/users/anna/wallpaper.jpg - - - - ${pic "steelblue-navy"}"
      # kaputt: bei Ben muss das Ersatzbild kommen (3-ben.png)
      "C /var/lib/login-screen/users/ben/wallpaper.jpg - - - - ${pkgs.writeText "kaputt.jpg" "kein Bild"}"
    ];
  };
  testScript = ''
    import json

    def qs_up():
        machine.wait_until_succeeds("pgrep -f '[q]uickshell.*-p|[q]s -p'", timeout=120)
        machine.sleep(8)

    machine.wait_for_unit("greetd.service")
    qs_up()
    machine.screenshot("1-start")
    # Quickshell haelt sonst an einem Fehlerfenster an
    machine.fail("pgrep -f '[k]dialog --title'")

    # (Kernelzeilen zaehlen nicht, die gibt es nur im Test)
    # dbus und sway schreiben nicht auf die Konsole: das blitzt beim Anmelden auf
    tty = machine.succeed(r"fold -w 160 /dev/vcs1 | sed 's/ *$//' | grep . | grep -Ev '^\[ *[0-9]+\.' || true")
    assert not tty, f"Text auf tty1:\n{tty}"

    machine.send_chars("falsch\n")
    machine.sleep(6)
    machine.screenshot("2-falsch")
    # nur noch "Falsches Passwort", kein zweiter Versuch von selbst
    machine.succeed("test $(journalctl -t login-screen | grep -c create_session) = 1")
    machine.fail("ls /tmp/session-*")

    machine.send_key("tab")
    machine.sleep(2)
    machine.screenshot("3-ben")
    machine.send_chars("anders\n")
    machine.wait_for_file("/tmp/session-ben", timeout=30)
    machine.fail("ls /tmp/session-anna")
    # tty1 liess sich vor dem Schliessen leeren
    machine.fail("journalctl -t login-screen | grep -F '/dev/tty1'")
    # die Sitzung schreibt nicht sichtbar auf die Konsole
    machine.succeed("journalctl -t test | grep -q TEXTMUELL")
    machine.fail("grep -q TEXTMUELL /dev/vcs1")
    machine.succeed("grep -q ben /var/lib/login-screen/state/last.json")

    # eigener Stil, der sich nicht laden laesst -> eingebauter
    machine.succeed("mkdir -p /root/kaputt && echo 'Quatsch {' > /root/kaputt/Login.qml && login-screen install /root/kaputt")
    machine.succeed("login-screen list | grep kaputt")
    machine.succeed("echo '{\"style\":\"kaputt\"}' > /var/lib/login-screen/config.json")
    machine.succeed("systemctl restart greetd")
    qs_up()
    machine.screenshot("4-kaputter-stil")
    # ben ist noch vorgewaehlt, zurueck zu anna
    machine.send_key("tab")
    machine.sleep(2)
    machine.send_chars("geheim\n")
    machine.wait_for_file("/tmp/session-anna", timeout=30)

    # Sitzungswahl: darf nie den Nutzer wechseln (Bens Streifen liegt unter der Ecke)
    def click(x, y):
        sock = machine.succeed("ls -t /run/user/*/sway-ipc.* | head -1").strip()
        for c in (f"set {x} {y}", "press button1", "release button1"):
            machine.succeed(f"${pkgs.sway}/bin/swaymsg -s {sock} seat seat0 cursor {c}")
        machine.sleep(1)

    machine.succeed("systemctl restart greetd")
    qs_up()
    click(1188, 36)  # Luecke zwischen Wort und Neustart
    click(1155, 36)  # aufklappen
    machine.sleep(1)
    machine.screenshot("5-liste")
    click(1255, 500)  # auf Bens Streifen: schliesst nur die Liste
    machine.screenshot("6-liste-zu")
    click(1155, 36)
    click(1160, 99)  # zweiter Eintrag
    machine.screenshot("7-zweite")
    machine.send_chars("geheim\n")
    machine.wait_for_file("/tmp/zweite-anna", timeout=30)

    # dasselbe nur mit Tasten, zurueck zur ersten
    machine.succeed("rm /tmp/session-* /tmp/zweite-*; systemctl restart greetd")
    qs_up()
    for key in ("down", "up", "tab", "shift-tab", "right", "left"):
        machine.send_key(key)
    machine.sleep(1)
    machine.screenshot("8-tasten")
    machine.send_key("ret")
    machine.sleep(1)
    machine.send_chars("geheim\n")
    machine.wait_for_file("/tmp/session-anna", timeout=30)
    machine.fail("ls /tmp/zweite-* /tmp/session-ben")

    # Maus startet auf dem Monitor mit dem Passwortfeld, hier dem zweiten
    def sway(cmd):
        sock = machine.succeed("ls -t /run/user/*/sway-ipc.* | head -1").strip()
        return machine.succeed(f"${pkgs.sway}/bin/swaymsg -s {sock} {cmd}")

    def outputs():
        return [o["name"] for o in json.loads(sway("-t get_outputs -r"))]

    def mouse_on():
        # Monitore, deren Mitte sich aendert, wenn die Maus weggeschoben wird
        run = machine.succeed("dirname $(ls -t /run/user/*/sway-ipc.* | head -1)").strip()
        disp = machine.succeed(f"cd {run} && ls -t wayland-* | grep -v lock | head -1").strip()
        def middles():
            return {o: machine.succeed(
                f"XDG_RUNTIME_DIR={run} WAYLAND_DISPLAY={disp} ${pkgs.grim}/bin/grim -c -t ppm -o {o} /tmp/bild.ppm;"
                " ${pkgs.imagemagick}/bin/magick /tmp/bild.ppm -gravity center -crop 80x80+0+0 +repage ppm:- | sha256sum"
            ) for o in outputs()}
        before = middles()
        sway("seat seat0 cursor set 5 5")
        machine.sleep(1)
        after = middles()
        return [o for o in before if before[o] != after[o]]

    machine.succeed("echo '{}' > /var/lib/login-screen/config.json; systemctl restart greetd")
    qs_up()
    first = outputs()[0]
    sway("create_output")
    machine.sleep(3)
    # nichts gewaehlt: der erste, auch wenn ein zweiter dazukommt
    assert mouse_on() == [first], "Maus nicht auf dem ersten Monitor"
    second = next(o for o in outputs() if o != first)
    machine.succeed(f"echo '{{\"monitor\":\"{second}\"}}' > /var/lib/login-screen/config.json; systemctl restart greetd")
    qs_up()
    sway("create_output")
    machine.sleep(5)
    found = mouse_on()
    assert found == [second], f"Maus nicht auf {second}, sondern {found}"
    machine.succeed("echo '{}' > /var/lib/login-screen/config.json")

    # Verknuepfungen im Paket werden abgelehnt
    machine.succeed("ln -s /etc/shadow /root/kaputt/x")
    machine.fail("login-screen install /root/kaputt")

    # Login-Screen stirbt -> ReGreet
    machine.succeed("systemctl restart greetd")
    qs_up()
    machine.succeed("pkill -9 quickshell")
    machine.wait_until_succeeds("pgrep '^.?regreet'", timeout=60)
    machine.sleep(8)
    machine.screenshot("9-regreet")
  '';
}
