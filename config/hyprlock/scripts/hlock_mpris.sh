#!/bin/env bash
################################################################################
# Quelle: https://github.com/mahaveergurjar/Hyprlock-Dots
# Credit: mahaveergurjar -- Layouts, Farbschema und Widget-Skripte dieses
# Lockscreen-Setups stammen aus diesem Repo. Lokal angepasst; was geaendert
# wurde, steht im git log dieses Repos.
################################################################################

THUMB="/tmp/hyde-mpris"
THUMB_BLURRED="/tmp/hyde-mpris-blurred"
ART_INFO="${THUMB}.inf"

# Cover-URLs kommen aus MPRIS – Webseiten koennen sie ueber die Media Session
# setzen. Nur oeffentliche http(s)-Ziele abrufen, kein Loopback/LAN, kein file://.
safe_art_url() {
    case "$1" in http://*|https://*) ;; *) return 1 ;; esac
    local host=${1#*://}
    host=${host%%/*}
    host=${host##*@}
    case "$host" in \[*) host=${host#\[}; host=${host%%]*}
        case "${host,,}" in
            ::1|fc*|fd*|fe8*|fe9*|fea*|feb*) return 1 ;;
        esac
        return 0 ;; esac
    host=${host%%:*}
    host=${host,,}
    case "$host" in
        ""|localhost|127.*|10.*|192.168.*|169.254.*|0.0.0.0|::1) return 1 ;;
        172.1[6-9].*|172.2[0-9].*|172.3[01].*) return 1 ;;
        *.local|*.localhost|*.internal|*.lan|*.home.arpa) return 1 ;;
        *.*) return 0 ;;
    esac
    return 1
}

cleanup() {
    rm -f "${THUMB}"* "${THUMB_BLURRED}.png" "${ART_INFO}"
}

fetch_thumb() {
    # Check if Spotify is running
    playerctl -p spotify status &>/dev/null || { cleanup; exit 1; }

    # Get album art URL from Spotify
    artUrl=$(playerctl -p spotify metadata --format '{{mpris:artUrl}}' 2>/dev/null)
    [[ -z "$artUrl" ]] && exit 1

    # Skip processing if the URL hasn't changed
    [[ -f "$ART_INFO" && "$(cat "$ART_INFO")" == "$artUrl" ]] && return 0
    safe_art_url "$artUrl" || exit 1
    echo "$artUrl" > "$ART_INFO"

    # Download album art
    curl -sSf --proto "=http,https" --proto-redir "=http,https" --max-redirs 3 --max-time 10 "$artUrl" -o "${THUMB}.png" || exit 1
    magick "${THUMB}.png" -quality 50 "${THUMB}.png"

    # Create blurred background
    magick "${THUMB}.png" -blur 200x7 -resize 1920x^ -gravity center -extent 1920x1080 "${THUMB_BLURRED}.png"

    # Refresh Hyprlock
    pkill -USR2 hyprlock
}

# Ensure required commands exist
for cmd in playerctl curl magick pkill; do
    command -v "$cmd" &>/dev/null || { echo "Error: $cmd is required but not installed."; exit 1; }
done

# Run fetch_thumb in background if Spotify is playing, else cleanup
playerctl -p spotify status &>/dev/null && { 
    playerctl -p spotify metadata --format '{{title}}  {{artist}}' && fetch_thumb 
} || cleanup &

exit 0
