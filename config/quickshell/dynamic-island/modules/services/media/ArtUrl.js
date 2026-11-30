.pragma library

// Prueft eine Cover-Adresse, bevor sie an curl geht.
//
// MPRIS-Artwork kommt von aussen: eine Webseite setzt ueber
// navigator.mediaSession.metadata.artwork[].src eine beliebige URL, die als
// mpris:artUrl hier ankommt. Ohne Filter wuerde curl damit Loopback- und
// LAN-Ziele abrufen (blinde SSRF) und bei redirects sogar andere Schemata.
//
// Erlaubt sind nur http(s) mit oeffentlichem Hostnamen. IP-Literale in
// privaten, Loopback-, Link-Local- und CGNAT-Bereichen sowie lokale
// Namensendungen fliegen raus. Den Rest erledigt curl selbst
// (--proto/--proto-redir, siehe Media.qml).
function allowed(raw) {
    if (typeof raw !== "string" || raw.length > 2048)
        return false;

    const m = /^(https?):\/\/([^\/?#]+)/i.exec(raw);
    if (!m)
        return false;

    let host = m[2].substring(m[2].lastIndexOf("@") + 1);

    // IPv6 in eckigen Klammern
    if (host.charAt(0) === "[") {
        const end = host.indexOf("]");
        if (end < 0)
            return false;
        host = host.substring(1, end).toLowerCase();
        if (host === "::1" || /^(fc|fd|fe8|fe9|fea|feb)/.test(host))
            return false;
        return true;
    }

    host = host.split(":")[0].toLowerCase();
    if (!host || host === "localhost")
        return false;
    if (/\.(local|localhost|internal|lan|home\.arpa)$/.test(host))
        return false;

    const parts = host.split(".");
    if (parts.length === 4 && parts.every(p => /^\d{1,3}$/.test(p) && +p <= 255)) {
        const a = +parts[0];
        const b = +parts[1];
        if (a === 0 || a === 10 || a === 127)
            return false;
        if (a === 169 && b === 254)
            return false;
        if (a === 172 && b >= 16 && b <= 31)
            return false;
        if (a === 192 && b === 168)
            return false;
        if (a === 100 && b >= 64 && b <= 127)
            return false;
        if (a >= 224)
            return false;
        return true;
    }

    // Einzelnamen wie "nas" oder "router" sind lokal, nicht oeffentlich
    return host.indexOf(".") > 0;
}
