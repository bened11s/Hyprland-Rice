pragma ComponentBehavior: Bound
import QtQuick
import qs.modules.services.config
import qs.modules.services.wallpaper

// Hintergrundbild eines Monitors samt Uebergang beim Wechsel.
//
// Zwei Ebenen (WallpaperPlane): das neue Bild laedt unsichtbar in der
// hinteren, und erst wenn es fertig dekodiert ist, wird sie zur vorderen und
// spielt den Uebergang ueber dem alten Bild ab. Danach wird das alte frei.
//
// Welches Bild gilt, sagt der Wallpapers-Dienst: das gesetzte oder – waehrend
// man in der Auswahl blaettert – das vorgeschaute. Welche Animation, sagt
// Config.wallpaper.transition (Auswahl im Menue).
//
// Beim Blaettern startet der Uebergang sofort (Bildschirm-Cache,
// Wallpapers.displayFor – ~20 ms Dekodieren), ist kurz und bremst nur aus
// (OutCubic statt InOut, damit gleich etwas passiert). Kommt der naechste
// Schritt mitten hinein, wird der laufende abgeschlossen und der neue
// beginnt. Still geht es, wenn nur die Datei wechselt, nicht das Bild
// (Cache -> Original beim Setzen).
//
// Frueher hing der Hintergrund hier manchmal auf einem alten Bild: kam der
// Pfad auf ein Bild zurueck, das die verdeckte Ebene noch fertig geladen
// hatte, aenderte sich ihr `status` nicht mehr – das Signal, auf das der
// Wechsel wartete, kam also nie. Jetzt wird nach dem Laden ausdruecklich
// nachgesehen (`ready`), statt nur auf Signale zu hoffen.
Item {
    id: stage

    // In dieser Groesse dekodieren (Monitoraufloesung)
    property size decodeSize

    readonly property string path: Wallpapers.current

    property Item front: planeA
    readonly property Item back: stage.front === planeA ? planeB : planeA

    property string kind: "blende"
    property real progress: 1
    // Laufender Uebergang ist einer beim Blaettern (kurz, OutCubic)
    property bool quick: false
    readonly property bool transitioning: anim.running

    clip: true

    onPathChanged: stage.show(stage.path)
    Component.onCompleted: stage.show(stage.path)

    // Vorschau zu Ende, das Bild aber dasselbe (gesetzt, was man gerade
    // ansah): `current` aendert sich nicht, die Datei aber schon – vom
    // Cache-Bild aufs Original. Per callLater: erst wenn `current` und
    // `path` nachgezogen haben (Reihenfolge der Benachrichtigung)
    function reshow(): void {
        stage.show(stage.path);
    }

    Connections {
        target: Wallpapers

        function onShowPreviewChanged(): void {
            Qt.callLater(stage.reshow);
        }
    }

    function show(p: string): void {
        if (p === "")
            return;

        if (anim.running) {
            anim.stop();
            // Zurueck aufs alte Bild (Escape mitten im Vorschau-Uebergang):
            // abbrechen, das alte liegt ja noch fertig darunter
            if (stage.back.path === p) {
                stage.front = stage.back;
                stage.settle();
                return;
            }
            // Sonst den laufenden Uebergang abschliessen – unten wuerde gleich
            // das Bild getauscht, das gerade noch durchscheint
            stage.settle();
        }

        // Ein kleines Vorschaubild (Wallpapers.previewThumb) wird in seiner
        // Groesse dekodiert statt in Monitoraufloesung
        const shown = Wallpapers.displayFor(p);

        // Vorne steht das Bild schon – in derselben Datei oder als Original
        // (nie gegen das Cache-Bild zuruecktauschen)
        if (stage.front.path === p && (stage.front.file === shown.file || stage.front.file === p)) {
            // Ein anderes Bild, das hinten noch laedt, wird nicht mehr gebraucht
            stage.back.load("", "", false);
            return;
        }

        // Laedt hinten schon genau das: weiter warten statt neu anfangen
        if (stage.back.path === p && stage.back.file === shown.file && !stage.back.ready)
            return;

        stage.back.load(p, shown.file, shown.small);
        if (stage.back.ready)
            stage.begin();
        // sonst geht es in planeReady weiter, sobald das Bild dekodiert ist
    }

    function planeReady(plane: Item): void {
        if (plane === stage.back && plane.path === stage.path && !anim.running)
            stage.begin();
    }

    function begin(): void {
        const incoming = stage.back;
        // Beim Start der Shell gibt es noch kein altes Bild – einfach einblenden
        const first = stage.front.path === "";
        // Ohne Animation, wenn nur die Datei des gleichen Bilds wechselt
        // (Cache -> Original)
        const same = stage.front.path === incoming.path;
        stage.kind = first ? "blende" : same ? "aus" : Wallpapers.transitionFor(incoming.path);
        // "karte" ist der Uebergang fuers Setzen, nicht fuers Blaettern: beim
        // Vorschauen liegt nur ein Thumb vor, als Karte auf Bildschirmgroesse
        // waere das unscharf – da bleibt es beim Kreuzblenden
        if (stage.kind === "karte" && Wallpapers.showPreview)
            stage.kind = "blende";
        stage.front = incoming;

        const full = Math.max(0, Config.wallpaper.duration);
        // Beim Blaettern kurz, sonst laeuft jeder Schritt hinter dem letzten her
        stage.quick = Wallpapers.showPreview;
        stage.play(stage.quick ? Math.min(full, 280) : full);
    }

    function play(duration: int): void {
        if (stage.kind === "aus" || duration <= 0) {
            stage.settle();
            return;
        }

        stage.progress = 0;
        anim.duration = duration;
        // karte: die Karte schiesst erst raus und kommt dann ruhig an;
        // beim Blaettern ebenfalls nur ausbremsen, damit gleich etwas passiert
        anim.easing.type = stage.quick || stage.kind === "karte" || stage.kind === "blende" || stage.kind === "zoom"
                          ? Easing.OutCubic
                          : Easing.InOutCubic;
        anim.restart();
    }

    // Uebergang fertig: vorne steht das neue Bild, das alte wird freigegeben
    function settle(): void {
        stage.progress = 1;
        stage.back.load("", "", false);
    }

    NumberAnimation {
        id: anim

        target: stage
        property: "progress"
        from: 0
        to: 1
        onFinished: stage.settle()
    }

    WallpaperPlane {
        id: planeA

        decodeSize: stage.decodeSize
        isFront: stage.front === planeA
        transitioning: stage.transitioning
        kind: stage.kind
        progress: stage.progress
        onReadyChanged: if (ready) stage.planeReady(planeA)
    }

    WallpaperPlane {
        id: planeB

        decodeSize: stage.decodeSize
        isFront: stage.front === planeB
        transitioning: stage.transitioning
        kind: stage.kind
        progress: stage.progress
        onReadyChanged: if (ready) stage.planeReady(planeB)
    }
}
