#!/bin/sh
# Plymouth-Themes bauen: themes.sh <zielordner> <monitor-ms>
set -eu
src=$(dirname "$(readlink -f "$0")")/../../nix/boot-splash
python3 "$src/render.py" "$1"
# Bilder bis zur Schleife / gesamt, Bilder des Rings: wie in nix/boot-splash/default.nix
while read -r name intro count rings; do
    dir=/usr/share/plymouth/themes/$name
    sed "s/@name@/$name/; s/@intro@/$intro/; s/@count@/$count/; s/@rings@/$rings/; s/@wait@/$(($2 / 20))/" \
        "$src/splash.script" > "$1/$name/$name.script"
    printf '%s\n' '[Plymouth Theme]' "Name=$name" ModuleName=script '' '[script]' \
        "ImageDir=$dir" "ScriptFile=$dir/$name.script" > "$1/$name/$name.plymouth"
done <<X
netz 85 145 0
welle 35 95 0
orbit 35 80 0
fortschritt 25 75 120
X
