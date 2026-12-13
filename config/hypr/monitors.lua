-- monitors.lua - Bildschirme dieses Rechners (git-ignoriert).
-- Geschrieben von Dynamic Island (Einstellungen > Monitore); von Hand
-- bearbeiten geht weiter, die Seite liest die Datei beim Oeffnen neu.
-- Felder und Erklaerung: monitors.example.lua

return {
    {
        output = "desc:Chimei Innolux Corporation 0x150D",
        disabled = true,
    },
    {
        output = "desc:ASUSTek COMPUTER INC VG249Q3R T4LMDW011881",
        mode = "1920x1080@180.06",
        position = "2023x1092",
        scale = 1,
        vrr = -1,
    },
    {
        output = "desc:Samsung Electric Company C24F390 H4ZT603261",
        mode = "1920x1080@60",
        position = "3943x510",
        scale = 1,
        transform = 3,
        vrr = -1,
    },
    {
        output = "desc:HP Inc. HP Z24n G2 6CM84211Q0",
        mode = "1920x1200@59.95",
        position = "103x925",
        scale = 1,
        vrr = -1,
    },
}
