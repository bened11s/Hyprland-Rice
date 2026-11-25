pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes

import qs

// Duenner Ring um das Cover: links die Spur, darueber der Fortschritt.
// Er ist gleichzeitig der Regler – ziehen oder klicken setzt die Stelle.
// Im Bild drin passiert nichts, sonst wuerde jeder Klick aufs Cover springen.
Item {
    id: ring

    property real progress: 0
    property real thickness: 3
    property color color: Colors.primary
    property color trackColor: Colors.alpha(Colors.fgBackground, 0.09)
    // false = nicht scrubben (kein Titel, keine Laenge, kein Seek)
    property bool interactive: true

    signal seeked(real fraction)

    readonly property real radius: Math.min(width, height) / 2 - ring.thickness / 2

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        // Spur
        ShapePath {
            strokeColor: ring.trackColor
            strokeWidth: ring.thickness
            fillColor: "transparent"

            PathAngleArc {
                centerX: ring.width / 2
                centerY: ring.height / 2
                radiusX: ring.radius
                radiusY: ring.radius
                startAngle: 0
                sweepAngle: 360
            }
        }

        // Wert, von oben im Uhrzeigersinn. 359.9 statt 360: ein voller
        // Kreis mit runden Enden wuerde die Enden uebereinanderlegen.
        ShapePath {
            strokeColor: ring.color
            strokeWidth: ring.thickness
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap

            PathAngleArc {
                centerX: ring.width / 2
                centerY: ring.height / 2
                radiusX: ring.radius
                radiusY: ring.radius
                startAngle: -90
                sweepAngle: Math.max(0, Math.min(359.9, ring.progress * 360))
            }
        }
    }

    // Winkel -> Anteil. 0 liegt oben, dann im Uhrzeigersinn.
    function seekAt(pos): void {
        const dx = pos.x - ring.width / 2;
        const dy = pos.y - ring.height / 2;
        const dist = Math.sqrt(dx * dx + dy * dy);
        // Nur der Ring zaehlt, nicht das Cover und nicht der Kartenrand
        if (dist < ring.radius - ring.thickness || dist > ring.radius + ring.thickness * 3)
            return;
        let angle = Math.atan2(dy, dx) + Math.PI / 2;
        if (angle < 0)
            angle += Math.PI * 2;
        ring.seeked(angle / (Math.PI * 2));
    }

    TapHandler {
        enabled: ring.interactive
        onTapped: point => ring.seekAt(point.position)
    }

    DragHandler {
        id: scrub

        enabled: ring.interactive
        target: null

        onCentroidChanged: if (scrub.active)
            ring.seekAt(scrub.centroid.position)
    }

    HoverHandler {
        enabled: ring.interactive
        cursorShape: Qt.PointingHandCursor
    }
}
