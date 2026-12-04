pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import qs.modules.services.notifications

import qs
import qs.modules.services.config
import qs.modules.widgets

// Popup fuer das Notch-Layout: die Leiste besteht dort nur aus der schwarzen
// Notch, die Benachrichtigungs-Pille der Insel/Leiste wird gar nicht gebaut.
// Ohne diese Karte waere eine neue Nachricht unsichtbar, bis man das
// Untermenue oeffnet – bisher sprang hier mako ein (eigener Daemon, eigener
// Stil am rechten Bildschirmrand).
//
// Die Karte haengt mittig unter der Notch, waechst dort heraus und verschwindet
// nach der Zeit, die die App mitschickt wieder. Sie ist absichtlich eine
// schwebende Karte und keine Verlaengerung der Notch: die Notch ist je nach
// Inhalt unterschiedlich breit, ein mitschwingendes T wuerde sie verformen.
Item {
    id: root

    // { notif, time } aus dem Dienst
    property var entry: null
    // Karte sichtbar (Ein-/Ausblenden laeuft ueber opacity)
    property bool shown: false
    // Nur zeigen, solange die Notch flach ist (Bar.qml setzt das)
    property bool allowed: true
    // Zeiger liegt auf der Karte -> Restzeit anhalten
    readonly property bool hovered: hoverHandler.hovered

    readonly property var notif: root.entry?.notif ?? null
    readonly property bool critical: root.notif?.urgency === NotificationUrgency.Critical
    readonly property color accent: root.critical ? Colors.error : Colors.primary

    readonly property real cardWidth: 420
    readonly property real pad: 14
    readonly property real chipSize: 38
    readonly property real closeSize: 22

    // Restzeit als 0..1 – der duenne Strich am unteren Rand zeigt sie
    property real remaining: 1
    property int lifetime: 6000

    // Aktionen ohne "default" (die gehoert dem Klick auf die Karte), wie in
    // NotificationRow; mehr als drei werden nicht gezeigt.
    readonly property var buttons: (root.notif?.actions ?? [])
        .filter(a => a.identifier !== "default")
        .slice(0, 3)

    // Symbol, wenn die App kein Theme-Icon mitliefert (viele Apps schicken
    // nur einen symbolischen 16-px-Hinweis, den Quickshell leer rendert)
    function glyphFor(app: string): string {
        const a = (app || "").toLowerCase();
        if (a.indexOf("spotify") >= 0 || a.indexOf("music") >= 0 || a.indexOf("musik") >= 0)
            return "music_note";
        if (a.indexOf("discord") >= 0 || a.indexOf("telegram") >= 0 || a.indexOf("signal") >= 0
                || a.indexOf("whatsapp") >= 0 || a.indexOf("chat") >= 0)
            return "forum";
        if (a.indexOf("firefox") >= 0 || a.indexOf("chrome") >= 0 || a.indexOf("zen") >= 0
                || a.indexOf("browser") >= 0)
            return "public";
        if (a.indexOf("steam") >= 0 || a.indexOf("game") >= 0)
            return "sports_esports";
        if (a.indexOf("kitty") >= 0 || a.indexOf("terminal") >= 0)
            return "terminal";
        if (a.indexOf("mail") >= 0 || a.indexOf("thunderbird") >= 0)
            return "mail";
        if (root.critical)
            return "release_alert";
        return "notifications";
    }

    // Echtes App-Icon, sonst nichts (dann greift das Symbol). `image` ist bei
    // vielen Apps kein Pfad, sondern nur ein Icon-Name ("spotify") oder schon
    // eine "image://icon/…"-URL – beides muss durch die Icon-Theme-Suche, sonst
    // malt Qt ein kaputtes Bild.
    readonly property string iconSource: {
        const n = root.notif;
        if (!n)
            return "";
        const img = n.image ?? "";
        if (img.indexOf("/") === 0)
            return "file://" + img;
        let name = img;
        if (name.indexOf("image://icon/") === 0)
            name = name.slice(13);
        else if (name.indexOf("://") > 0)
            return name;
        if (name === "")
            name = n.appIcon ?? "";
        // Einige Icon-Themes kennen nur "spotify-launcher" o. Ae. – einmal
        // durch die naheliegenden Varianten gehen, bevor das Symbol greift.
        const candidates = [name, name + "-launcher", name + "-client", name.toLowerCase()];
        for (const candidate of candidates) {
            if (candidate === "")
                continue;
            const path = Quickshell.iconPath(candidate, true);
            if (path)
                return path;
        }
        return "";
    }

    width: root.cardWidth
    // Karte + Platz fuer den Schatten; die Karte selbst bestimmt die Hoehe
    height: content.implicitHeight + 2 * root.pad + 2

    opacity: root.shown ? 1 : 0
    visible: root.allowed && opacity > 0.001
    enabled: root.shown
    scale: root.shown ? 1 : 0.97

    transform: Translate {
        x: root.slide
        y: root.shown ? 0 : -10
    }

    // Seitlich wegziehen entfernt die Nachricht
    property real slide: 0

    Behavior on opacity {
        NumberAnimation { duration: Appearance.fadeDuration; easing.type: Easing.OutCubic }
    }
    Behavior on scale {
        NumberAnimation { duration: Appearance.morphDuration; easing.type: Easing.OutCubic }
    }
    Behavior on slide {
        enabled: !swipe.active
        NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
    }
    // Aktionen erscheinen erst beim Hovern – ohne Animation springt die Karte
    Behavior on height {
        NumberAnimation { duration: Appearance.fadeDuration; easing.type: Easing.OutCubic }
    }

    function show(e: var): void {
        const timeout = e?.notif?.expireTimeout ?? 0;
        // 0 heisst "Standard", -1 "nie" – beides bekommt eine feste Zeit,
        // sonst haengt die Karte ewig im Bild.
        root.lifetime = Math.min(9000, Math.max(3200, timeout > 0 ? timeout : 6000));
        root.entry = e;
        root.remaining = 1;
        root.slide = 0;
        root.shown = true;
        lifeAnim.restart();
    }

    function hide(): void {
        root.shown = false;
    }

    Connections {
        target: Notifications

        function onArrived(e: var): void {
            root.show(e);
        }
    }

    // Laeuft rueckwaerts, solange der Zeiger auf der Karte steht
    NumberAnimation {
        id: lifeAnim

        target: root
        property: "remaining"
        from: 1
        to: 0
        duration: root.lifetime
        easing.type: Easing.Linear
        paused: root.hovered
        onFinished: root.hide()
    }

    HoverHandler {
        id: hoverHandler
    }

    // Klick auf die Karte loest die Standard-Aktion aus
    TapHandler {
        enabled: root.shown
        onTapped: {
            Notifications.defaultAction(root.entry)?.invoke();
            root.hide();
        }
    }

    DragHandler {
        id: swipe

        target: null
        yAxis.enabled: false
        enabled: root.shown

        onTranslationChanged: if (swipe.active)
            root.slide = swipe.activeTranslation.x
        onActiveChanged: {
            if (swipe.active)
                return;
            if (Math.abs(root.slide) > root.cardWidth * 0.3) {
                Notifications.dismiss(root.entry);
                root.hide();
            }
            root.slide = 0;
        }
    }

    Surface {
        id: card

        anchors.fill: parent

        maxRadius: 16
        baseColor: Colors.alpha(Colors.background, 0.94)
        borderWidth: 1
        borderColor: Colors.alpha(Colors.outline, 0.45)
        // In der Notch liegen die Pillen sonst flach ohne Schatten – die Karte
        // schwebt aber ueber Fenstern und darf sich abheben.
        shadow: Appearance.shadow
        shadowStrength: root.shown ? 1 : 0

        Behavior on shadowStrength {
            NumberAnimation { duration: Appearance.fadeDuration }
        }

        Column {
            id: content

            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                margins: root.pad
            }
            spacing: 10

            Item {
                width: parent.width
                height: Math.max(root.chipSize, textColumn.implicitHeight)

                // ---- App-Icon ----
                Rectangle {
                    id: chip

                    width: root.chipSize
                    height: root.chipSize
                    radius: 12
                    color: Colors.alpha(root.accent, root.critical ? 0.2 : 0.14)

                    Image {
                        id: chipImage

                        anchors.centerIn: parent
                        width: 24
                        height: 24
                        source: root.iconSource
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        sourceSize.width: 48
                        sourceSize.height: 48
                        visible: status === Image.Ready
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: chipImage.status !== Image.Ready
                        text: root.glyphFor(root.notif?.appName ?? "")
                        color: root.accent
                        font.family: "Material Symbols Outlined"
                        font.pixelSize: 20
                    }
                }

                // ---- App, Zeit, Titel, Text ----
                Column {
                    id: textColumn

                    anchors {
                        left: chip.right
                        leftMargin: 12
                        right: closeButton.left
                        rightMargin: 8
                        verticalCenter: parent.verticalCenter
                    }
                    spacing: 3

                    Row {
                        width: parent.width
                        spacing: 6

                        Text {
                            font.family: Config.font
                            text: (root.notif?.appName ?? "").toUpperCase()
                            color: Colors.alpha(Colors.fgSurfaceVariant, 0.85)
                            font.pixelSize: 9
                            font.weight: Font.Medium
                            font.letterSpacing: 0.8
                            elide: Text.ElideRight
                            width: Math.min(implicitWidth, parent.width - 70)
                        }

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: ageText.text !== ""
                            width: 2.5
                            height: 2.5
                            radius: height / 2
                            color: Colors.alpha(Colors.fgSurfaceVariant, 0.55)
                        }

                        Text {
                            id: ageText
                            font.family: Config.font
                            anchors.verticalCenter: parent.verticalCenter
                            text: {
                                void Notifications.tick;
                                return Notifications.formatAge(root.entry?.time ?? null);
                            }
                            color: Colors.alpha(Colors.fgSurfaceVariant, 0.75)
                            font.pixelSize: 9
                        }

                        // Weitere offene Nachrichten
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: Notifications.count > 1
                            width: moreText.implicitWidth + 10
                            height: 14
                            radius: height / 2
                            color: Colors.alpha(root.accent, 0.14)

                            Text {
                                id: moreText
                                anchors.centerIn: parent
                                font.family: Config.font
                                text: `+${Notifications.count - 1}`
                                color: root.accent
                                font.pixelSize: 9
                                font.weight: Font.DemiBold
                            }
                        }
                    }

                    Text {
                        font.family: Config.font
                        width: parent.width
                        text: root.notif?.summary ?? ""
                        color: root.critical ? Colors.error : Colors.fgBackground
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }

                    Text {
                        font.family: Config.font
                        width: parent.width
                        visible: text !== ""
                        textFormat: Text.StyledText
                        text: root.notif?.body ?? ""
                        color: Colors.alpha(Colors.fgSurfaceVariant, 0.94)
                        font.pixelSize: 11
                        lineHeight: 1.1
                        elide: Text.ElideRight
                        maximumLineCount: 2
                        wrapMode: Text.Wrap
                    }
                }

                // ---- Schliessen ----
                Rectangle {
                    id: closeButton

                    anchors {
                        right: parent.right
                        top: parent.top
                    }
                    width: root.closeSize
                    height: root.closeSize
                    radius: height / 2
                    color: closeArea.containsMouse ? Colors.alpha(Colors.fgSurface, 0.14) : "transparent"
                    opacity: root.hovered ? 1 : 0

                    Behavior on opacity {
                        NumberAnimation { duration: Appearance.fadeDuration }
                    }
                    Behavior on color {
                        ColorAnimation { duration: 120 }
                    }

                    Text {
                        anchors.centerIn: parent
                        text: "close"
                        color: Colors.alpha(Colors.fgSurfaceVariant, 0.9)
                        font.family: "Material Symbols Outlined"
                        font.pixelSize: 14
                    }

                    MouseArea {
                        id: closeArea

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            Notifications.dismiss(root.entry);
                            root.hide();
                        }
                    }
                }
            }

            // ---- Aktionsknoepfe (erst beim Hovern) ----
            Row {
                width: parent.width
                spacing: 6
                visible: root.hovered && root.buttons.length > 0

                Repeater {
                    model: root.buttons

                    Rectangle {
                        id: actionButton

                        required property var modelData

                        implicitWidth: actionText.implicitWidth + 20
                        implicitHeight: 24
                        radius: height / 2
                        color: actionArea.containsMouse ? Colors.alpha(root.accent, 0.3)
                                                        : Colors.alpha(root.accent, 0.16)

                        Behavior on color {
                            ColorAnimation { duration: 120 }
                        }

                        Text {
                            id: actionText

                            anchors.centerIn: parent
                            font.family: Config.font
                            text: actionButton.modelData.text
                            color: root.accent
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                        }

                        MouseArea {
                            id: actionArea

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                actionButton.modelData.invoke();
                                root.hide();
                            }
                        }
                    }
                }
            }
        }

        // ---- Restzeit ----
        Rectangle {
            anchors {
                left: parent.left
                bottom: parent.bottom
                leftMargin: root.pad
                bottomMargin: 5
            }
            visible: root.shown
            height: 2
            radius: height / 2
            width: Math.max(0, parent.width - 2 * root.pad) * root.remaining
            color: Colors.alpha(root.accent, 0.55)
            opacity: root.hovered ? 0.45 : 1
        }
    }
}
