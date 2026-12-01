#!/usr/bin/env bash
# KDE-Connect-Status für die Shell: liest die Geräte über D-Bus (busctl) und
# gibt eine kompakte JSON-Zeile aus. Kein Polling, wird nur bei Bedarf und
# nach D-Bus-Signalen aufgerufen.
set -u

if ! command -v busctl >/dev/null 2>&1; then
    printf '{"ok":false,"error":"busctl fehlt","devices":[]}\n'
    exit 0
fi

ids_json=$(timeout 5 busctl --user --json=short call \
    org.kde.kdeconnect /modules/kdeconnect \
    org.kde.kdeconnect.daemon devices bb false false 2>/dev/null) || {
    printf '{"ok":false,"error":"KDE Connect läuft nicht","devices":[]}\n'
    exit 0
}

ids=$(printf '%s' "$ids_json" | jq -r '.data[0][]?' 2>/dev/null) || {
    printf '{"ok":false,"error":"KDE-Connect-Antwort unlesbar","devices":[]}\n'
    exit 0
}

for id in $ids; do
    [ -n "$id" ] || continue
    props=$(timeout 4 busctl --user --json=short call \
        org.kde.kdeconnect "/modules/kdeconnect/devices/$id" \
        org.freedesktop.DBus.Properties GetAll s org.kde.kdeconnect.device 2>/dev/null \
        | jq -c '.data[0] | with_entries(.value = .value.data)' 2>/dev/null) || continue
    [ -n "$props" ] && [ "$props" != "null" ] || continue

    battery=$(timeout 3 busctl --user get-property \
        org.kde.kdeconnect "/modules/kdeconnect/devices/$id/battery" \
        org.kde.kdeconnect.device.battery charge 2>/dev/null | awk '{print $2; exit}')
    case "$battery" in ''|*[!0-9]*) battery=-1 ;; esac
    [ "$battery" -ge 0 ] 2>/dev/null || battery=-1

    printf '%s' "$props" | jq -c --arg id "$id" --argjson battery "$battery" '
        def devicon:
            if .type == "phone" then "smartphone"
            elif .type == "tablet" then "tablet"
            elif .type == "laptop" then "laptop_mac"
            elif .type == "desktop" then "desktop_windows"
            elif .type == "tv" then "tv"
            else "devices" end;
        {
            id: $id,
            name: (.name // "Unbekanntes Gerät"),
            paired: (.isPaired == true),
            reachable: (.isReachable == true),
            type: (.type // "unknown"),
            icon: devicon,
            address: ((.reachableAddresses // [])[0] // ""),
            battery: $battery,
            fingerprint: (.verificationKey // ""),
            pairRequested: (.isPairRequested == true),
            pairRequestedByPeer: (.isPairRequestedByPeer == true)
        }'
done | jq -s '{ok:true, devices:.}'
