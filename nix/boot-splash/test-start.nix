# VM-Test fuer die Startanimation: nix build .#checks.x86_64-linux.start
# UEFI mit Firmware-Bild (simpledrm), der Grafiktreiber kommt wie amdgpu in der initrd.
# Danach muss die Animation bis zum Login-Screen stehen bleiben (Bilder ansehen).
{ pkgs }:
let
  # Attrappe statt Hyprland
  session = (pkgs.writeTextDir "share/wayland-sessions/test.desktop" ''
    [Desktop Entry]
    Name=Test
    Exec=${pkgs.writeShellScript "test-session" "touch /tmp/session-$USER; sleep 600"}
    DesktopNames=Test
  '').overrideAttrs { passthru.providedSessions = [ "test" ]; };
  wall = pkgs.runCommand "wall.jpg" { nativeBuildInputs = [ pkgs.imagemagick ]; }
    "magick -size 1280x800 gradient:steelblue-navy jpg:$out";
in pkgs.testers.runNixOSTest {
  name = "start-splash"; skipLint = true;
  nodes.machine = { lib, ... }: {
    imports = [ ./. ../login-screen ];
    qt.enable = true;
    qt.platformTheme = "kde";
    boot.loader.systemd-boot.enable = true;
    boot.loader.timeout = 0;
    virtualisation.useBootLoader = true;
    virtualisation.useEFIBoot = true;
    boot.kernelParams = [ "plymouth.ignore-serial-consoles" ];
    boot.initrd.kernelModules = [ "bochs" ];
    virtualisation.memorySize = 2048;
    virtualisation.cores = 4;
    virtualisation.qemu.options = [ "-vga std" ];
    boot.consoleLogLevel = lib.mkForce 3;
    hardware.graphics.enable = true;
    users.groups.anna = { };
    users.users.anna = { isNormalUser = true; group = "anna"; password = "geheim"; };
    services.displayManager.regreet.enable = true;
    services.displayManager.sessionPackages = [ session ];
    fonts.packages = [ pkgs.rubik pkgs.material-symbols ];
    systemd.tmpfiles.rules = lib.mkAfter [
      "C /var/lib/login-screen/users/anna/wallpaper.jpg - - - - ${wall}"
      "f /var/lib/login-screen/state/last.json 0644 greeter greeter - {\"user\":\"anna\"}"
    ];
  };
  testScript = ''
    import time
    machine.start()
    t0 = time.time()
    i = 0
    while time.time() - t0 < 45:
        i += 1
        machine.screenshot(f"{i:03d}-{time.time()-t0:05.2f}")
        time.sleep(0.2)
    machine.wait_for_unit("greetd.service")
    machine.wait_until_succeeds("pgrep -f '[q]uickshell.*-p|[q]s .*-p'", timeout=60)
    # Plymouth lebt, bis der Login da ist, und stoert ihn beim Beenden nicht
    machine.wait_for_unit("plymouth-quit.service")
    machine.fail("pgrep plymouthd")
    machine.succeed("test $(systemctl show -P ActiveEnterTimestampMonotonic greetd) -lt $(systemctl show -P ExecMainStartTimestampMonotonic plymouth-quit)")
    machine.fail("journalctl -b | grep -i 'ordering cycle'")
    # vorgeladen, dann hat der Login (als greeter) die Animation beendet
    print(machine.succeed("journalctl -b -o short-monotonic | grep -E 'gpu-ready|greetd.service|animation-ende|login-screen\\[|Plymouth'"))
    machine.succeed("journalctl -b -u animation-ende | grep -q Finished")
    machine.fail("journalctl -b -u animation-ende | grep -i fail")
    machine.sleep(2)
    machine.screenshot("login")
    machine.send_chars("geheim\n")
    machine.wait_for_file("/tmp/session-anna", timeout=30)
    # Login und Ende der Animation erst mit dem echten Grafiktreiber
    machine.succeed("test $(systemctl show -P ActiveEnterTimestampMonotonic gpu-ready) -le $(systemctl show -P ActiveEnterTimestampMonotonic greetd)")
    machine.succeed("journalctl -b -u gpu-ready | grep -q 'ohne' && exit 1 || true")
    machine.succeed("ls /sys/class/drm/card*/device/vendor")
  '';
}
