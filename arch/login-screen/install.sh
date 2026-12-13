#!/bin/sh
# Login-Screen (nix/login-screen) unter Arch/CachyOS einrichten, als root:
#   pacman -S --needed greetd greetd-regreet cage sway swaybg imagemagick jq
#   pkexec /pfad/zum/repo/arch/login-screen/install.sh
# Wirkt ab dem naechsten Start. Zurueck zum alten Login (Name wie ausgegeben):
#   systemctl disable greetd; systemctl enable plasmalogin
set -eu
umask 022
here=$(dirname "$(readlink -f "$0")")
lib=/usr/local/lib/login-screen
[ "$(id -u)" = 0 ] || { echo "braucht root (pkexec)" >&2; exit 1; }
for c in greetd regreet cage sway swaybg qs magick jq; do
    command -v "$c" >/dev/null || { echo "fehlt: $c" >&2; exit 1; }
done

# nicht ~/hyprland-rice direkt: der Code sieht Passwoerter, gehoert also root
rm -rf "$lib"
cp -r --no-preserve=all "$here/root/." /
cp -r --no-preserve=all "$here/../../nix/login-screen/shell" "$here/../../nix/login-screen/sessions.py" "$lib/"
chmod -R u=rwX,go=rX "$lib"
chmod 755 "$lib/greeter" "$lib/session" "$lib/sync" "$lib/users" /usr/local/bin/login-screen

# Monitore und Tastatur dieses Rechners, bleibt beim erneuten Einrichten stehen
mkdir -p /etc/login-screen
[ -e /etc/login-screen/env ] || cat > /etc/login-screen/env <<X
# Monitor mit dem Passwortfeld; leer = der erste
LOGIN_MONITOR=
XKB_DEFAULT_LAYOUT=$(localectl status | sed -n 's/^ *X11 Layout: *//p')
X
[ -e /etc/login-screen/sway.conf ] || cat > /etc/login-screen/sway.conf <<X
# z. B.  output DP-2 mode 2560x1440@120Hz pos 2560 0
X

systemd-tmpfiles --create login-screen.conf
systemctl daemon-reload
systemctl enable --now login-screen-users.path login-screen-users.service
systemctl --global enable login-screen-sync.path login-screen-sync.service

old=$(basename "$(readlink /etc/systemd/system/display-manager.service || true)")
if [ "$old" != greetd.service ]; then
    # laeuft weiter bis zum Neustart
    if [ -n "$old" ]; then systemctl disable "$old"; fi
    systemctl enable greetd.service || { [ -z "$old" ] || systemctl enable "$old"; exit 1; }
    echo "bisheriger Login: ${old:-keiner}"
fi
