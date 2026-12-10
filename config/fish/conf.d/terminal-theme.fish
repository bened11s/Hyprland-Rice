# Starship-Prompt in den Farben des aktuellen Schemas (oder im Vocaloid-Look,
# siehe functions/__terminal_themed.fish). Laeuft vor jedem Prompt; starship
# liest STARSHIP_CONFIG bei jedem Aufruf neu, ein Themenwechsel greift also
# schon beim naechsten Prompt.
#
# Der Prompt steht nur in ~/.config/starship.toml (palette = "vocaloid"). Fuer
# den Schema-Look entsteht daraus eine Kopie mit palette = "scheme" plus der
# Palette, die dynamic-island aus templates/starship-palette.toml rendert. Neu
# gebaut wird nur, wenn sich eine der beiden Quellen geaendert hat.
status is-interactive; or return

function __terminal_theme_prompt --on-event fish_prompt
    set -l base ~/.config/starship.toml
    set -l palette ~/.local/state/dynamic-island/theme/starship-palette.toml
    set -l out ~/.cache/dynamic-island/starship.toml

    if not test -r $base -a -r $palette; or not __terminal_themed
        set -q STARSHIP_CONFIG; and set -e STARSHIP_CONFIG
        return
    end

    if not test -r $out; or test $base -nt $out; or test $palette -nt $out
        mkdir -p (path dirname $out)
        begin
            string replace -r '^palette = .*' 'palette = "scheme"' <$base
            echo
            cat $palette
        end >$out.tmp; and mv -f $out.tmp $out
    end
    set -gx STARSHIP_CONFIG $out
end
