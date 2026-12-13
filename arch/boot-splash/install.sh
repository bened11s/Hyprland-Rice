#!/bin/sh
# Animationen beim Hochfahren, Ausschalten und Neustart (nix/boot-splash) unter
# Arch/CachyOS, als root. Braucht plymouth als mkinitcpio-Hook, python-numpy,
# python-pillow und "splash" in der Kernel-Zeile:
#   pkexec /pfad/zum/repo/arch/boot-splash/install.sh [monitor-ms]
# monitor-ms (Vorgabe 3000): so lange bleibt der Monitor nach dem Laden des
# Grafiktreibers dunkel, erst danach faengt die Animation an.
#
# Ist ../login-screen installiert (greetd), uebergibt der Greeter das Bild an
# den Anmeldebildschirm. Ohne ihn (z.B. SDDM) gibt Plymouth das Bild selbst an
# den Display-Manager weiter; die Ausschalt-Animation haengt nicht daran.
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
# Eigener Login-Screen? Dann uebernimmt der Greeter das Bild, sonst der
# Display-Manager (SDDM, GDM, ...) ueber plymouth-quit.service.
have_login=
if [ -x /usr/local/lib/login-screen/greeter ] && systemctl is-enabled greetd.service >/dev/null 2>&1; then
    have_login=1
fi
for c in qs mkinitcpio plymouth-set-default-theme; do
    command -v "$c" >/dev/null || { echo "fehlt: $c" >&2; exit 1; }
done
python3 -c 'import numpy, PIL' 2>/dev/null || { echo "fehlt: python-numpy (pacman -S python-numpy)" >&2; exit 1; }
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
if [ -n "$have_login" ]; then
    cp --no-preserve=all "$src/exit-animation.qml" /usr/local/lib/boot-splash/
    sed -i "s/@ganz@/$((4000 + ms))/" /usr/local/lib/boot-splash/animation-ende
    chmod 755 /usr/local/lib/boot-splash/animation-ende
else
    # Greeter-Uebergabe und Plymouth-Drop-in bleiben weg: plymouth-quit.service
    # von Plymouth selbst wartet schon auf display-manager.service.
    rm -f /etc/systemd/system/plymouth-quit.service.d/boot-splash.conf \
          /usr/local/lib/systemd/system/animation-ende.service \
          /usr/local/lib/boot-splash/animation-ende \
          /etc/polkit-1/rules.d/50-boot-splash.rules
    rmdir /etc/systemd/system/plymouth-quit.service.d 2>/dev/null || true
fi
chmod 755 /usr/local/bin/boot-splash /usr/local/bin/exit-animation

# Anfangswerte der Ausschalt-Animationen, dieselben wie in exit-animation
for pair in aus:punkte neustart:kreisel; do
    state=/var/lib/boot-splash-${pair%%:*}
    [ -f "$state" ] || printf '%s\n' "${pair#*:}" > "$state"
    chmod 644 "$state"
done

systemctl daemon-reload
# Ausschalten zeigt exit-animation; der Login wartet nicht auf das Plymouth-Ende
systemctl mask plymouth-poweroff.service plymouth-reboot.service
systemctl enable exit-blank.service
if [ -n "$have_login" ]; then
    systemctl mask plymouth-quit-wait.service
else
    # Ein vorher eingerichteter Login-Screen hat sie maskiert
    systemctl unmask plymouth-quit-wait.service
fi
/usr/local/bin/boot-splash --apply \
    || echo "Warnung: mkinitcpio meldet Fehler (andere Kernel-Presets?), Theme ist trotzdem gesetzt" >&2
if [ -n "$have_login" ]; then
    echo "Fertig: Bild geht an den Login-Screen (greetd)."
else
    echo "Fertig: Bild geht an den Display-Manager, ohne Login-Screen."
fi
