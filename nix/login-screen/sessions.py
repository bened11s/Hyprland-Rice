"""Sitzungen (wayland-sessions/*.desktop) als JSON fuer den Login-Screen."""
import configparser, glob, json, os, re, shlex, sys

out = []
for path in sorted(glob.glob(sys.argv[1] + "/share/wayland-sessions/*.desktop")):
    ini = configparser.RawConfigParser(strict=False)
    ini.optionxform = str
    ini.read(path)
    d = ini["Desktop Entry"]
    if d.get("NoDisplay", "").lower() == "true" or d.get("Hidden", "").lower() == "true":
        continue
    id = os.path.basename(path).removesuffix(".desktop")
    out.append({
        "id": id,
        "name": d.get("Name", id),
        "exec": shlex.split(re.sub(r"%[a-zA-Z]", "", d["Exec"])),
        "desktop": d.get("DesktopNames", id).strip(";").replace(";", ":"),
    })
json.dump(out, sys.stdout)
