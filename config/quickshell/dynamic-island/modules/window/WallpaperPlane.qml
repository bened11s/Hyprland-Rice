pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects

import qs

// Eine Bildebene der WallpaperStage. Es gibt immer zwei davon: die vordere
// zeigt das aktuelle Bild bzw. blendet beim Wechsel das neue ein, die hintere
// haelt waehrenddessen das alte (oder laedt unsichtbar das naechste).
//
// Wie die Ebene sich bewegt, sagt die Stage ueber kind/progress/isFront –
// hier steht nur, wie jede Animation aussieht.
Item {
    id: plane

    // ---- von der Stage ----
    property size decodeSize
    property bool isFront: false
    property bool transitioning: false
    property string kind: "blende"
    property real progress: 1

    // ---- Bild ----
    // path: welches Wallpaper (das, was der Dienst meint); file: was wirklich
    // geladen ist – beim Blaettern ein Bild aus dem Bildschirm-Cache
    property string path: ""
    property string file: ""
    // Kleines Bild (Thumb): in seiner Groesse dekodieren, nicht in decodeSize
    // – mit PreserveAspectCrop rechnet Qt sonst auch hoch
    property bool small: false
    readonly property bool ready: plane.path !== "" && img.status === Image.Ready

    // Laesst sich das Bild nicht laden (geloescht, kaputt, falscher Pfad),
    // kommt statt einer leeren Flaeche das hier. Nur ein Versuch – scheitert
    // auch der Fallback, bleibt es eben leer.
    readonly property url fallback: Qt.resolvedUrl("../../assets/wallpaper-error.jpg")
    property bool failed: false

    function load(p: string, file: string, small: bool): void {
        plane.path = p;
        plane.file = file;
        plane.failed = false;
        // Vor der Quelle setzen: sourceSize wechseln laedt neu
        plane.small = small;
        img.source = file !== "" ? `file://${file}` : "";
    }

    readonly property bool animFront: plane.isFront && plane.transitioning
    readonly property bool animBack: !plane.isFront && plane.transitioning
    readonly property real p: plane.animFront ? plane.progress : 1

    // karte: das neue Bild liegt als 16:9-Karte in der Mitte, waechst aufs
    // Vollbild und legt dabei die Rundung ab. Das alte bleibt geblurrt und
    // abgedunkelt dahinter stehen.
    readonly property bool carding: plane.animFront && plane.kind === "karte"
    readonly property bool frosted: plane.animBack && plane.kind === "karte"

    // Startgroesse der Karte: 46 % der Breite, 16:9
    readonly property real cardW0: plane.width * 0.46
    readonly property real cardH0: plane.cardW0 * 9 / 16
    readonly property real cardW: plane.carding ? plane.cardW0 + (plane.width - plane.cardW0) * plane.p
                                               : plane.width
    readonly property real cardH: plane.carding ? plane.cardH0 + (plane.height - plane.cardH0) * plane.p
                                               : plane.height
    readonly property real cardRadius: plane.carding ? 26 * (1 - plane.p) : 0

    width: parent?.width ?? 0
    height: parent?.height ?? 0
    z: plane.isFront ? 1 : 0
    // Hinten nur sichtbar, solange das alte Bild durchscheint – laedt dort
    // schon das naechste, soll davon nichts zu sehen sein (Bilder mit Alpha)
    visible: plane.isFront || plane.transitioning

    // blende: Deckkraft. zoom: Deckkraft und von gross auf normal.
    opacity: plane.animFront && (plane.kind === "blende" || plane.kind === "zoom") ? plane.p : 1

    // schieben: das neue faehrt von rechts herein, das alte weicht mit
    // weniger Weg nach links aus (Parallaxe statt starrer Schiebetuer)
    x: plane.kind !== "schieben" ? 0
        : plane.animFront ? plane.width * (1 - plane.p)
        : plane.animBack ? -plane.width * 0.3 * plane.progress
        : 0

    // kreis: das neue Bild waechst als Kreis aus der Insel oben in der Mitte
    readonly property bool masked: plane.animFront && plane.kind === "kreis"

    // wischen: das neue schiebt sich als Kante von links nach rechts drueber
    readonly property bool wiping: plane.animFront && plane.kind === "wischen"

    Item {
        id: window

        width: plane.wiping ? plane.width * plane.p : plane.width
        height: plane.height
        clip: plane.wiping
        // karte: die Karte steht anfangs leicht im Raum gedreht und kommt
        // beim Aufziehen in die Frontale
        transform: Rotation {
            axis.x: 0
            axis.y: 1
            axis.z: 0
            angle: plane.carding ? -16 * (1 - plane.p) : 0
            origin.x: plane.width / 2
            origin.y: plane.height / 2
        }

        Image {
            id: img

            // karte: als 16:9-Karte in der Mitte, sonst bildschirmfuellend
            x: (plane.width - width) / 2
            y: (plane.height - height) / 2
            width: plane.cardW
            height: plane.cardH
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            // Nur in Bildschirmgroesse decodieren (statt z. B. 6K voll) und
            // ueber den Cache teilen – beide Monitore zeigen dasselbe Bild.
            // Ein Thumb bleibt klein (0x0 = Originalgroesse) und wird nur
            // beim Zeichnen hochgezogen (smooth)
            sourceSize: plane.small ? Qt.size(0, 0) : plane.decodeSize
            smooth: true
            cache: true
            // karte/frosted zeichnen das Bild ueber einen Effekt (Maske bzw.
            // Unschaerfe) – dann darf es selbst nicht auch noch stehen
            visible: !plane.masked && !plane.carding && !plane.frosted

            onStatusChanged: {
                if (status === Image.Error && plane.path !== "" && !plane.failed) {
                    console.warn("Wallpaper laedt nicht, nehme Fallback:", plane.path);
                    plane.failed = true;
                    img.source = plane.fallback;
                }
            }

            scale: plane.kind !== "zoom" ? 1
                : plane.animFront ? 1.12 - 0.12 * plane.p
                : plane.animBack ? 1 + 0.04 * plane.progress
                : 1
        }

        Item {
            id: circle

            anchors.fill: img
            visible: false
            // Dauerhaft an: schaltet man den Layer erst zum Uebergang ein,
            // behaelt MultiEffect die leere Textur von vorher und das neue
            // Bild bleibt unsichtbar. Dafuer in Viertelaufloesung – das spart
            // Grafikspeicher und macht die Kreiskante beim Hochskalieren weich.
            layer.enabled: true
            layer.smooth: true
            layer.textureSize: Qt.size(Math.max(1, width / 4), Math.max(1, height / 4))

            Rectangle {
                // Bis in die unteren Ecken: von oben-mitte aus gemessen
                readonly property real reach: Math.hypot(plane.width / 2, plane.height)

                width: 2 * reach * plane.p
                height: width
                radius: width / 2
                x: (plane.width - width) / 2
                y: -height / 2
                color: "black"
                antialiasing: true
            }
        }

        MultiEffect {
            anchors.fill: img
            visible: plane.masked

            source: img
            maskEnabled: true
            maskSource: circle
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
        }

        // karte: runde Ecken gehen nur ueber eine Maske – `clip` schneidet
        // rechteckig. Der Radius laeuft mit, bis die Karte randlos ist.
        Item {
            id: card

            anchors.fill: img
            layer.enabled: true
            visible: false

            Rectangle {
                anchors.fill: parent
                radius: plane.cardRadius
                color: "black"
            }
        }

        MultiEffect {
            anchors.fill: img
            visible: plane.carding

            source: img
            maskEnabled: true
            maskSource: card
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
        }

        // karte: das alte Bild bleibt unscharf hinter der Karte stehen. blurMax
        // bewusst niedrig – eine Vollbildunschaerfe je Frame ist auf schwacher
        // GPU teuer, und groesser wirkt sie ohnehin nur matschiger
        MultiEffect {
            anchors.fill: img
            visible: plane.frosted

            source: img
            blurEnabled: true
            blur: 1
            blurMax: 64
        }

        // karte: Scrim darueber – der Schirm dunkelt ab, waehrend die Karte
        // aufzieht
        Rectangle {
            anchors.fill: parent
            visible: plane.frosted
            color: Colors.background
            opacity: 0.35 + 0.25 * plane.progress
        }

        // karte: Akzentlinie unter der Karte, wie unter der Auswahl im
        // Karussell. Sie verschwindet, sobald die Karte alles bedeckt.
        Rectangle {
            visible: plane.carding
            width: plane.cardW * 0.22
            height: 3
            radius: 1.5
            x: (plane.width - width) / 2
            y: img.y + img.height + 16
            color: Colors.primary
            opacity: 1 - plane.p
        }
    }

    // Weicher Schatten an der Wischkante, damit sie wie ein Blatt ueber dem
    // alten Bild liegt statt wie ein harter Schnitt
    Rectangle {
        visible: plane.wiping
        x: window.width
        width: 48
        height: plane.height
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Qt.rgba(0, 0, 0, 0.35) }
            GradientStop { position: 1; color: "transparent" }
        }
    }
}
