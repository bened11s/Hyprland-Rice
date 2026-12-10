#!/usr/bin/env python3
"""Konten fuer modules/services/user: das eigene (User.qml), andere (Accounts.qml).

Eine JSON-Zeile je Aufruf ({"ok": ...}).

  info            {"user", "name", "face", "admin", "shell", "session"} – Login,
                  Anzeigename (GECOS), ~/.face, Gruppe wheel/sudo/admin,
                  Login-Shell, grafische Sitzung (logind, {} ohne systemd)
  pick            Bildauswahl (kdialog, sonst zenity) -> {"path": ""|pfad}
  face <pfad>     quadratisch auf 512 px zuschneiden -> ~/.face, dazu
                  AccountsService SetIconFile (Login-Bildschirm)
  name <name>     AccountsService SetRealName
  password        neues Passwort als erste Zeile auf stdin -> SHA-512-Hash
                  (openssl) -> AccountsService SetPassword; polkit fragt das
                  aktuelle Passwort ab (auth_admin)

Andere Konten (Einstellungen > Nutzer), <uid> ist das Ziel:

  users                       {"users": [{"uid", "user", "name", "face",
                              "admin", "locked", "self", "online"}]}
  user-add <login> <name> <0|1 Admin>   Passwort auf stdin
  user-name <uid> <name>
  user-admin <uid> <0|1>
  user-lock <uid> <0|1>
  user-face <uid> <pfad>
  user-password <uid>         Passwort auf stdin
  user-delete <uid> <0|1 Dateien mitloeschen>
  user-rice <login>           Rice als dieser Nutzer von GitHub einrichten

AccountsService: Bild und Name des eigenen Kontos gehen ohne Passwort
(change-own-user-data), alles andere nur ueber den polkit-Dialog. Das
Passwort steht nie in argv.
"""

import grp
import json
import os
import pwd
import re
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

FACE = Path(os.environ.get("DYNAMIC_ISLAND_FACE") or Path.home() / ".face")
RICE_URL = os.environ.get("DYNAMIC_ISLAND_RICE_URL") or "https://github.com/Gamecat-HD/Hyprland-Rice.git"
ACCOUNTS = "org.freedesktop.Accounts"
# Befehle fuer root nie aus dem PATH des Nutzers
SYSTEM_PATH = "/run/wrappers/bin:/run/current-system/sw/bin:/usr/local/bin:/usr/bin:/bin"
# hierhin kopiert AccountsService die Bilder anderer Konten
ICONS = Path("/var/lib/AccountsService/icons")


def out(**data) -> None:
    print(json.dumps({"ok": True, **data}, ensure_ascii=False), flush=True)


def fail(msg: str) -> None:
    print(json.dumps({"ok": False, "error": msg}, ensure_ascii=False), flush=True)
    sys.exit(0)


def busctl(*args: str) -> subprocess.CompletedProcess:
    # "--": Namen und Pfade duerfen mit einem Strich anfangen
    return subprocess.run(["busctl", "--system", "--timeout=300", "--json=short", "--", *args],
                          capture_output=True, text=True)


def props(uid: int, *names: str) -> dict:
    # legt das Objekt an, falls der Dienst das Konto noch nicht kennt
    busctl("call", ACCOUNTS, "/org/freedesktop/Accounts", ACCOUNTS, "FindUserById", "x", str(uid))
    res = busctl("get-property", ACCOUNTS, f"/org/freedesktop/Accounts/User{uid}", ACCOUNTS + ".User", *names)
    return dict(zip(names, (json.loads(line)["data"] for line in res.stdout.splitlines()))) if res.returncode == 0 else {}


def known(uid: int) -> bool:
    """Meint der Dienst mit der uid dasselbe Konto? Nach dem Loeschen zeigt
    eine neu vergebene uid dort noch kurz auf das alte."""
    for _ in range(50):
        if props(uid, "UserName").get("UserName") == pwd.getpwuid(uid).pw_name:
            return True
        time.sleep(0.1)
    return False


def manager(method: str, sig: str, *args: str) -> str:
    return problem(method, busctl("call", ACCOUNTS, "/org/freedesktop/Accounts", ACCOUNTS, method, sig, *args))


def accounts(method: str, sig: str, *args: str, uid: int | None = None) -> str:
    """Methode eines Kontos (ohne uid: des eigenen); "" bei Erfolg, sonst die Fehlermeldung."""
    if uid is None:
        uid = os.getuid()
    if not known(uid):
        return "Der Kontendienst kennt das Konto noch nicht"
    return problem(method, busctl("call", ACCOUNTS, f"/org/freedesktop/Accounts/User{uid}",
                                  ACCOUNTS + ".User", method, sig, *args))


def problem(method: str, res: subprocess.CompletedProcess) -> str:
    if res.returncode == 0:
        return ""
    err = res.stderr.strip()
    # polkit-Dialog abgebrochen oder falsches Passwort
    if "NotAuthorized" in err or "not authorized" in err.lower() or "PermissionDenied" in err:
        return "Nicht berechtigt"
    return err or f"{method} fehlgeschlagen"


def session() -> dict:
    """Grafische Sitzung ueber logind: Start (Unix-Sekunden), Desktop, Art, TTY."""
    def run(*cmd):
        res = subprocess.run(cmd, capture_output=True, text=True)
        return res.stdout.strip() if res.returncode == 0 else ""
    sid = os.environ.get("XDG_SESSION_ID") or run("loginctl", "show-user", str(os.getuid()), "-p", "Display", "--value")
    if not sid:
        return {}
    props = dict(line.split("=", 1) for line in run(
        "loginctl", "show-session", sid, "-p", "Desktop", "-p", "Type", "-p", "TTY").splitlines() if "=" in line)
    # Timestamp gibt loginctl nur lokalisiert aus, D-Bus liefert Mikrosekunden
    path = run("busctl", "--system", "call", "org.freedesktop.login1", "/org/freedesktop/login1",
               "org.freedesktop.login1.Manager", "GetSession", "s", sid).split(" ", 1)[-1].strip('"')
    stamp = run("busctl", "--system", "get-property", "org.freedesktop.login1", path,
                "org.freedesktop.login1.Session", "Timestamp").split(" ")[-1] if path else ""
    return {"since": int(stamp) // 1_000_000 if stamp.isdigit() else 0,
            "desktop": props.get("Desktop", ""), "type": props.get("Type", ""), "tty": props.get("TTY", "")}


def is_admin(entry) -> bool:
    return bool({grp.getgrgid(g).gr_name for g in os.getgrouplist(entry.pw_name, entry.pw_gid)}
                & {"wheel", "sudo", "admin"})


def display_name(entry) -> str:
    return entry.pw_gecos.split(",")[0].strip() or entry.pw_name


def face_of(user: str) -> str:
    """Bild des eigenen Kontos; hat ein Administrator ein neueres gesetzt, dieses."""
    faces = [f for f in (FACE, ICONS / user) if f.is_file()]
    return str(max(faces, key=lambda f: f.stat().st_mtime)) if faces else ""


def op_info(_args):
    entry = pwd.getpwuid(os.getuid())
    out(user=entry.pw_name, name=display_name(entry), face=face_of(entry.pw_name),
        admin=is_admin(entry), shell=Path(entry.pw_shell).name, session=session())


def op_pick(_args):
    start = str(Path.home() / "Pictures") if (Path.home() / "Pictures").is_dir() else str(Path.home())
    filters = "*.png *.jpg *.jpeg *.webp *.gif *.bmp"
    if shutil.which("kdialog"):
        cmd = ["kdialog", "--title", "Profilbild wählen", "--getopenfilename", start, f"Bilder ({filters})"]
    elif shutil.which("zenity"):
        cmd = ["zenity", "--file-selection", "--title=Profilbild wählen", f"--file-filter=Bilder | {filters}"]
    else:
        fail("Kein Dateidialog (kdialog oder zenity)")
    res = subprocess.run(cmd, capture_output=True, text=True)
    out(path=res.stdout.strip() if res.returncode == 0 else "")


def crop(src: str, target: str, path: Path) -> None:
    res = subprocess.run(["magick", f"{src}[0]", "-auto-orient", "-resize", "512x512^",
                          "-gravity", "center", "-extent", "512x512", "-strip", target],
                         capture_output=True, text=True)
    if res.returncode != 0 or not path.is_file():
        path.unlink(missing_ok=True)
        fail("Kein lesbares Bild")


def image_arg(args) -> str:
    src = args[0] if args else ""
    if src.startswith("file://"):
        from urllib.parse import unquote
        src = unquote(src[7:])
    if not Path(src).is_file():
        fail("Datei nicht gefunden")
    return src


def op_face(args):
    src = image_arg(args)
    # Erst in eine Nachbardatei, dann ersetzen: ein kaputtes Bild laesst das alte stehen
    tmp = FACE.with_name(FACE.name + ".tmp")
    crop(src, f"png:{tmp}", tmp)
    os.replace(tmp, FACE)
    # Login-Bildschirm; ohne AccountsService bleibt es beim ~/.face
    warn = accounts("SetIconFile", "s", str(FACE))
    out(face=str(FACE), warning=warn)


def name_arg(args) -> str:
    name = " ".join(args).strip()
    if not name:
        fail("Name ist leer")
    if len(name) > 64 or any(c in name for c in ":,\n\r"):
        fail("Name darf keine Doppelpunkte oder Kommas enthalten")
    return name


def op_name(args):
    name = name_arg(args)
    err = accounts("SetRealName", "s", name)
    if err:
        fail(err)
    out(name=name)


def hash_from_stdin() -> str:
    password = sys.stdin.readline().rstrip("\n")
    if not password:
        fail("Passwort ist leer")
    res = subprocess.run(["openssl", "passwd", "-6", "-stdin"], input=password + "\n",
                         capture_output=True, text=True)
    hashed = res.stdout.strip()
    if res.returncode != 0 or not hashed.startswith("$6$"):
        fail("Hash fehlgeschlagen")
    return hashed


def op_password(_args):
    done(accounts("SetPassword", "ss", hash_from_stdin(), ""))


# ---- Andere Konten ----

def done(err: str) -> None:
    if err:
        fail(err)
    out()


def people() -> list:
    """Konten von Menschen: wie der Login-Screen, ohne Dienste und nobody."""
    return [e for e in pwd.getpwall()
            if 1000 <= e.pw_uid < 60000 and Path(e.pw_shell).name not in ("nologin", "false")]


def online_uids() -> set:
    res = subprocess.run(["loginctl", "list-users", "--json=short"], capture_output=True, text=True)
    return {u["uid"] for u in json.loads(res.stdout)} if res.returncode == 0 else set()


def op_users(_args):
    online = online_uids()
    users = []
    for e in people():
        own = e.pw_uid == os.getuid()
        p = props(e.pw_uid, "UserName", "IconFile", "Locked")
        if p.get("UserName") != e.pw_name:
            p = {}
        icon = face_of(e.pw_name) if own else p.get("IconFile", "")
        users.append({"uid": e.pw_uid, "user": e.pw_name, "name": display_name(e),
                      "face": icon if icon and os.access(icon, os.R_OK) else "",
                      "admin": is_admin(e), "locked": p.get("Locked", False),
                      "self": own, "online": e.pw_uid in online})
    users.sort(key=lambda u: (not u["self"], u["name"].casefold()))
    out(users=users)


def target(args):
    """Das Konto zu args[0]; nie das eigene, das bedient die Seite Konto."""
    entry = next((e for e in people() if args and str(e.pw_uid) == args[0]), None)
    if entry is None:
        fail("Konto nicht gefunden")
    if entry.pw_uid == os.getuid():
        fail("Geht nicht beim eigenen Konto")
    return entry


def flag(args, i: int) -> bool:
    if len(args) <= i or args[i] not in ("0", "1"):
        fail("Aufruf: 0 oder 1 fehlt")
    return args[i] == "1"


def keep_an_admin(entry) -> None:
    if is_admin(entry) and not any(is_admin(e) for e in people() if e.pw_uid != entry.pw_uid):
        fail("Der einzige Administrator")


def op_user_add(args):
    login = args[0] if args else ""
    admin = flag(args, 2)
    name = name_arg(args[1:2])
    if not re.fullmatch(r"[a-z][a-z0-9_-]{0,30}", login):
        fail("Ungültiger Benutzername")
    try:
        pwd.getpwnam(login)
        fail("Den Benutzernamen gibt es schon")
    except KeyError:
        pass
    # Reste eines geloeschten Kontos: gehoeren jemand anderem
    if os.path.lexists(f"/home/{login}"):
        fail(f"Den Ordner /home/{login} gibt es schon")
    hashed = hash_from_stdin()
    err = manager("CreateUser", "ssi", login, name, "1" if admin else "0")
    if err:
        fail(err)
    err = accounts("SetPassword", "ss", hashed, "", uid=pwd.getpwnam(login).pw_uid)
    if err:
        fail(f"Konto angelegt, aber ohne Passwort: {err}")
    out(user=login)


def op_user_name(args):
    entry = target(args)
    done(accounts("SetRealName", "s", name_arg(args[1:]), uid=entry.pw_uid))


def op_user_admin(args):
    entry, admin = target(args), flag(args, 1)
    if not admin:
        keep_an_admin(entry)
    done(accounts("SetAccountType", "i", "1" if admin else "0", uid=entry.pw_uid))


def op_user_lock(args):
    entry, lock = target(args), flag(args, 1)
    if lock:
        keep_an_admin(entry)
    done(accounts("SetLocked", "b", "true" if lock else "false", uid=entry.pw_uid))


def op_user_face(args):
    entry, src = target(args), image_arg(args[1:])
    with tempfile.TemporaryDirectory() as d:
        # JPEG: der Dienst nimmt hoechstens 1 MB
        tmp = Path(d) / entry.pw_name
        crop(src, f"jpg:{tmp}", tmp)
        err = accounts("SetIconFile", "s", str(tmp), uid=entry.pw_uid)
    done(err)


def op_user_password(args):
    entry = target(args)
    done(accounts("SetPassword", "ss", hash_from_stdin(), "", uid=entry.pw_uid))


def as_root(*cmd: str) -> subprocess.CompletedProcess:
    # SHELL: pkexec lehnt Shells ab, die nicht in /etc/shells stehen (NixOS)
    return subprocess.run(["pkexec", shutil.which(cmd[0], path=SYSTEM_PATH) or cmd[0], *cmd[1:]], stdin=subprocess.DEVNULL,
                          capture_output=True, text=True, env={**os.environ, "SHELL": "/bin/sh"})


def op_user_delete(args):
    entry, wipe = target(args), flag(args, 1)
    keep_an_admin(entry)
    # userdel -f raeumt auch unter laufenden Sitzungen auf
    if entry.pw_uid in online_uids():
        fail("Erst abmelden")
    err = manager("DeleteUser", "xb", str(entry.pw_uid), "true" if wipe else "false")
    if err:
        fail(err)
    # Erst wenn der Dienst das alte Konto vergessen hat, darf ein neues dessen uid bekommen
    for _ in range(50):
        if not props(entry.pw_uid, "UserName"):
            break
        time.sleep(0.1)
    # Die uid bekommt das naechste neue Konto – ohne das gehoerten ihm die alten Dateien
    if not wipe and os.path.isdir(entry.pw_dir) and entry.pw_dir.startswith("/home/"):
        if as_root("chown", "-R", "root:root", entry.pw_dir).returncode != 0:
            fail(f"Konto gelöscht, aber {entry.pw_dir} gehört noch der alten Nummer {entry.pw_uid}")
    out()


def op_user_rice(args):
    entry = next((e for e in people() if args and e.pw_name == args[0]), None)
    if entry is None:
        fail("Konto nicht gefunden")
    script = ('cd || exit 1; [ -e hyprland-rice ] || git clone --quiet -- "$1" hyprland-rice || exit 1; '
              # install.sh meldet auch fehlende Extras als Fehler; es zaehlt, ob die Config steht
              './hyprland-rice/install.sh -y >install-rice.log 2>&1; '
              '[ -e .config/hypr/hyprland.lua ] && [ -e .config/quickshell/dynamic-island/shell.qml ]')
    res = as_root("runuser", "-u", entry.pw_name, "--", "/usr/bin/env", "-i",
                  f"HOME={entry.pw_dir}", f"USER={entry.pw_name}", f"LOGNAME={entry.pw_name}",
                  f"SHELL={entry.pw_shell}", f"PATH={SYSTEM_PATH}", "LANG=C.UTF-8",
                  "sh", "-c", script, "sh", RICE_URL)
    if res.returncode in (126, 127):
        fail("Nicht berechtigt")
    if res.returncode != 0:
        fail(f"Dynamic Island nicht eingerichtet: {res.stderr.strip()[-200:]}")
    out()


OPS = {"info": op_info, "pick": op_pick, "face": op_face, "name": op_name, "password": op_password,
       "users": op_users, "user-add": op_user_add, "user-name": op_user_name, "user-admin": op_user_admin,
       "user-lock": op_user_lock, "user-face": op_user_face, "user-password": op_user_password,
       "user-delete": op_user_delete, "user-rice": op_user_rice}

if __name__ == "__main__":
    if len(sys.argv) < 2 or sys.argv[1] not in OPS:
        fail("Aufruf: usermgr.py " + "|".join(OPS))
    OPS[sys.argv[1]](sys.argv[2:])
