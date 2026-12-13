#!/bin/sh
# import.sh <datei|youtube-link>
#
# Baut aus einem Video, GIF oder Standbild eine eigene Start-Animation:
# eine PNG-Bildfolge unter /usr/share/plymouth/themes/<name> (plus <name>.plymouth
# und <name>.script, wie die Themes aus install.sh). Auswaehlbar ist sie danach
# in Einstellungen > Aussehen > "Animation beim Hochfahren"; gesetzt wird sie
# mit `boot-splash <name>`, das auch die initramfs neu baut.
#
# Der Name kommt aus dem Dateinamen (bzw. dem YouTube-Titel), klein, ohne
# Umlaute, nur a-z 0-9 -. Gibt es ihn schon, wird -2, -3 … angehaengt.
#
# Grenzen: 150 Bilder (7,5 s bei 20 Bildern/s), laengstes Mass 720 px – das
# haelt den Speicher beim Start klein (jedes Bild liegt spaeter im RAM).
#
# Rueckweg: rm -r /usr/share/plymouth/themes/<name>
set -eu
[ $# = 1 ] || { echo "Aufruf: import.sh <datei|url>" >&2; exit 2; }
src=$1
theme_dir=/usr/share/plymouth/themes

[ "$(id -u)" = 0 ] || exec pkexec "$0" "$@"
command -v ffmpeg >/dev/null || { echo "fehlt: ffmpeg (pacman -S ffmpeg)" >&2; exit 1; }
case $src in *://*) command -v yt-dlp >/dev/null || { echo "fehlt: yt-dlp (pacman -S yt-dlp)" >&2; exit 1; } ;; esac

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Was yt-dlp geladen hat: in.mp4, in.mkv …, keine halben Dateien
downloaded() {
    find "$work" -maxdepth 1 -type f -name 'in*' \
        ! -name '*.part' ! -name '*.ytdl' ! -name '*.temp.*' -print | head -n 1
}

# Fehlerzeile von yt-dlp in etwas Lesbares uebersetzen
explain() {
    case $1 in
        *"is unavailable"*|*"not available"*|*"removed by the uploader"*|*"HTTP Error 404"*)
            echo "Dieses Video gibt es nicht (mehr), es ist privat, oder der Link ist unvollstaendig" ;;
        *"Private video"*)   echo "Das Video ist privat" ;;
        *"Sign in"*|*"age"*) echo "Das Video braucht eine Anmeldung (Altersbeschraenkung)" ;;
        *"Unsupported URL"*) echo "Das ist kein Link, den yt-dlp versteht" ;;
        "")                  echo "yt-dlp hat nichts geladen" ;;
        *)                   echo "Download fehlgeschlagen: $1" ;;
    esac
}

echo "==> Quelle holen"
case $src in
    *://*)
        if ! yt-dlp --no-playlist --quiet --no-warnings \
               -f "bv*[height<=1080]+ba/b[height<=1080]/b" \
               -o "$work/in.%(ext)s" "$src" 2>"$work/yt.err"; then
            reason=$(grep -m 1 '^ERROR:' "$work/yt.err" 2>/dev/null || true)
            reason=$(printf '%s' "$reason" | sed 's/^ERROR: *//; s/^\[[a-z]*\] *//')
            echo "Quelle nicht ladbar – $(explain "$reason")" >&2
            exit 1
        fi
        ;;
    *)
        [ -f "$src" ] || { echo "Datei nicht gefunden: $src" >&2; exit 1; }
        cp -- "$src" "$work/in"
        ;;
esac

input=$(downloaded)
[ -n "$input" ] || { echo "Quelle nicht ladbar – es kam keine Datei an" >&2; exit 1; }

echo "==> Bilder rechnen"
mkdir "$work/frames"
if ! ffmpeg -nostdin -loglevel error -i "$input" \
        -vf "fps=20,scale=720:720:force_original_aspect_ratio=decrease:force_divisible_by=2" \
        -start_number 0 -frames:v 150 "$work/frames/%d.png" 2>"$work/ff.err"; then
    sed -n '1,3p' "$work/ff.err" >&2
    echo "ffmpeg konnte daraus keine Bilder rechnen" >&2
    exit 1
fi
count=$(ls "$work/frames" | wc -l)
[ "$count" -gt 1 ] || { echo "Es kamen keine bewegten Bilder heraus" >&2; exit 1; }

# Name: aus der Datei bzw. dem Titel, sonst "eigene"
name=""
if [ -f "$src" ]; then
    base=${src##*/}
    name=${base%.*}
else
    name=$(yt-dlp --no-playlist --quiet --no-warnings --print "%(title)s" "$src" 2>/dev/null || true)
    if [ -z "$name" ]; then
        base=${src%%\?*}
        name=${base##*/}
    fi
fi
name=$(printf '%s' "$name" | iconv -f UTF-8 -t ASCII//TRANSLIT 2>/dev/null || printf '%s' "$name")
name=$(printf '%s' "$name" | tr '[:upper:]' '[:lower:]' | sed 's/[^a-z0-9]\{1,\}/-/g; s/^-//; s/-$//')
[ -n "$name" ] || name=eigene
name=$(printf '%s' "$name" | cut -c1-40)
look=$name
i=2
while [ -e "$theme_dir/$look" ]; do
    look=$name-$i
    i=$((i + 1))
done

echo "==> Theme $look"
mkdir -p "$theme_dir/$look"
cp "$work"/frames/*.png "$theme_dir/$look"

cat > "$theme_dir/$look/$look.plymouth" <<EOF
[Plymouth Theme]
Name=$look
Description=Eigene Animation, aus $src
ModuleName=script

[script]
ImageDir=$theme_dir/$look
ScriptFile=$theme_dir/$look/$look.script
EOF

# Dieselbe Schleife wie splash.script, nur ohne Ring und ohne Warteraum
# (intro = 0 spielt die Folge von vorn bis hinten im Kreis).
cat > "$theme_dir/$look/$look.script" <<EOF
# Eigene Animation: $count Bilder, 20/s, im Kreis.
count = $count;
intro = 0;
rings = 0;

Window.SetBackgroundTopColor(0, 0, 0);
Window.SetBackgroundBottomColor(0, 0, 0);

frames[0] = Image("0.png");
logo = Sprite(frames[0]);
fun center() {
    logo.SetPosition(Math.Int(Window.GetX() + Window.GetWidth() / 2 - frames[0].GetWidth() / 2),
                     Math.Int(Window.GetY() + Window.GetHeight() / 2 - frames[0].GetHeight() / 2), 1);
}
center();
Plymouth.SetDisplayHotplugFunction(center);

# 50 Aufrufe/s, jedes Bild zweieinhalb Aufrufe -> 20 Bilder/s
tick = 0;
fun refresh() {
    i = Math.Int(tick / 2.5);
    if (i >= count)
        i = i % count;
    if (!frames[i])
        frames[i] = Image(i + ".png");
    logo.SetImage(frames[i]);
    tick++;
}
Plymouth.SetRefreshFunction(refresh);
EOF

echo "fertig: $look"
