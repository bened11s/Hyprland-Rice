function fastfetch --wraps fastfetch --description 'fastfetch im Terminal-Look (Ordner-Look wie Vocaloid/Edgerunners mit Zufallslogo oder Schema-Farben, siehe __terminal_look), passt sich der Fenstergroesse an'
    # Eigene Config/eigenes Logo gewinnt -> unveraendert durchreichen
    if string match -qr -- '^(-l|--logo|-c|--config)' $argv
        command fastfetch $argv
        return
    end

    # Welcher Look: Ordner-Look (Vocaloid-HUD hier in ~/.config/fastfetch,
    # andere in ~/.config/fastfetch/<ordner>/ mit Logo-Karten in Pictures/)
    # oder die Schema-Variante, die dynamic-island aus templates/fastfetch*.jsonc
    # rendert. Entscheidet __terminal_look nach Wallpaper-Ordner und
    # Einstellungen > Terminal.
    set -l dir ~/.config/fastfetch
    set -l pics $dir/Pictures/tactical/*.png
    set -l state ~/.local/state/dynamic-island
    set -l themed 0
    set -l look (__terminal_look)
    switch $look
        case miku
        case scheme
            if test -r $state/theme/fastfetch.jsonc
                set dir $state/theme
                set themed 1
                set pics
            end
        case '*'
            set dir $dir/$look
            set pics $dir/Pictures/*.png
    end
    set -l cols $COLUMNS
    set -l rows $LINES

    # Bilder nur in Kitty direkt (nicht in tmux/ssh/foot/tty). Die
    # Schema-Variante bekommt als einzige Karte das aktuelle Wallpaper.
    set -l images 0
    if set -q KITTY_WINDOW_ID; and not set -q TMUX; and not set -q SSH_CONNECTION
        test $themed = 1; and set pics (__fastfetch_card)
        test (count $pics) -gt 0; and set images 1
    end

    # Layout nach Platz: config (<=64 Spalten Text, 23 Zeilen), compact (<=50, 19), mini (<=32, 7).
    # Die Musikzeile ist in den Configs per {combined:-N} auf diese Breiten gekuerzt.
    set -l cfg mini
    set -l text 32
    set -l maxw 0
    if test $cols -ge 100 -a $rows -ge 25
        set cfg config; set text 64; set maxw 32
    else if test $cols -ge 50 -a $rows -ge 21
        set cfg compact; set text 50; set maxw 26
    end
    # Schema-Configs heissen fastfetch{,-compact,-mini}.jsonc und bringen ihr
    # eigenes Logo mit (CachyOS), falls keine Karte passt
    set -l conf $dir/$cfg.jsonc
    set -l logo --logo none
    if test $themed = 1
        test $cfg = config; and set conf $dir/fastfetch.jsonc; or set conf $dir/fastfetch-$cfg.jsonc
        set logo
    end

    if test $images = 1 -a $maxw -gt 0
        # Zellen-Seitenverhaeltnis (Breite/Hoehe) aus der Fenstergroesse in Pixeln, Fallback ~9x20 px
        set -l ratio 0.45
        set -l px (string split x -- (command kitten icat --print-window-size 2>/dev/null))
        if test (count $px) -eq 2 -a "$px[1]" -gt 0 2>/dev/null
            set ratio (math "($px[1] / $cols) / ($px[2] / $rows)")
        end
        # Logo-Karten sind 3:4; Breite begrenzt durch Restspalten und Hoehe (1 Zeile Padding + 2 fuer den Prompt)
        set -l w (math "min($maxw, $cols - $text - 5, floor(($rows - 3) * 3 / (4 * $ratio)))")
        if test $w -ge 14
            set -l h (math "round($w * $ratio * 4 / 3)")
            set logo --logo-type kitty-direct --logo (random choice $pics) --logo-width $w --logo-height $h \
                --logo-padding-top 1 --logo-padding-left 2 --logo-padding-right 3
        end
    end

    # Synchronized Output: Terminal zeigt alles auf einmal statt Zeile fuer Zeile
    isatty stdout; and printf '\e[?2026h'
    # NixOS: langsame Hilfsprogramme von fastfetch ersetzen, nur fuer diesen Aufruf
    test -e /run/current-system; and set -lx PATH ~/.config/fish/fastfetch-shims $PATH
    command fastfetch -c $conf $logo $argv
    set -l st $status
    isatty stdout; and printf '\e[?2026l'
    return $st
end
