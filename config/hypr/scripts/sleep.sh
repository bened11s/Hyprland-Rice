#!/bin/sh
# Standby nur nach doppelter Anforderung.
#
# Hintergrund: Am 11.12. ging der Rechner ohne Deckel- oder Idle-Trigger in
# den Standby – also durch einen direkten `systemctl suspend` (Power-Menue
# der Notch bzw. Standby-Kuerzel) . Damit ein einzelner Fehlgriff nicht mehr
# reicht, muss der Standby innerhalb von 5 Sekunden zweimal ausgeloest
# werden. Der erste Aufruf zeigt nur einen Hinweis.
#
# Kein Dialog, keine Tastatureingabe: funktioniert auch im Vollbildspiel.
#
#   sleep.sh          zwei Anforderungen noetig
#   sleep.sh --force  suspendiert sofort (bewusst, z. B. im Terminal)

if [ "$1" = "--force" ]; then
    exec systemctl suspend
fi

window=5
flag="${XDG_RUNTIME_DIR:-/tmp}/dynamic-island-sleep.flag"
now=$(date +%s)

last=
[ -r "$flag" ] && last=$(cat "$flag" 2>/dev/null)
case "$last" in ''|*[!0-9]*) last= ;; esac

if [ -n "$last" ] && [ $((now - last)) -ge 0 ] && [ $((now - last)) -le "$window" ]; then
    rm -f "$flag"
    logger -t sleep-confirm "Standby bestaetigt (2/2)"
    # Hibernation ist nicht eingerichtet; suspend-then-hibernate scheitert und
    # faellt auf normalen Standby zurueck (wie bisher).
    systemctl suspend-then-hibernate || systemctl suspend
    if [ $? -ne 0 ]; then
        notify-send -a "Standby" -i dialog-error -u normal \
            "Standby blockiert" "Der Standby wurde nicht ausgefuehrt (z. B. durch 'No Sleep' oder eine andere Sperre)."
        exit 1
    fi
    exit 0
fi

printf '%s\n' "$now" > "$flag"
logger -t sleep-confirm "Standby angefordert (1/2)"
notify-send -a "Standby" -i system-suspend -u normal -t 5000 \
    "Standby?" "Zum Bestaetigen innerhalb von ${window} Sekunden noch einmal ausloesen."
exit 0
