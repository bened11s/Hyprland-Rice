pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import qs.modules.services.media

import qs
import qs.modules.services.config

// Ausklapp-Inhalt der Medien-Pille – kein eigenes Fenster, sondern ein Teil
// der Karte selbst (dasselbe Prinzip wie DatePanel in der Notch). Dadurch
// waechst die Pille nach unten, statt dass darunter ein zweites Fenster
// aufpoppt: eine Flaeche, keine Naht.
//
// Von oben nach unten: Quellenzeile, Cover mit duennem Fortschrittsring,
// die beiden Zeiten, Titel, Transport, darunter – nur bei Spotify – der
// Songtext und die Warteschlange. Alles mittig, ohne Kaesten und Trennlinien;
// die Farbe kommt aus dem Theme, nicht mehr aus dem Cover.
Item {
    id: panel

    // Oberkante innerhalb der Karte (= Unterkante der Icon-Reihe)
    property real topOffset: 0
    // Grundfarbe der Karte – die Flaechen hier drin setzen sich davon ab,
    // statt feste Theme-Toene zu nehmen.
    property color tint: Colors.background
    property real padding: 16
    // Teile ein-/ausblenden (Notch-Medienseite: Config.notch.media*)
    property bool showSources: true
    property bool showCover: true
    property bool showRing: true
    property bool showTitle: true
    property bool showProgress: true
    property bool showControls: true
    property bool showQueue: true

    // Cover samt Ring: das Bild ist die feste Groesse, der Ring liegt mit
    // etwas Luft darum. Die Rechnung laeuft von innen nach aussen.
    property real maxCoverSize: 176
    readonly property real ringGap: 7
    readonly property real ringThickness: 3
    readonly property real ringSize: panel.coverSize + (panel.ringGap + panel.ringThickness) * 2
    readonly property real coverSize: Math.min(panel.maxCoverSize,
        Math.max(96, panel.width - panel.padding * 2 - 28))
    readonly property int coverDecode: Number.isFinite(panel.maxCoverSize) ? Math.ceil(panel.maxCoverSize * 2) : 380

    // Platz, den die Karte fuer das Panel bereithalten muss
    readonly property real outerHeight: panel.implicitHeight

    anchors {
        left: parent.left
        right: parent.right
    }
    y: panel.topOffset
    implicitHeight: layout.implicitHeight + panel.padding

    ColumnLayout {
        id: layout

        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            leftMargin: panel.padding
            rightMargin: panel.padding
        }
        spacing: 10

        // ---- Quellenwahl ----
        // Nur eine ruhige Zeile: Punkt, Name der Quelle, Pfeil. Aufgeklappt
        // legt sich die Liste mit eigenem Grund ueber das Cover, statt alles
        // darunter nach unten zu schieben.
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 24
            visible: panel.showSources
            z: 1

            Rectangle {
                width: parent.width
                height: sources.implicitHeight

                radius: 12
                // offen deckend, sonst scheint das Cover durch die Liste
                color: Colors.alpha(Colors.shade(panel.tint, 0.05), 1)
                border.width: sources.open ? 1 : 0
                border.color: Colors.alpha(Colors.outline, 0.4)
                opacity: sources.open ? 1 : 0
                visible: opacity > 0

                Behavior on opacity {
                    NumberAnimation { duration: 140 }
                }
            }

            ColumnLayout {
                id: sources

                property bool open: false

                width: parent.width
                spacing: 0

                // Kopfzeile: zeigt die aktuelle Quelle, klappt die Liste auf
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 24

                    Row {
                        anchors.centerIn: parent
                        spacing: 6

                        // Punkt = spielt gerade
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter

                            width: 5
                            height: 5
                            radius: 2.5
                            color: Colors.primary
                            opacity: Media.playing ? 1 : 0.4

                            Behavior on opacity {
                                NumberAnimation { duration: 200 }
                            }
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            font.family: Config.font

                            text: (Media.source || I18n.tr("Keine Quelle")).toUpperCase()
                            color: Colors.fgSurfaceVariant
                            font.pixelSize: 9
                            font.weight: Font.DemiBold
                            font.letterSpacing: 1
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: sources.open ? "expand_less" : "expand_more"
                            color: Colors.fgSurfaceVariant
                            font.family: "Material Symbols Outlined"
                            font.pixelSize: 13
                        }
                    }

                    HoverHandler {
                        id: sourceHover

                        cursorShape: Qt.PointingHandCursor
                    }

                    TapHandler {
                        onTapped: sources.open = !sources.open
                    }
                }

                // Die Liste. Sie zaehlt in die implicitHeight, dadurch
                // waechst der Grund beim Aufklappen von selbst mit.
                Repeater {
                    model: sources.open ? Media.players : null

                    delegate: Rectangle {
                        id: entry

                        required property var modelData
                        readonly property bool current: Media.active === entry.modelData

                        Layout.fillWidth: true
                        Layout.preferredHeight: 24

                        radius: 8
                        color: entryHover.hovered ? Colors.shade(panel.tint, 0.11) : "transparent"

                        Text {
                            font.family: Config.font
                            anchors {
                                left: parent.left
                                leftMargin: 8
                                verticalCenter: parent.verticalCenter
                            }
                            width: parent.width - 30

                            text: Media.identityOf(entry.modelData)
                            color: entry.current ? Colors.primary : Colors.fgSurfaceVariant
                            font.pixelSize: 10
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                        }

                        // Punkt = spielt gerade
                        Rectangle {
                            anchors {
                                right: parent.right
                                rightMargin: 10
                                verticalCenter: parent.verticalCenter
                            }
                            visible: entry.modelData.isPlaying

                            width: 5
                            height: 5
                            radius: 2.5
                            color: Colors.primary
                        }

                        HoverHandler {
                            id: entryHover

                            cursorShape: Qt.PointingHandCursor
                        }

                        TapHandler {
                            onTapped: {
                                Media.select(entry.modelData);
                                sources.open = false;
                            }
                        }
                    }
                }
            }
        }

        // ---- Cover mit Fortschrittsring ----
        // Der Ring liegt hinter dem Bild: die Spur ist immer da, der Bogen
        // zeigt die Stelle im Titel und laesst sich ziehen.
        Item {
            Layout.preferredWidth: panel.ringSize
            Layout.preferredHeight: panel.ringSize
            Layout.alignment: Qt.AlignHCenter
            visible: panel.showCover

            ProgressRing {
                anchors.fill: parent
                visible: panel.showRing

                thickness: panel.ringThickness
                progress: panel.showProgress ? Media.progress : 0
                interactive: panel.showProgress && Media.canSeek && Media.hasLength
                onSeeked: fraction => Media.seek(fraction)
            }

            // ---- Cover ----
            // Je nach Config.media.cover das runde Bild oder die
            // Schallplatte (VinylCover) – ein Loader, damit nur eines von
            // beiden das Bild decodiert.
            Loader {
                anchors.centerIn: parent
                sourceComponent: Config.media.cover === "vinyl" ? vinylCover : roundCover
            }

            Component {
                id: vinylCover

                VinylCover {
                    size: panel.coverSize
                    tint: panel.tint
                    source: Media.art
                    decode: panel.coverDecode
                    // Dreht nur, solange etwas laeuft und man es sieht
                    spinning: Media.playing && panel.visible
                }
            }

            // Rund, passend zum Ring. `clip: true` reicht dafuer nicht –
            // das schneidet nur am Rechteck. Deshalb eine Kreis-Maske.
            Component {
                id: roundCover

                Rectangle {
                    width: panel.coverSize
                    height: panel.coverSize
                    radius: width / 2
                    color: Colors.shade(panel.tint, 0.08)

                    Image {
                        id: cover

                        anchors.fill: parent
                        source: Media.art
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        // Feste Decodiergroesse: haengt sie an coverSize (= an der
                        // Kartenbreite), decodiert jede Morph-Animation das Cover
                        // pro Frame neu
                        sourceSize.width: panel.coverDecode
                        sourceSize.height: panel.coverDecode
                        // Wird nur als Quelle fuer den Effekt gebraucht
                        visible: false
                    }

                    Item {
                        id: coverMask

                        anchors.fill: parent
                        layer.enabled: true
                        visible: false

                        Rectangle {
                            anchors.fill: parent
                            radius: width / 2
                            color: "black"
                        }
                    }

                    MultiEffect {
                        anchors.fill: parent
                        visible: cover.status === Image.Ready

                        source: cover
                        maskEnabled: true
                        maskSource: coverMask
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: cover.status !== Image.Ready

                        text: "music_note"
                        color: Colors.fgSurfaceVariant
                        font.family: "Material Symbols Outlined"
                        font.pixelSize: 22
                    }
                }
            }
        }

        // ---- Zeiten ----
        // Die Leiste ist weg, der Ring uebernimmt das Scrubben. Beide Zeiten
        // stehen klein unter dem Cover. Der feste Rahmen haelt sie dort – ein
        // Layout-Kind wuerde in der breiten Notch-Karte die volle Breite nehmen.
        Item {
            Layout.preferredWidth: panel.ringSize
            Layout.preferredHeight: times.implicitHeight
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: -4
            visible: panel.showProgress

            RowLayout {
                id: times

                anchors.fill: parent
                spacing: 8

                Text {
                    font.family: Config.font
                    text: Media.formatTime(Media.position)
                    color: Colors.fgSurfaceVariant
                    font.pixelSize: 9
                    font.weight: Font.Medium
                    opacity: Media.hasLength ? 1 : 0.5
                }

                Item {
                    Layout.fillWidth: true
                }

                Text {
                    font.family: Config.font
                    text: Media.hasLength ? Media.formatTime(Media.length) : "--:--"
                    color: Colors.fgSurfaceVariant
                    font.pixelSize: 9
                    font.weight: Font.Medium
                    opacity: Media.hasLength ? 1 : 0.5
                }
            }
        }

        // ---- Titel ----
        Text {
            font.family: Config.font
            Layout.fillWidth: true
            visible: panel.showTitle

            text: Media.title || I18n.tr("Nichts")
            color: Colors.fgBackground
            font.pixelSize: 13
            font.weight: Font.DemiBold
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }

        Text {
            font.family: Config.font
            Layout.fillWidth: true
            Layout.topMargin: -6
            visible: panel.showTitle && text !== ""

            text: Media.artist
            color: Colors.fgSurfaceVariant
            font.pixelSize: 10
            font.weight: Font.Medium
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
        }

        // ---- Transport ----
        // Zwei nackte Knoepfe, dazwischen der gefuellte Play-Kreis.
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 2
            visible: panel.showControls
            spacing: 26

            MediaButton {
                icon: "skip_previous"
                size: 22
                iconColor: Colors.fgBackground
                active: Media.canPrevious
                onTriggered: Media.previous()
            }

            MediaButton {
                icon: Media.playing ? "pause" : "play_arrow"
                size: 20
                filled: true
                active: Media.canToggle
                onTriggered: Media.playPause()
            }

            MediaButton {
                icon: "skip_next"
                size: 22
                iconColor: Colors.fgBackground
                active: Media.canNext
                onTriggered: Media.next()
            }
        }

        // ---- Songtext ----
        // Nur mit Config.media.lyrics. Block mit animierter Wunschhoehe, der
        // auf Null faehrt, wenn es nichts zu zeigen gibt. Ob der Text
        // aufgeklappt ist, weiss nur LyricsView (lokal, nicht in der Config).
        Item {
            id: lyricsBlock

            readonly property bool shown: Config.media.lyrics && Media.available
            readonly property real gap: layout.spacing

            Layout.fillWidth: true
            Layout.topMargin: -lyricsBlock.gap
            Layout.preferredHeight: lyricsBlock.shown ? lyricsCol.implicitHeight + lyricsBlock.gap : 0

            clip: true
            opacity: lyricsBlock.shown ? 1 : 0
            visible: Layout.preferredHeight > 0

            Behavior on Layout.preferredHeight {
                NumberAnimation { duration: Appearance.morphDuration; easing.type: Easing.OutCubic }
            }
            Behavior on opacity {
                NumberAnimation { duration: Appearance.fadeDuration; easing.type: Easing.OutCubic }
            }

            ColumnLayout {
                id: lyricsCol

                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    topMargin: lyricsBlock.gap
                }
                spacing: 2

                LyricsView {
                    Layout.fillWidth: true
                    Layout.preferredHeight: implicitHeight
                    tint: panel.tint
                    shown: panel.visible && lyricsBlock.shown
                }
            }
        }

        // ---- Warteschlange ----
        // Voriger und naechster Titel aus der Spotify-Queue (MediaQueue), als
        // zwei ruhige Zeilen. Gibt es keine Queue (anderer Player, Extension
        // nicht verbunden), faehrt der Block auf Null zusammen – der obere
        // Teil sieht dann aus wie ohne ihn. Der Abstand zur Transportreihe
        // steckt mit im Block (topMargin hebt den Layout-Abstand auf), damit
        // zusammengeklappt auch die Luft weg ist.
        //
        // Darunter ein Umschalter "Warteschlange · N weitere", der die
        // restlichen Titel als kompakte, scrollbare Liste aufklappt
        // (Config.media.queueOpen, bleibt ueber Neustarts).
        Item {
            id: queue

            readonly property bool shown: panel.showQueue && MediaQueue.valid
                                          && (!!MediaQueue.previous || !!MediaQueue.upcoming)
            // Weitere Titel nach "Als Naechstes"
            readonly property int more: Math.max(0, MediaQueue.next.length - 1)
            readonly property bool open: Config.media.queueOpen && queue.more > 0
            // Luft ueber dem Block, gehoert zu ihm
            readonly property real gap: layout.spacing

            Layout.fillWidth: true
            Layout.topMargin: -queue.gap
            // Die Liste liegt ausserhalb von queueRows und zaehlt nur
            // aufgeklappt mit: so hat die Hoehe ein festes Ziel und eine
            // einzige Animation, die Liste wird beim Zuklappen vom Rand
            // abgeschnitten statt vorher zu verschwinden
            Layout.preferredHeight: queue.shown
                ? queueRows.implicitHeight + queue.gap + (queue.open ? queueList.height + queueList.anchors.topMargin : 0)
                : 0

            clip: true
            opacity: queue.shown ? 1 : 0
            // Unsichtbare Elemente ueberspringt das Layout ganz (auch ihre
            // Raender) – deshalb an der animierten Wunschhoehe festmachen,
            // nicht an `height`, das vom Layout erst gesetzt wird
            visible: Layout.preferredHeight > 0

            Behavior on Layout.preferredHeight {
                NumberAnimation { duration: Appearance.morphDuration; easing.type: Easing.OutCubic }
            }
            Behavior on opacity {
                NumberAnimation { duration: Appearance.fadeDuration; easing.type: Easing.OutCubic }
            }

            ColumnLayout {
                id: queueRows

                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    topMargin: queue.gap
                }
                spacing: 2

                QueueRow {
                    visible: !!MediaQueue.previous
                    track: MediaQueue.previous
                    caption: I18n.tr("Zuvor")
                    tint: panel.tint
                    // Spotifys "Zurueck" startet den laufenden Titel neu, wenn
                    // er schon ein paar Sekunden laeuft – erst an den Anfang,
                    // dann springt es wirklich zum vorigen
                    onTriggered: {
                        Media.seek(0);
                        Media.previous();
                    }
                }

                QueueRow {
                    visible: !!MediaQueue.upcoming
                    track: MediaQueue.upcoming
                    caption: I18n.tr("Als Nächstes")
                    tint: panel.tint
                    onTriggered: Media.next()
                }

                // Umschalter: nur, wenn es ueberhaupt mehr gibt
                Item {
                    id: queueToggle

                    visible: queue.more > 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: 20

                    Rectangle {
                        anchors.fill: parent
                        radius: 6
                        color: toggleHover.hovered ? Colors.shade(panel.tint, 0.11) : "transparent"

                        Behavior on color {
                            ColorAnimation { duration: Appearance.fadeDuration }
                        }
                    }

                    Text {
                        anchors {
                            left: parent.left
                            leftMargin: 8
                            verticalCenter: parent.verticalCenter
                        }
                        font.family: Config.font
                        text: I18n.tr(queue.more === 1 ? "Warteschlange · %1 weiterer" : "Warteschlange · %1 weitere").arg(queue.more)
                        color: Colors.alpha(Colors.fgSurfaceVariant, 0.75)
                        font.pixelSize: 9
                        font.weight: Font.DemiBold
                    }

                    Text {
                        anchors {
                            right: parent.right
                            rightMargin: 6
                            verticalCenter: parent.verticalCenter
                        }
                        text: "expand_more"
                        color: Colors.fgSurfaceVariant
                        font.family: "Material Symbols Outlined"
                        font.pixelSize: 14
                        rotation: queue.open ? 180 : 0

                        Behavior on rotation {
                            NumberAnimation { duration: Appearance.fadeDuration; easing.type: Easing.OutCubic }
                        }
                    }

                    HoverHandler {
                        id: toggleHover

                        cursorShape: Qt.PointingHandCursor
                    }

                    TapHandler {
                        onTapped: Config.set("media", "queueOpen", !Config.media.queueOpen)
                    }
                }
            }

            // Die Liste haengt unter den Zeilen; ihre Hoehe ist immer die
            // volle Wunschhoehe, ob sie zu sehen ist, entscheidet der
            // Block drueber (siehe Layout.preferredHeight)
            QueueList {
                id: queueList

                anchors {
                    left: parent.left
                    right: parent.right
                    top: queueRows.bottom
                    topMargin: 2
                }
                height: wantedHeight
                visible: queue.more > 0
                tint: panel.tint
            }
        }
    }
}
