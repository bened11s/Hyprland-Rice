import fcntl
import json
import os
import re
import shutil
import subprocess
import tempfile
from pathlib import Path

from dynamic_island.utils.colour import get_dynamic_colours
from dynamic_island.utils.io import log_exception
from dynamic_island.utils.paths import (
    atomic_write,
    c_state_dir,
    config_dir,
    data_dir,
    get_config,
    scheme_path,
    templates_dir,
    theme_dir,
    user_templates_dir,
    wallpaper_path_path,
)
from dynamic_island.utils.scheme import get_scheme


def gen_conf(colours: dict[str, str]) -> str:
    conf = ""
    for name, colour in colours.items():
        conf += f"${name} = {colour}\n"
    return conf


def gen_lua(colours: dict[str, str]) -> str:
    lua = "return {\n"
    for name, colour in colours.items():
        lua += f'  {name} = "{colour}",\n'
    lua += "}"
    return lua


def gen_scss(colours: dict[str, str]) -> str:
    scss = ""
    for name, colour in colours.items():
        scss += f"${name}: #{colour};\n"
    return scss


def gen_replace(colours: dict[str, str], template: Path, hash: bool = False) -> str:
    new_template = template.read_text()
    for name, colour in colours.items():
        new_template = new_template.replace(f"{{{{ ${name} }}}}", f"#{colour}" if hash else colour)
    return new_template


def gen_replace_dynamic(colours: dict[str, str], template: Path, mode: str) -> str:
    def fill_colour(match: re.Match) -> str:
        data = match.group(1).strip().split(".")
        if len(data) != 2:
            return match.group()
        col, form = data
        if col not in colours_dyn or not hasattr(colours_dyn[col], form):
            return match.group()
        return getattr(colours_dyn[col], form)

    # match atomic {{ . }} pairs
    dotField = r"\{\{((?:(?!\{\{|\}\}).)*)\}\}"

    # match {{ mode }}
    modeField = r"\{\{\s*mode\s*\}\}"

    colours_dyn = get_dynamic_colours(colours)
    template_content = template.read_text()

    template_filled = re.sub(dotField, fill_colour, template_content)
    template_filled = re.sub(modeField, mode, template_filled)

    return template_filled


def hex_to_ansi(c: str, *i: int) -> str:
    """Hex to ANSI sequence (e.g. ffffff, 11 -> \x1b]11;rgb:ff/ff/ff\x1b\\)"""
    return f"\x1b]{';'.join(map(str, i))};rgb:{c[0:2]}/{c[2:4]}/{c[4:6]}\x1b\\"


def gen_sequences(colours: dict[str, str]) -> str:
    """
    10: foreground
    11: background
    12: cursor
    17: selection
    4:
        0 - 7: normal colours
        8 - 15: bright colours
        16+: 256 colours
    """
    return (
        hex_to_ansi(colours["onSurface"], 10)
        + hex_to_ansi(colours["surface"], 11)
        + hex_to_ansi(colours["secondary"], 12)
        + hex_to_ansi(colours["secondary"], 17)
        + hex_to_ansi(colours["term0"], 4, 0)
        + hex_to_ansi(colours["term1"], 4, 1)
        + hex_to_ansi(colours["term2"], 4, 2)
        + hex_to_ansi(colours["term3"], 4, 3)
        + hex_to_ansi(colours["term4"], 4, 4)
        + hex_to_ansi(colours["term5"], 4, 5)
        + hex_to_ansi(colours["term6"], 4, 6)
        + hex_to_ansi(colours["term7"], 4, 7)
        + hex_to_ansi(colours["term8"], 4, 8)
        + hex_to_ansi(colours["term9"], 4, 9)
        + hex_to_ansi(colours["term10"], 4, 10)
        + hex_to_ansi(colours["term11"], 4, 11)
        + hex_to_ansi(colours["term12"], 4, 12)
        + hex_to_ansi(colours["term13"], 4, 13)
        + hex_to_ansi(colours["term14"], 4, 14)
        + hex_to_ansi(colours["term15"], 4, 15)
        + hex_to_ansi(colours["primary"], 4, 16)
        + hex_to_ansi(colours["secondary"], 4, 17)
        + hex_to_ansi(colours["tertiary"], 4, 18)
    )


@log_exception
def apply_terms(sequences: str) -> None:
    state = c_state_dir / "sequences.txt"
    state.parent.mkdir(parents=True, exist_ok=True)
    state.write_text(sequences)

    pts_path = Path("/dev/pts")
    for pt in pts_path.iterdir():
        if pt.name.isdigit():
            try:
                # Use non-blocking write with timeout to prevent hangs
                import os

                fd = os.open(str(pt), os.O_WRONLY | os.O_NONBLOCK | os.O_NOCTTY)
                try:
                    os.write(fd, sequences.encode())
                finally:
                    os.close(fd)
            except (PermissionError, OSError, BlockingIOError):
                # Skip terminals that are busy, closed, or inaccessible
                pass


@log_exception
def apply_hypr(colours: dict[str, str]) -> None:
    # Laufende hyprlang-Sitzung und naechster Lua-Login muessen dieselbe
    # Palette bekommen, nicht die alte Palette des jeweils anderen Parsers.
    atomic_write(config_dir / "hypr/scheme/current.conf", gen_conf(colours))
    atomic_write(config_dir / "hypr/scheme/current.lua", gen_lua(colours))


@log_exception
def apply_hyprlock(colours: dict[str, str]) -> None:
    """Farbdatei fuer den Sperrbildschirm.

    Das Layout (~/.config/hypr/hyprlock.conf) ist handgeschrieben und bleibt
    unangetastet; es holt sich diese Datei per `source`. hyprlock liest sie
    beim Start, ein laufender Lockscreen aendert seine Farben also nicht mehr.
    """
    template = gen_replace(colours, templates_dir / "hyprlock.conf")
    atomic_write(config_dir / "hypr/scheme/hyprlock.conf", template)


GRUB_FONT_REGULAR = "/usr/share/fonts/TTF/JetBrainsMonoNerdFontMono-Regular.ttf"
GRUB_FONT_BOLD = "/usr/share/fonts/TTF/JetBrainsMonoNerdFontMono-Bold.ttf"


def _grub_font(src: str, size: int, out: Path) -> None:
    """grub-mkfont aus einer TTF; Nerd-Font-Glyphen-Warnungen stumm schlucken."""
    subprocess.run(
        ["grub-mkfont", "-s", str(size), "-o", str(out), src],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        check=True,
    )


def _grub_select_pixmaps(primary: str, out_dir: Path) -> None:
    """9-slice-Highlight in der Akzentfarbe fuer den ausgewaehlten Menueeintrag.

    GRUB streckt n/s horizontal, e/w vertikal und c in beide Richtungen;
    die Ecken bleiben in Originalgroesse. Der Eckenradius ist bewusst klein
    (8px): die selected-Pixmap wird in GRUB um EckeTop+EckeUnten-1 hoeher als
    item_height (content_height = item_height). Ein voller Radius (H/2) wuerde
    die Pille doppelt so hoch machen und mit dem Nachbar-Item ueberlappen.
    Master 400x48 mit Radius 8 passt zu item_height = 48 in theme.txt.
    """
    colour = f"#{primary}"
    master = out_dir / "_master.png"
    subprocess.run(
        ["magick", "-size", "400x48", "xc:none", "-fill", colour,
         "-draw", "roundrectangle 0,0 399,47 8,8", str(master)],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        check=True,
    )
    crops = {
        "nw": "8x8+0+0", "ne": "8x8+392+0",
        "sw": "8x8+0+40", "se": "8x8+392+40",
        "n": "1x8+200+0", "s": "1x8+200+40",
        "w": "8x1+0+24", "e": "8x1+392+24",
        "c": "1x1+200+24",
    }
    for name, geom in crops.items():
        subprocess.run(
            ["magick", str(master), "-crop", geom, "+repage",
             str(out_dir / f"select_{name}.png")],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=True,
        )
    master.unlink(missing_ok=True)


@log_exception
def apply_grub(colours: dict[str, str], mode: str) -> None:
    """GRUB-Theme aus Schema + aktuellem Wallpaper (geblurrt) neu erzeugen.

    Schreibt zunaechst in den User-Staging-Ordner und kopiert dann per sudo
    nach /boot/grub/themes/dynamic-island/; danach grub-mkconfig. Ohne
    passwortloses sudo schlaegt der sudo-Teil still fehl und das Theme wird
    erst beim naechsten erfolgreichen Lauf aktiv.
    """
    try:
        wall = wallpaper_path_path.read_text().strip()
    except OSError:
        return
    if not wall or not Path(wall).is_file():
        return

    staging = c_state_dir / "grub"
    staging.mkdir(parents=True, exist_ok=True)

    # Hintergrund: Wallpaper auf 1920x1080 (cover) + abdunkeln + stark blur,
    # aehnlich wie hyprlock (blur 5x12, brightness 0.44).
    subprocess.run(
        ["magick", wall, "-resize", "1920x1080^", "-gravity", "center",
         "-extent", "1920x1080", "-modulate", "100,44", "-blur", "0x24",
         str(staging / "background.png")],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        check=True,
    )

    _grub_select_pixmaps(colours["primary"], staging)

    # Fonts; die Namen in der pf2 ("JetBrainsMono NFM Regular|Bold <size>")
    # muessen zu den item_font/selected_item_font/label-font in theme.txt passen.
    _grub_font(GRUB_FONT_REGULAR, 28, staging / "jetbrainsmono-regular-28.pf2")
    _grub_font(GRUB_FONT_BOLD, 28, staging / "jetbrainsmono-bold-28.pf2")
    _grub_font(GRUB_FONT_REGULAR, 18, staging / "jetbrainsmono-regular-18.pf2")

    (staging / "theme.txt").write_text(
        gen_replace(colours, templates_dir / "grub/theme.txt", hash=True)
    )

    # nach /boot/grub kopieren + grub.cfg neu bauen
    subprocess.run(
        ["sudo", "-n", "mkdir", "-p", "/boot/grub/themes/dynamic-island"],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        check=True,
    )
    subprocess.run(
        ["sudo", "-n", "cp", "-rf", str(staging) + "/.",
         "/boot/grub/themes/dynamic-island/"],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        check=True,
    )
    subprocess.run(
        ["sudo", "-n", "grub-mkconfig", "-o", "/boot/grub/grub.cfg"],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        check=True,
    )


@log_exception
def apply_discord(scss: str) -> None:
    with tempfile.TemporaryDirectory("w") as tmp_dir:
        (Path(tmp_dir) / "_colours.scss").write_text(scss)
        conf = subprocess.check_output(["sass", "-I", tmp_dir, templates_dir / "discord.scss"], text=True)

    for client in "Equicord", "Vencord", "BetterDiscord", "equibop", "vesktop", "legcord":
        atomic_write(config_dir / client / "themes/dynamic-island.theme.css", conf)


@log_exception
def apply_pandora(colours: dict[str, str], mode: str) -> None:
    template = gen_replace(colours, templates_dir / "pandora.json", hash=True)
    template = template.replace("{{ $mode }}", mode)
    atomic_write(data_dir / "PandoraLauncher/themes/dynamic-island.json", template)


@log_exception
def apply_spicetify(colours: dict[str, str], mode: str) -> None:
    template = gen_replace(colours, templates_dir / f"spicetify-{mode}.ini")
    atomic_write(config_dir / "spicetify/Themes/dynamic-island/color.ini", template)


@log_exception
def apply_fuzzel(colours: dict[str, str]) -> None:
    template = gen_replace(colours, templates_dir / "fuzzel.ini")
    atomic_write(config_dir / "fuzzel/fuzzel.ini", template)


@log_exception
def apply_btop(colours: dict[str, str]) -> None:
    template = gen_replace(colours, templates_dir / "btop.theme", hash=True)
    if atomic_write(config_dir / "btop/themes/dynamic-island.theme", template):
        subprocess.run(["killall", "-USR2", "btop"], stderr=subprocess.DEVNULL)


@log_exception
def apply_nvtop(colours: dict[str, str]) -> None:
    template = gen_replace(colours, templates_dir / "nvtop.colors", hash=True)
    atomic_write(config_dir / "nvtop/nvtop.colors", template)


@log_exception
def apply_htop(colours: dict[str, str]) -> None:
    template = gen_replace(colours, templates_dir / "htop.theme", hash=True)
    if atomic_write(config_dir / "htop/htoprc", template):
        subprocess.run(["killall", "-USR2", "htop"], stderr=subprocess.DEVNULL)


def sync_papirus_colors(hex_color: str) -> None:
    """Sync Papirus folder icon colors using hue/saturation analysis"""
    try:
        result = subprocess.run(["which", "papirus-folders"], capture_output=True, check=False)
        if result.returncode != 0:
            return
    except Exception:
        return

    papirus_paths = [
        Path("/usr/share/icons/Papirus"),
        Path("/usr/share/icons/Papirus-Dark"),
        Path.home() / ".local/share/icons/Papirus",
        Path.home() / ".icons/Papirus",
    ]

    if not any(p.exists() for p in papirus_paths):
        return

    r = int(hex_color[0:2], 16)
    g = int(hex_color[2:4], 16)
    b = int(hex_color[4:6], 16)

    # Brightness and saturation
    max_val = max(r, g, b)
    min_val = min(r, g, b)
    brightness = max_val
    saturation = 0 if max_val == 0 else ((max_val - min_val) * 100) // max_val

    # Low saturation = grayscale
    if saturation < 20:
        if brightness < 85:
            color = "black"
        elif brightness < 170:
            color = "grey"
        else:
            color = "white"
    # Medium-low saturation with high brightness = pale variants
    elif saturation < 60 and brightness > 180:
        use_pale = True
        color = _determine_hue_color(r, g, b, brightness, use_pale)
    else:
        color = _determine_hue_color(r, g, b, brightness, False)

    try:
        subprocess.Popen(
            ["sudo", "-n", "papirus-folders", "-C", color, "-u"],
            stderr=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            start_new_session=True,
        )
    except Exception:
        pass


def _determine_hue_color(r: int, g: int, b: int, brightness: int, use_pale: bool) -> str:
    if b > r and b > g:
        # Blue dominant
        r_ratio = (r * 100) // b if b > 0 else 0
        g_ratio = (g * 100) // b if b > 0 else 0
        rg_diff = abs(r - g)

        if r_ratio > 70 and g_ratio > 70:
            # Both R and G high relative to B = light blue/periwinkle
            if rg_diff < 15:
                return "blue"
            elif r > g:
                return "violet"
            else:
                return "cyan"
        elif r_ratio > 60 and r > g:
            return "violet"
        elif g_ratio > 60 and g > r:
            return "cyan"
        else:
            return "blue"
    elif r > g and r > b:
        # Red dominant
        if g > b + 30:
            # Orange/yellow-ish/brown
            rg_ratio = (g * 100) // r if r > 0 else 0
            if use_pale:
                if rg_ratio > 70 and brightness < 220:
                    return "palebrown"
                else:
                    return "paleorange"
            else:
                if rg_ratio > 70 and brightness < 180:
                    return "brown"
                else:
                    return "orange"
        elif b > g + 20:
            return "pink"
        else:
            return "pink" if use_pale else "red"
    elif g > r and g > b:
        # Green dominant
        if r > b + 30:
            return "yellow"
        else:
            return "green"
    else:
        return "grey"


@log_exception
def apply_gtk(colours: dict[str, str], mode: str, icon_theme: str | None = None) -> None:
    gtk_template = gen_replace(colours, templates_dir / "gtk.css", hash=True)
    thunar_template = gen_replace(colours, templates_dir / "thunar.css", hash=True)

    for gtk_version in ["gtk-3.0", "gtk-4.0"]:
        gtk_config_dir = config_dir / gtk_version
        atomic_write(gtk_config_dir / "gtk.css", gtk_template)
        atomic_write(gtk_config_dir / "thunar.css", thunar_template)

    gtk_theme = get_config().get("theme", {}).get(
        "gtkThemeDark" if mode == "dark" else "gtkThemeLight", "adw-gtk3-dark" if mode == "dark" else "adw-gtk3"
    )
    subprocess.run(["dconf", "write", "/org/gnome/desktop/interface/gtk-theme", repr(gtk_theme)])
    subprocess.run(["dconf", "write", "/org/gnome/desktop/interface/color-scheme", f"'prefer-{mode}'"])
    gtk_icon_theme = icon_theme if icon_theme is not None else f"Papirus-{mode.capitalize()}"
    subprocess.run(["dconf", "write", "/org/gnome/desktop/interface/icon-theme", f"'{gtk_icon_theme}'"])

    if gtk_icon_theme.lower().startswith("papirus"):
        sync_papirus_colors(colours["primary"])


@log_exception
def apply_qt(colours: dict[str, str], mode: str, icon_theme: str | None = None) -> None:
    colours = gen_replace(colours, templates_dir / f"qt{mode}.colors", hash=True)
    atomic_write(config_dir / "qtengine/dynamic-island.colors", colours)

    config = (templates_dir / "qtengine.json").read_text()
    config = config.replace("{{ $mode }}", mode.capitalize())
    if icon_theme is not None:
        config = config.replace(f'"iconTheme": "Papirus-{mode.capitalize()}"', f'"iconTheme": "{icon_theme}"')
    atomic_write(config_dir / "qtengine/config.json", config)


@log_exception
def apply_warp(colours: dict[str, str], mode: str) -> None:
    warp_mode = "darker" if mode == "dark" else "lighter"

    template = gen_replace(colours, templates_dir / "warp.yaml", hash=True)
    template = template.replace("{{ $warp_mode }}", warp_mode)
    atomic_write(data_dir / "warp-terminal/themes/dynamic-island.yaml", template)


@log_exception
def apply_chromium(colours: dict[str, str]) -> None:
    surface_hex = colours["surface"]
    theme_color = f"#{surface_hex}"
    browsers = [
        ("chromium", Path("/etc/chromium/policies/managed")),
        ("brave", Path("/etc/brave/policies/managed")),
        ("google-chrome-stable", Path("/etc/opt/chrome/policies/managed")),
    ]

    for cmd, policy_dir in browsers:
        if shutil.which(cmd) is None:
            continue
        if not policy_dir.is_dir():
            subprocess.run(["sudo", "-n", "mkdir", "-p", str(policy_dir)], stderr=subprocess.DEVNULL)
        if not policy_dir.is_dir():
            print(f"Unable to create {policy_dir} directory")
            continue

        # Use tee instead of atomic_write cause we need sudo
        subprocess.run(
            ["sudo", "-n", "tee", str(policy_dir / "dynamic-island.json")],
            input=json.dumps({"BrowserThemeColor": theme_color, "BrowserColorScheme": "device"}),
            text=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        subprocess.run(
            [cmd, "--refresh-platform-policy", "--no-startup-window"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )


def apply_zed(colours: dict[str, str], mode: str) -> None:
    theme_path = config_dir / "zed/themes/dynamic-island.json"
    # Zed's file watcher does not detect changes through symlinks,
    # so resolve to a regular file before writing
    if theme_path.is_symlink():
        theme_path.unlink()

    content = gen_replace_dynamic(colours, templates_dir / "zed.json", mode)
    atomic_write(theme_path, content)


@log_exception
def apply_cava(colours: dict[str, str]) -> None:
    template = gen_replace(colours, templates_dir / "cava.conf", hash=True)
    if atomic_write(config_dir / "cava/config", template):
        subprocess.run(["killall", "-USR2", "cava"], stderr=subprocess.DEVNULL)


@log_exception
def apply_user_templates(colours: dict[str, str], mode: str) -> None:
    if not user_templates_dir.is_dir():
        return

    for file in user_templates_dir.iterdir():
        if file.is_file():
            content = gen_replace_dynamic(colours, file, mode)
            atomic_write(theme_dir / file.name, content)


def _latest_scheme(colours: dict[str, str], mode: str) -> tuple[dict[str, str], str]:
    """Farben und Modus so, wie sie jetzt in scheme.json stehen.

    Zwei schnelle Wechsel hintereinander (Theme-Karussell, Shuffle) laufen als
    zwei Prozesse. Wer den Lock als Zweiter bekommt, ist nicht unbedingt der
    Neuere - deshalb gilt nach dem Warten der Stand auf der Platte, nicht der
    beim Start mitgegebene. So gewinnt immer der letzte Wechsel.
    """
    try:
        data = json.loads(scheme_path.read_text())
        return data["colours"], data["mode"]
    except (OSError, ValueError, KeyError):
        return colours, mode


def apply_colours(colours: dict[str, str], mode: str) -> None:
    # Ein Lock serialisiert parallele Laeufe. Frueher brach der zweite einfach
    # ab (und loeschte dabei die Lock-Datei des ersten) - bei schnellen
    # Wechseln blieben GTK, Hyprland & Co. dann auf einem alten Schema haengen.
    # Jetzt wartet er und wendet danach den neuesten Stand an. Die Datei bleibt
    # liegen: eine geloeschte Lock-Datei sperrt den naechsten Prozess nicht mehr.
    lock_file = c_state_dir / "theme.lock"
    c_state_dir.mkdir(parents=True, exist_ok=True)

    with open(lock_file, "a") as lock_fd:
        fcntl.flock(lock_fd.fileno(), fcntl.LOCK_EX)
        colours, mode = _latest_scheme(colours, mode)

        cfg = get_config().get("theme", {})

        def check(key: str) -> bool:
            return cfg[key] if key in cfg else True

        if check("enableTerm"):
            apply_terms(gen_sequences(colours))
        if check("enableHypr"):
            apply_hypr(colours)
        if check("enableHyprlock"):
            apply_hyprlock(colours)
        if check("enableGrub"):
            apply_grub(colours, mode)
        if check("enableDiscord"):
            apply_discord(gen_scss(colours))
        if check("enableSpicetify"):
            apply_spicetify(colours, mode)
        if check("enablePandora"):
            apply_pandora(colours, mode)
        if check("enableFuzzel"):
            apply_fuzzel(colours)
        if check("enableBtop"):
            apply_btop(colours)
        if check("enableNvtop"):
            apply_nvtop(colours)
        if check("enableHtop"):
            apply_htop(colours)
        icon_theme = cfg.get(f"iconTheme{mode.capitalize()}") or cfg.get("iconTheme")
        if check("enableGtk"):
            apply_gtk(colours, mode, icon_theme)
        if check("enableQt"):
            apply_qt(colours, mode, icon_theme)
        if check("enableWarp"):
            apply_warp(colours, mode)
        if check("enableChromium"):
            apply_chromium(colours)
        if check("enableZed"):
            apply_zed(colours, mode)
        if check("enableCava"):
            apply_cava(colours)
        apply_user_templates(colours, mode)

        if post_hook := cfg.get("postHook"):
            scheme = get_scheme()
            subprocess.run(
                post_hook,
                shell=True,
                env={
                    **os.environ,
                    "SCHEME_NAME": scheme.name,
                    "SCHEME_FLAVOUR": scheme.flavour,
                    "SCHEME_MODE": scheme.mode,
                    "SCHEME_VARIANT": scheme.variant,
                    "SCHEME_COLOURS": json.dumps(scheme.colours),
                },
                stderr=subprocess.DEVNULL,
            )
