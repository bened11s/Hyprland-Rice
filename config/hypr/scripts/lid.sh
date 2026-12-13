#!/bin/sh
# Deckel-Logik: mit externem Bildschirm weiterarbeiten, sonst Standby.
#
# logind wuerde bei jedem Deckel-Schliessen suspendieren, egal ob ein Monitor
# am HDMI haengt. Dieser Helfer nimmt logind die Entscheidung ab (Inhibitor
# "handle-lid-switch") und prueft selbst:
#
#   Deckel zu + externer Monitor angeschlossen  -> nichts tun, weiterarbeiten
#   Deckel zu + kein externer Monitor           -> Standby
#   Deckel auf                                  -> Bildschirme wieder an
#
# Ist der Standby gesperrt (z. B. "No Sleep" in den Schnelleinstellungen),
# wird stattdessen gesperrt und der Bildschirm abgeschaltet. Beim Aufklappen
# kommt der interne Bildschirm zurueck.
#
# Startet als User-Service (hypr-lid.service) mit der Hyprland-Sitzung.
# Manuell:  lid.sh  (nur eine Instanz, Inhibitor wird selbst gesetzt)

set -u

LID_STATE="${HYPR_LID_STATE:-/proc/acpi/button/lid/LID/state}"
DRM_STATUS="${HYPR_LID_DRM:-/sys/class/drm/card*-*/status}"
SUSPEND_CMD="${HYPR_LID_SUSPEND:-systemctl suspend}"
DRY_RUN="${HYPR_LID_DRY_RUN:-0}"
RUNTIME="${XDG_RUNTIME_DIR:-/tmp}"
PIDFILE="$RUNTIME/hypr-lid.pid"

log() {
    logger -t hypr-lid "$*" 2>/dev/null || true
}

# ---------------------------------------------------------------------------
# Einmal-Start: Inhibitor setzen, dann sich selbst weiterlaufen
# ---------------------------------------------------------------------------
# systemd-inhibit ist der Elternprozess; stirbt der Helfer (auch per SIGKILL),
# gibt systemd-inhibit die Sperre automatisch frei. So bleibt logind nie
# dauerhaft blockiert.
if [ "${HYPR_LID_INHIBITED:-0}" != 1 ]; then
    if [ -r "$PIDFILE" ]; then
        old=$(cat "$PIDFILE" 2>/dev/null || true)
        if [ -n "$old" ] && kill -0 "$old" 2>/dev/null \
           && grep -qa "lid.sh" "/proc/$old/cmdline" 2>/dev/null; then
            exit 0
        fi
    fi
    HYPR_LID_INHIBITED=1 exec systemd-inhibit \
        --what=handle-lid-switch --mode=block \
        --who="hypr-lid" \
        --why="Deckel-Logik: externer Monitor haelt den Rechner wach" \
        -- "$0" "$@"
fi

printf '%s\n' "$$" > "$PIDFILE"
trap 'rm -f "$PIDFILE"' EXIT
trap 'exit 0' INT TERM HUP
log "gestartet (Deckel-Logik aktiv)"

# ---------------------------------------------------------------------------
# Zustand abfragen
# ---------------------------------------------------------------------------
lid_closed() {
    [ -r "$LID_STATE" ] || return 1
    grep -q 'closed' "$LID_STATE" 2>/dev/null
}

# Externer Monitor = irgendein verbundener DRM-Anschluss ausser dem internen
# Panel. Deckt HDMI, DisplayPort, USB-C/DisplayLink und DVI ab; der Deckelschalter
# selbst ist kein DRM-Anschluss.
external_connected() {
    for status in $DRM_STATUS; do
        [ -r "$status" ] || continue
        case "${status%/status}" in
            *eDP*|*LVDS*|*DSI*|*Writeback*|*writeback*) continue ;;
        esac
        [ "$(cat "$status" 2>/dev/null)" = "connected" ] && return 0
    done
    return 1
}

screen_on() {
    command -v hyprctl >/dev/null 2>&1 || return 0
    hyprctl dispatch 'hl.dsp.dpms({action = "on"})' >/dev/null 2>&1 || true
}

screen_off() {
    command -v hyprctl >/dev/null 2>&1 || return 0
    hyprctl dispatch 'hl.dsp.dpms({action = "off"})' >/dev/null 2>&1 || true
}

# ---------------------------------------------------------------------------
# Schleife
# ---------------------------------------------------------------------------
was_closed=0    # fuer die Aufklapp-Erkennung
suspended=0     # in diesem Deckel-Zyklus schon geschlafen/abgedunkelt
no_external=0   # Sekunden ohne externen Monitor (entprellt Stecker-Wackler)
cooldown=0      # Sekunden nach dem Aufwachen nicht sofort wieder schlafen

while :; do
    if lid_closed; then
        was_closed=1

        if external_connected; then
            no_external=0
        else
            no_external=$((no_external + 1))
            if [ "$no_external" -ge 3 ] && [ "$suspended" -eq 0 ] && [ "$cooldown" -eq 0 ]; then
                suspended=1
                log "Deckel zu, kein externer Monitor -> Standby"

                if [ "$DRY_RUN" = 1 ]; then
                    log "DRY-RUN: wuerde '$SUSPEND_CMD' ausfuehren"
                elif $SUSPEND_CMD; then
                    # Kommt erst nach dem Aufwachen zurueck.
                    log "zurueck aus dem Standby (Deckel noch zu)"
                else
                    log "Standby blockiert (No Sleep?) -> sperren und Bildschirm aus"
                    loginctl lock-session 2>/dev/null || true
                    screen_off
                    if command -v notify-send >/dev/null 2>&1; then
                        notify-send -a "Deckel" -i dialog-error -u normal \
                            "Standby blockiert" \
                            "Ohne externen Monitor wuerde der Rechner schlafen; 'No Sleep' oder eine andere Sperre verhindert das. Bildschirm ist aus."
                    fi
                fi
                cooldown=15
            fi
        fi
    else
        # Deckel wurde geoeffnet: Bildschirme in jedem Fall wieder an, auch
        # wenn die Idle-Abschaltung sie waehrenddessen ausgeschaltet hatte.
        if [ "$was_closed" -eq 1 ]; then
            screen_on
            log "Deckel offen -> Bildschirme an"
            was_closed=0
        fi
        suspended=0
        no_external=0
        cooldown=0
    fi

    [ "$cooldown" -gt 0 ] && cooldown=$((cooldown - 1))
    sleep 1
done
