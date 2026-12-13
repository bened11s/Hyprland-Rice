# Frisches System, nur das Modul und rice.users: steht danach die Rice?
{ testers, self }:

testers.runNixOSTest {
  name = "rice";
  defaults = {
    imports = [ self.nixosModules.default ];
    rice.users = [ "anna" ];
    users.users.anna = { isNormalUser = true; uid = 1000; };
    services.greetd = {
      enable = true;
      settings.default_session = { command = "start-hyprland"; user = "anna"; };
    };
    virtualisation = { memorySize = 4096; cores = 4; diskSize = 4096; qemu.options = [ "-vga none" "-device virtio-vga" ]; };
  };
  nodes.machine = { };
  # eigene Hyprland-Config, nur die Shell dazu
  nodes.nurshell = {
    rice.shellOnly = true;
    systemd.tmpfiles.settings.hypr = {
      "/home/anna/.config".d = { user = "anna"; group = "users"; };
      "/home/anna/.config/hypr".d = { user = "anna"; group = "users"; };
      "/home/anna/.config/hypr/hyprland.lua".f = {
        user = "anna";
        argument = ''hl.on("hyprland.start", function() hl.exec_cmd("/home/anna/.local/bin/dynamic-island shell -d") end)'';
      };
    };
  };
  testScript = ''
    start_all()
    machine.wait_for_unit("rice-setup-anna.service")
    home = "/home/anna"
    for f in ["hypr/hyprland.lua", "quickshell/dynamic-island/shell.qml", "hypr/scheme/current.lua"]:
        machine.succeed(f"runuser -u anna -- test -w {home}/.config/{f}")
    machine.succeed(f"test -x {home}/.config/dynamic-island/scripts/rice-shell")
    machine.succeed(f"find {home}/Pictures/Wallpapers -name '*.*' | grep -q .")

    # die Shell laeuft in der Sitzung
    machine.wait_until_succeeds("pgrep -u anna -x '.quickshell-wra'", timeout=120)
    machine.sleep(15)
    print(machine.execute("cat /run/user/1000/quickshell/by-id/*/log.log | tail -40")[1])
    machine.screenshot("desktop")

    # gleicher Stand: ein zweiter Lauf fasst nichts an
    machine.succeed(f"echo meins >> {home}/.config/hypr/apps.lua")
    machine.succeed("systemctl restart rice-setup-anna")
    machine.succeed(f"grep -q meins {home}/.config/hypr/apps.lua")
    # neuer Stand: Repo-Dateien frisch, eigene Einstellungen bleiben
    machine.succeed(f"echo '{{}}' > {home}/.config/dynamic-island/plugins.json; echo meins > {home}/.config/dynamic-island/scenes.json; echo alt > {home}/.local/state/dynamic-island/flake-stand")
    machine.succeed("systemctl restart rice-setup-anna")
    machine.fail(f"grep -q meins {home}/.config/hypr/apps.lua")
    machine.succeed(f"test -f {home}/.config/dynamic-island/plugins.json")
    machine.succeed(f"grep -q meins {home}/.config/dynamic-island/scenes.json")

    with subtest("nur die Shell"):
        nurshell.wait_for_unit("rice-setup-anna.service")
        nurshell.wait_until_succeeds("pgrep -u anna -x '.quickshell-wra'", timeout=120)
        nurshell.sleep(15)
        nurshell.screenshot("nur-shell")
        nurshell.succeed("grep -q hyprland.start /home/anna/.config/hypr/hyprland.lua")
        nurshell.fail("ls /home/anna/.config/hypr | grep -v -x -e hyprland.lua -e scheme")

        def sitzung(cmd):
            return ("runuser -u anna -- sh -c 'export XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-1"
                    + " HYPRLAND_INSTANCE_SIGNATURE=$(ls /run/user/1000/hypr); " + cmd + "'")

        nurshell.succeed(sitzung("/home/anna/.config/dynamic-island/scripts/lock.sh"))
        nurshell.wait_until_succeeds(sitzung("qs -c dynamic-island ipc call lock isLocked") + " | grep -qx true", timeout=20)
        nurshell.sleep(4)
        nurshell.screenshot("nur-shell-gesperrt")
        pid = nurshell.succeed("head -1 /run/user/1000/hypr/*/hyprland.lock").strip()
        nurshell.succeed(sitzung("/home/anna/.config/dynamic-island/scripts/session-exit.sh logout"))
        nurshell.wait_until_fails(f"kill -0 {pid}", timeout=20)
  '';
}
