function __terminal_themed --description 'Soll der Prompt gerade die Schema-Farben tragen? Status 0 = ja'
    # Nur der Vocaloid-Look hat eine eigene Prompt-Palette (starship.toml);
    # Ordner-Looks wie Edgerunners nehmen fuer den Prompt die Schema-Farben,
    # die ja ohnehin aus dem Wallpaper kommen. Siehe __terminal_look.
    test (__terminal_look) != miku
end
