#!/bin/sh
# Animationen beim Hochfahren, Ausschalten und Neustart (nix/boot-splash) unter
# Arch/CachyOS, als root. Braucht ../login-screen, plymouth als mkinitcpio-Hook,
# python-numpy, python-pillow und "quiet splash" in der Kernel-Zeile:
#   pkexec /pfad/zum/repo/arch/boot-splash/install.sh [monitor-ms]
# monitor-ms (Vorgabe 3000): so lange bleibt der Monitor nach dem Laden des
# Grafiktreibers dunkel, erst danach faengt die Animation an.
# Wirkt ab dem naechsten Start. Zurueck:
#   systemctl unmask plymouth-poweroff plymouth-reboot plymouth-quit-wait
#   rm -r /etc/systemd/system/plymouth-quit.service.d /usr/local/bin/exit-animation
#   systemctl disable exit-blank; plymouth-set-default-theme -R <altes Theme>
set -eu
umask 022
here=$(dirname "$(readlink -f "$0")")
src=$here/../../nix/boot-splash
ms=${1:-3000}
case $ms in *[!0-9]*|'') echo "Aufruf: install.sh [monitor-ms]" >&2; exit 2 ;; esac
[ "$(id -u)" = 0 ] || { echo "braucht root (pkexec)" >&2; exit 1; }
[ -x /usr/local/lib/login-screen/greeter ] || { echo "zuerst ../login-screen/install.sh" >&2; exit 1; }
for c in qs mkinitcpio plymouth-set-default-theme; do
    command -v "$c" >/dev/null || { echo "fehlt: $c" >&2; exit 1; }
done
grep -q '^HOOKS=.*plymouth' /etc/mkinitcpio.conf || { echo "Hook plymouth fehlt in /etc/mkinitcpio.conf" >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
"$here/themes.sh" "$work/themes" "$ms"
cp "$src/render.py" "$src/ausschalten.py" "$work/"
python3 "$work/ausschalten.py" "$work/exit"

for t in "$work"/themes/*; do
    rm -rf "/usr/share/plymouth/themes/${t##*/}"
    cp -r "$t" /usr/share/plymouth/themes/
done
rm -rf /usr/local/share/boot-splash /usr/local/lib/boot-splash
mkdir -p /usr/local/share /usr/local/lib/boot-splash
cp -r "$work/exit" /usr/local/share/boot-splash
cp -r --no-preserve=all "$here/root/." /
cp --no-preserve=all "$src/exit-animation.qml" /usr/local/lib/boot-splash/
sed -i "s/@ganz@/$((4000 + ms))/" /usr/local/lib/boot-splash/animation-ende
chmod 755 /usr/local/lib/boot-splash/animation-ende /usr/local/bin/boot-splash /usr/local/bin/exit-animation

systemctl daemon-reload
# Ausschalten zeigt exit-animation; der Login wartet nicht auf das Plymouth-Ende
systemctl mask plymouth-poweroff.service plymouth-reboot.service plymouth-quit-wait.service
systemctl enable exit-blank.service
/usr/local/bin/boot-splash --apply
