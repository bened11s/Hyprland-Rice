# VM-Test mit Bildschirmfotos: nix build .#checks.x86_64-linux.ausschalten
{ pkgs }:
let
  off = verb: ''sh -c "exit-animation ${verb} & sleep 3; systemctl ${verb}"'';
  conf = pkgs.writeText "sway" ''
    output * bg #5577aa solid_color
    bindsym F1 exec ${off "poweroff"}
    bindsym F2 exec ${off "reboot"}
  '';
in pkgs.testers.runNixOSTest {
  name = "exit-splash"; skipLint = true;
  nodes.machine = { lib, ... }: {
    imports = [ ./. ];
    boot.kernelParams = [ "plymouth.ignore-serial-consoles" ];
    virtualisation.memorySize = 2048;
    virtualisation.cores = 4;
    virtualisation.qemu.options = [ "-vga none -device virtio-gpu-pci,xres=1280,yres=800" ];
    boot.consoleLogLevel = lib.mkForce 3;
    hardware.graphics.enable = true;
    fonts.packages = [ pkgs.rubik ];
    users.users.anna = { isNormalUser = true; };
    services.greetd.enable = true;
    services.greetd.settings.default_session = { user = "anna";
      command = "systemd-cat env WLR_RENDERER=pixman ${pkgs.sway}/bin/sway -c ${conf}"; };
  };
  testScript = ''
    import time
    def shoot(tag, key):
        machine.wait_until_succeeds("pgrep swaybg", timeout=90)
        machine.sleep(16)  # plymouth-quit kommt 12 s nach greetd
        machine.send_key(key)
        t0 = time.time()
        while time.time() - t0 < 12:
            try:
                machine.screenshot(f"{tag}-{time.time()-t0:05.2f}")
            except BaseException as e:
                print("ENDE", tag, time.time()-t0, repr(e)[:100]); break
        machine.wait_for_shutdown()
    machine.start(allow_reboot=False)
    machine.wait_for_unit("multi-user.target")
    machine.succeed("test $(boot-splash aus) = punkte && test $(boot-splash neustart) = kreisel")
    machine.fail("boot-splash aus ../x"); machine.fail("boot-splash neustart staub")
    shoot("neustart", "f2")
    machine.start()
    shoot("aus", "f1")
    machine.start()
    machine.wait_for_unit("multi-user.target")
    # Plymouth darf beim Ausschalten nicht noch einmal dazwischenfunken
    machine.fail("journalctl -b -1 | grep -E 'Show Plymouth (Reboot|Power Off)'")
    print(machine.execute("journalctl -b -1 -o short-precise --no-pager | grep -iE 'plymouth|greetd|exit-blank|poweroff|Power Off|quickshell' | tail -30")[1])
    machine.succeed("boot-splash aus sog && test $(boot-splash aus) = sog && test $(boot-splash) = netz")
  '';
}
