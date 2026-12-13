# VM-Test der Nutzerverwaltung (Dynamic Island > Nutzer):
#   nix build .#checks.x86_64-linux.konten
# Legt Konten ueber usermgr.py an, aendert und loescht sie.
{ pkgs, rice }:
let
  # git clone braucht ein Repo
  repo = pkgs.runCommand "rice-repo" { nativeBuildInputs = [ pkgs.git ]; } ''
    export HOME=$TMPDIR
    cp -r --no-preserve=mode,ownership ${rice} $out && cd $out
    find . -name '*.sh' -exec chmod +x {} + ; chmod +x config/dynamic-island/bin/* config/dynamic-island/scripts/*
    git init -q -b main && git add -A && git -c user.name=t -c user.email=t@t commit -qm t
  '';
in
pkgs.testers.runNixOSTest {
  name = "konten";
  nodes.machine = { lib, ... }: {
    imports = [ ./default.nix ];
    virtualisation.memorySize = 3072;
    virtualisation.cores = 4;
    virtualisation.diskSize = 4096;
    hardware.graphics.enable = true;
    services.displayManager.regreet.enable = true;
    # der Login-Screen selbst steht in test.nix
    systemd.services.greetd.wantedBy = lib.mkForce [ ];
    services.accounts-daemon.enable = true;
    security.polkit.enable = true;
    programs.fish.enable = true;
    environment.systemPackages = with pkgs; [
      (python3.withPackages (ps: with ps; [ pillow materialyoucolor dbus-python pygobject3 ]))
      git openssl imagemagick jq hyprland fontconfig quickshell dconf
    ];
    environment.etc."gitconfig".text = "[safe]\n\tdirectory = *\n";
    users.users.chef = { isNormalUser = true; password = "chef"; extraGroups = [ "wheel" ]; };
  };
  testScript = ''
    import json
    machine.wait_for_unit("multi-user.target")
    machine.wait_for_unit("accounts-daemon.service")

    MGR = "DYNAMIC_ISLAND_RICE_URL=file://${repo} python3 -I ${rice}/config/quickshell/dynamic-island/modules/services/user/usermgr.py "

    def mgr(args, stdin="", ok=True):
        r = json.loads(machine.succeed(f"printf '%s\\n' '{stdin}' | {MGR} {args}").strip().splitlines()[-1])
        assert r["ok"] == ok, (args, r)
        return r

    def user(name):
        return next((u for u in mgr("users")["users"] if u["user"] == name), None)

    with subtest("Anlegen"):
        mgr("user-add anna 'Anna Bär' 0", "geheim")
        anna = user("anna")
        assert anna["name"] == "Anna Bär" and not anna["admin"] and not anna["locked"], anna
        machine.succeed("test $(stat -c '%U %a' /home/anna | tr ' ' -) = anna-700")
        machine.succeed("grep '^anna:[$]6[$]' /etc/shadow")
        mgr("user-add anna Anna 0", "x", ok=False)
        mgr("user-add Anna! Anna 0", "x", ok=False)
        mgr("user-add ben Ben 0", "", ok=False)
        assert user("ben") is None
        machine.wait_until_succeeds("test $(stat -c %U /var/lib/login-screen/users/anna) = anna", timeout=20)

    with subtest("Aendern"):
        uid = anna["uid"]
        mgr(f"user-name {uid} Anna")
        assert user("anna")["name"] == "Anna"
        machine.succeed("magick -size 900x600 gradient:red-blue /tmp/bild.png")
        mgr(f"user-face {uid} /tmp/bild.png")
        assert user("anna")["face"] == "/var/lib/AccountsService/icons/anna", user("anna")
        machine.wait_until_succeeds("test -s /var/lib/login-screen/users/anna/face.png", timeout=20)
        old = machine.succeed("grep ^anna: /etc/shadow")
        mgr(f"user-password {uid}", "neu")
        assert machine.succeed("grep ^anna: /etc/shadow") != old
        mgr(f"user-admin {uid} 1")
        assert user("anna")["admin"]

    with subtest("Der letzte Administrator bleibt"):
        chef = user("chef")["uid"]
        mgr(f"user-admin {chef} 0")
        for op in (f"user-admin {uid} 0", f"user-lock {uid} 1", f"user-delete {uid} 1"):
            mgr(op, ok=False)
        mgr(f"user-admin {chef} 1")
        mgr(f"user-admin {uid} 0")
        assert not user("anna")["admin"]

    with subtest("Sperren"):
        mgr(f"user-lock {uid} 1")
        assert user("anna")["locked"]
        mgr(f"user-lock {uid} 0")
        assert not user("anna")["locked"]

    with subtest("Rebuild laesst das Konto stehen"):
        machine.succeed("/run/current-system/activate")
        assert user("anna")["name"] == "Anna"
        machine.succeed("grep '^anna:[$]6[$]' /etc/shadow")

    with subtest("Rice einrichten"):
        r = mgr("user-rice anna")
        print(machine.succeed("cat /home/anna/install-rice.log"))
        machine.succeed("test $(stat -Lc %U /home/anna/.config/hypr/hyprland.lua) = anna")
        machine.succeed("test -z \"$(find /home/anna -not -user anna -print -quit)\"")

    with subtest("Loeschen"):
        machine.succeed("touch /home/anna/wichtig")
        machine.succeed("loginctl enable-linger anna")
        machine.wait_until_succeeds("loginctl list-users | grep anna")
        mgr(f"user-delete {uid} 0", ok=False)
        machine.succeed("loginctl disable-linger anna; systemctl stop user@%s" % uid)
        machine.wait_until_fails("loginctl list-users | grep anna")
        mgr(f"user-delete {uid} 0")
        assert user("anna") is None
        machine.succeed("test $(stat -c %U /home/anna/wichtig) = root")
        mgr("user-add anna Anna 0", "x", ok=False)
        mgr("user-add clara Clara 1", "x")
        mgr(f"user-delete {user('clara')['uid']} 1")
        machine.fail("test -e /home/clara")
  '';
}
