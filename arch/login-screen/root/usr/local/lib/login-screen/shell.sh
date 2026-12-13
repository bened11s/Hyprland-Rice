# Das Wallpaper deckt das Schwarz ab, bis Quickshell gestartet ist
dir=/var/lib/login-screen lib=/usr/local/lib/login-screen
wall=$dir/users/$(jq -r .user $dir/state/last.json)/wallpaper.jpg
[ -s "$wall" ] || wall=$lib/shell/fallback.jpg
swaybg -m fill -i "$wall" &
qs --no-color -p $lib/shell
# Beim Schliessen von sway ist kurz tty1 zu sehen
[ -n "$LOGIN_WARM" ] || printf '\033[2J\033[H' > /dev/tty1
swaymsg exit
