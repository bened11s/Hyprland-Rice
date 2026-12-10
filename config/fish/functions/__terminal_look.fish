function __terminal_look --description 'Welcher Terminal-Look gerade gilt: scheme, miku oder ein Ordner-Look (Wallpaper-Ordner in Kleinbuchstaben)'
    # Modus schreibt die dynamic-island-Shell aus shell.json (Einstellungen >
    # Terminal, siehe modules/services/system/TerminalTheme.qml):
    #   wallpaper  Ordner-Look, sonst Schema (Standard)
    #   theme      immer Schema
    #   miku       immer Vocaloid-Look
    #
    # Feste Zuordnungen je Bild/Ordner gewinnen (terminal-looks.tsv, siehe unten).
    # Ordner-Look: liegt das Wallpaper in ~/Pictures/Wallpapers/<Ordner>/ und
    # gibt es ~/.config/fastfetch/<ordner>/config.jsonc, gilt dieser Look.
    # Miku ist der Sonderfall, dessen Configs direkt in ~/.config/fastfetch liegen.
    set -l state ~/.local/state/dynamic-island
    set -l mode wallpaper
    test -r $state/terminal-mode; and read -l m <$state/terminal-mode; and set mode $m

    switch $mode
        case theme
            echo scheme
            return
        case miku
            echo miku
            return
    end

    if test -r $state/wallpaper/path.txt
        read -l wall <$state/wallpaper/path.txt

        # Feste Zuordnung aus dem Wallpaper-Manager (Einstellungen > Wallpaper
        # > Bibliothek): erst das Bild, dann sein Ordner (Schluessel relativ
        # zum Wallpaper-Ordner, Ordner mit "/" am Ende)
        set -l looks ~/.config/dynamic-island/terminal-looks.tsv
        set -l walls $DYNAMIC_ISLAND_WALLPAPERS_DIR
        test -n "$walls"; or set walls ~/Pictures/Wallpapers
        if test -r $looks; and string match -q -- "$walls/*" $wall
            set -l rel (string sub -s (math (string length -- $walls) + 2) -- $wall)
            set -l dir (path dirname -- $rel)/
            set -l byimage
            set -l bydir
            while read -l -d \t key look
                switch $key
                    case $rel
                        set byimage $look
                    case $dir
                        set bydir $look
                end
            end <$looks
            for look in $byimage $bydir
                if test "$look" = scheme; or test "$look" = miku; or test -r ~/.config/fastfetch/$look/config.jsonc
                    echo $look
                    return
                end
            end
        end

        set -l folder (string lower -- (path basename -- (path dirname -- $wall)))
        if test "$folder" = miku; or test -r ~/.config/fastfetch/$folder/config.jsonc
            echo $folder
            return
        end
    end
    echo scheme
end
