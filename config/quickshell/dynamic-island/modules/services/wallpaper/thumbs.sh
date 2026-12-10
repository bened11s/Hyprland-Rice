#!/usr/bin/env bash
# Vorschaubilder fuer das Wallpaper-Karussell (siehe Wallpapers.qml).
#
#   thumbs.sh <wallpaper-ordner> <thumb-ordner> [BxH] [qualitaet] [jobs]
#
# Legt je Bild <thumb-ordner>/<relativer pfad>.jpg an (Standard 480x270, mittig
# auf das Seitenverhaeltnis zugeschnitten - genau der Ausschnitt, den der
# Monitor zeigt) und
# gibt fuer jedes Bild, dessen Vorschau bereitsteht, den relativen Pfad aus:
# vorhandene sofort, neue, sobald sie fertig sind. Erneuert wird nur, was
# fehlt oder aelter als das Original ist.
#
# Warum ueberhaupt: Qt dekodiert alle Bilder der Shell in EINEM Thread. Das
# Karussell lud vorher die Originale (bis 7500x5000, 40 MB PNG) und staute
# damit alles dahinter - vor allem den Hintergrund, der dann sekundenlang auf
# dem alten Bild haengen blieb.
#
# Zweiter Einsatz: mit Monitorgroesse (z.B. 2560x1440 92) entsteht der
# Bildschirm-Cache fuer die Vorschau beim Blaettern. Ein JPEG in genau
# Bildschirmgroesse dekodiert Qt in ~20 ms, ein grosses PNG braucht ein
# Vielfaches - so kann der Hintergrund bei jedem Schritt sofort wechseln.

walls=${1:?Wallpaper-Ordner fehlt}
thumbs=${2:?Thumb-Ordner fehlt}
size=${3:-480x270}
quality=${4:-85}
jobs=${5:-4}
cd "$walls" || exit 1

export thumbs size quality
export VIPS_CONCURRENCY=1   # parallel laufen mehrere Prozesse, nicht Threads

make_thumb() {
    local rel=$1 out="$thumbs/$1.jpg"
    local tmp="$out.tmp.jpg"
    mkdir -p "${out%/*}"
    # vips liest JPEGs verkleinert und PNGs zeilenweise - auch riesige Bilder
    # brauchen so kaum Speicher. magick faengt ab, was vips nicht kennt.
    if vipsthumbnail "$rel" --size "$size" --smartcrop centre -o "$tmp[Q=$quality,strip]" 2>/dev/null \
        || magick "$rel[0]" -thumbnail "$size^" -gravity center -extent "$size" -quality "$quality" "$tmp" 2>/dev/null; then
        mv -f "$tmp" "$out" && printf '%s\n' "$rel"
    else
        rm -f "$tmp"
    fi
}
export -f make_thumb

# Erst alles melden, was schon da ist (das Karussell zeigt es sofort), dann
# die fehlenden parallel und mit niedriger Prioritaet nachziehen
missing=()
while IFS= read -r -d '' rel; do
    if [[ -s "$thumbs/$rel.jpg" && "$thumbs/$rel.jpg" -nt "$rel" ]]; then
        printf '%s\n' "$rel"
    else
        missing+=("$rel")
    fi
done < <(find . -type f -not -path '*/.*' \
    \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' -o -iname '*.jxl' -o -iname '*.gif' \) \
    -printf '%P\0')

((${#missing[@]})) || exit 0
printf '%s\0' "${missing[@]}" | nice -n 10 xargs -0 -P "$jobs" -I{} bash -c 'make_thumb "$1"' _ {}
