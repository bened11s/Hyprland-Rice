function __fastfetch_card --description 'Logo-Karte fuer die Schema-fastfetch aus dem aktuellen Wallpaper (Pfad auf stdout, Status 1 ohne Karte)'
    # 3:4-Ausschnitt aus der Bildmitte, 600x800 wie die Ordner-Karten, runde
    # Ecken, Rahmen in der Primaerfarbe des Schemas. Neu gebaut nur, wenn sich
    # Wallpaper oder Schema seit der letzten Karte geaendert haben – sonst
    # kostet der Aufruf nichts.
    set -l state ~/.local/state/dynamic-island
    set -l card ~/.cache/dynamic-island/fastfetch-card.png
    test -r $state/wallpaper/path.txt; or return 1

    if not test -s $card; or test $state/wallpaper/path.txt -nt $card; or test $state/scheme.json -nt $card
        read -l wall <$state/wallpaper/path.txt
        test -r "$wall"; or return 1
        set -l col (string match -rg '"primary": "([0-9a-fA-F]{6})"' <$state/scheme.json)
        test -n "$col"; or set col ffffff
        mkdir -p (path dirname $card)
        command magick "$wall" -resize '600x800^' -gravity center -extent 600x800 \
            '(' -size 600x800 xc:none -fill white -draw 'roundrectangle 0,0 599,799 30,30' ')' \
            -compose DstIn -composite -compose over \
            -fill none -stroke "#$col" -strokewidth 5 -draw 'roundrectangle 3,3 596,796 28,28' \
            $card.tmp.png 2>/dev/null; and mv -f $card.tmp.png $card; or return 1
    end
    echo $card
end
