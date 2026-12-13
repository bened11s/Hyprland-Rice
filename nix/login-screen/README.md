# Login-Screen

Quickshell in sway vor greetd. Eingebauter Stil: `shell/streifen/Login.qml`.
Einstellungen: Dynamic Island > Login-Screen. Test in der VM:
`nix build .#checks.x86_64-linux.login-screen`

## Anderer Rechner

`rice.nixosModules.login-screen` einbinden (siehe README der Rice); Tastatur kommt aus
`services.xserver.xkb.layout`. Monitore stellt sway selbst ein, das Passwortfeld
und die Maus sind auf dem ersten (aendern: Einstellungen > Login-Screen). Nur wenn
das nicht passt, in configuration.nix:

    login-screen.monitor = "DP-2";
    login-screen.outputs.DP-2 = "mode 2560x1440@120Hz pos 2560 0";

Arch/CachyOS: `arch/login-screen/install.sh` (Pakete und Rueckweg stehen oben im
Skript), Monitore in `/etc/login-screen/`. Nach Aenderungen an `shell/` erneut
ausfuehren.

## Eigener Login-Screen

Ein Ordner mit einer `Login.qml`, Bilder und weitere QML-Dateien daneben.
Am einfachsten `shell/streifen` kopieren und umbauen.

    login-screen preview ~/mein-login     # im Fenster ansehen (Passwort "falsch" = Fehlversuch)
    login-screen install ~/mein-login     # einbauen, fragt nach dem Passwort
    login-screen remove mein-login

Danach in den Einstellungen unter Stil auswaehlen. Laedt er nicht, erscheint
der eingebaute; F1 wechselt beim Anmelden jederzeit dorthin.

Der Code sieht die eingetippten Passwoerter: nur Ordner einbauen, deren Inhalt
du kennst. Darum gehoeren eingebaute Login-Screens root.

Die oberste Komponente braucht `required property var login`:

| | |
|---|---|
| `login.users` | Liste aus `{ name, label, wallpaper, face, accent }` |
| `login.fallback` | Ersatzbild: in `Image` mit `onStatusChanged: if (status === Image.Error) source = login.fallback` |
| `login.index`, `login.user` | gewaehlter Nutzer |
| `login.select(i)` | Nutzer wechseln |
| `login.submit(passwort)` | anmelden |
| `login.phase` | `idle`, `checking`, `failed`, `success` |
| `login.message`, `login.failures` | Fehlertext, Anzahl der Fehlversuche |
| `login.sessions`, `login.sessionIndex` (setzbar), `login.nextSession()` | Sitzungen |
| `login.reboot()`, `login.poweroff()` | |
| `login.now` | Uhrzeit |
| `login.config` | `blur dim accent size clock date session power` |

Nach `success` bleiben 650 ms fuer eine Abgangs-Animation.

    import QtQuick

    Item {
        required property var login

        Image { anchors.fill: parent; source: login.user?.wallpaper ?? ""; fillMode: Image.PreserveAspectCrop }
        TextInput { anchors.centerIn: parent; focus: true; echoMode: TextInput.Password; onAccepted: login.submit(text) }
    }
