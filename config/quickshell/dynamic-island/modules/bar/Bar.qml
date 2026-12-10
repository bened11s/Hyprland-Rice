pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

import "components/notch"
import "components/notifications"
import "components/stats"
import "components/settings"
import "components/statusBar"
import "components/workspaceSelector"
import "components/mediaPlayer"
import "components/leiste"
import qs.modules.launcher
import qs.modules.services.config
import qs.modules.services.hypr
import qs.modules.services.bluetooth
import qs.modules.services.media
import qs.modules.services.audio
import qs.modules.services.system
import qs.modules.services.core

import qs

// Leiste oben – enthält selbst die Pro-Monitor-Logik.
// Die `required property modelData` im Delegaten wird von `Variants`
// automatisch mit dem jeweiligen Screen befüllt.
Variants {
    model: Quickshell.screens

    PanelWindow {
        id: bar

        required property ShellScreen modelData

        Connections {
            target: BluetoothService

            function onPairingActiveChanged(): void {
                if (!BluetoothService.pairingActive || BluetoothService.pageDemand.active || Hyprland.focusedMonitor?.name !== bar.modelData.name)
                    return;
                // Notch-Layout: die Settings-Karte lebt im Steuerungs-Untermenue.
                // Erst oeffnen – das Untermenue wird erst dabei gebaut.
                if (bar.notchMode)
                    LauncherState.showMode(bar.modelData, "control");
                const target = bar.notchMode ? notch.controlView?.settings : bar.pillSettings;
                if (!target)
                    return;
                if (!bar.notchMode)
                    target.expanded = true;
                target.wifiOpen = false;
                target.audioOpen = false;
                target.bluetoothOpen = true;
            }
        }

        // Optik der Karten kommt zentral aus Appearance.qml
        readonly property real borderWidth: Appearance.borderWidth
        readonly property color borderColor: Appearance.borderColor
        // Eckenrundung aller Karten (Notch, Workspace-Selektor). Hier einmal
        // setzen – die Komponenten verlangen den Wert und rechnen selbst, wie
        // weit sie ihn ausreizen (die Notch wird flach zur Pille, der Selektor
        // deckelt auf die halbe Breite).
        readonly property real cardRadius: Appearance.radius

        readonly property real verticalMargin: 10
        readonly property real barHeight: 40

        // Solange der Launcher offen ist, zieht sich das Fenster ueber den
        // ganzen Bildschirm und faengt Klicks daneben ab – damit geht er zu,
        // wie man es erwartet. Frueher machte das ein HyprlandFocusGrab; der
        // nahm der Leiste aber JEDE Zeigereingabe (in der Trefferliste und in
        // den Karussells liess sich nichts anklicken). Ein eigenes
        // Backdrop-Fenster wiederum wurde von Hyprland zwar gemappt, aber
        // weder gezeichnet noch mit Eingaben beliefert – deshalb hier, im
        // Fenster, das beides nachweislich bekommt.
        readonly property bool catching: notch.launcherOpen || bar.settingsOpen

        // Notch-Layout (Config.appearance.layout, umschaltbar im Menue): nur
        // die Notch ist zu sehen. Die Pillen der Leiste sind dann ganz aus –
        // ihre Inhalte stehen als Untermenues in der Notch (Medien, Steuerung,
        // Benachrichtigungen, System), aufrufbar per Kuerzel, Launcher-Befehl
        // oder Blaettern.
        readonly property bool notchMode: Config.appearance.layout === "notch"
        // Leisten-Layout: durchgehende Leiste ohne Notch. Workspaces links,
        // Uhr in der Mitte, Steuerung rechts – die Notch erscheint nur noch,
        // wenn der Launcher oder ein Untermenue sie braucht.
        readonly property bool leisteMode: Config.appearance.layout === "leiste"
        // Settings-Pille (nur im Insel-Layout gebaut, sonst null)
        readonly property Item pillSettings: pills.item?.settings ?? null
        // Die aufgeklappte Steuerungs-Karte faengt Klicks daneben mit ab –
        // sonst liesse sie sich nicht wieder schliessen (im Leisten-Layout
        // deckt sie die eigene Pille zu, es gibt also keinen Knopf mehr).
        readonly property bool settingsOpen: (bar.pillSettings?.expanded ?? false)
            || (bar.pillSettings?.wifiOpen ?? false)
            || (bar.pillSettings?.bluetoothOpen ?? false)
            || (bar.pillSettings?.audioOpen ?? false)

        // Geteilte Dienste: jede Leiste (je Monitor eine) meldet ihren Wunsch
        // per DemandRequest an, der Dienst laeuft, solange irgendeine will.
        // Ein Binding je Leiste ging nicht – die Leiste des einen Monitors
        // ueberschrieb die des anderen.
        //
        // Visualiser (eigener Prozess): nur, solange etwas spielt UND jemand
        // die Pegel zeigt – Medien-Pille, eingeklappte Notch (notch.showVisualizer,
        // weicht ggf. dem Akku),
        // Uebersicht oder Medien-Untermenue.
        DemandRequest {
            demand: Cava.demand
            active: Media.playing && (bar.notchMode
                ? notch.showVisualizer || notch.wantsVisualizer
                : Config.bar.media || notch.mediaOpen)
        }

        // Systemwerte: System-Pille offen, Uebersicht oder System-Untermenue
        DemandRequest {
            demand: SystemStats.demand
            active: (pills.item?.stats.open ?? false) || notch.wantsStats || bar.leisteMode
        }

        // Abgelaufene Zeit pollen: Medien-Pille sichtbar oder Medien-Untermenue
        DemandRequest {
            demand: Media.positionDemand
            active: (pills.item?.media.visible ?? false) || notch.wantsMediaPosition
        }

        screen: bar.modelData
        WlrLayershell.namespace: "dynamic-island-bar"
        // Authentifizierung muss auch ueber echten Vollbild-Fenstern liegen.
        WlrLayershell.layer: notch.authOpen ? WlrLayer.Overlay : WlrLayer.Top
        // Tastatur holt sich die Leiste nur, wenn wirklich getippt wird:
        // Launcher-Suchfeld oder WLAN-Passwort. Exclusive statt OnDemand, weil
        // der Launcher per Tastenkuerzel aufgeht – da ist kein Klick, der ihm
        // den Fokus geben koennte.
        // Das Power-Menue bekommt ihn fuer die Pfeiltasten auch, die
        // Tastenkuerzel-Uebersicht fuer ihr Suchfeld. Exclusive
        // bindet den gesamten Wayland-Seat und blockierte so Klicks auf dem
        // anderen Monitor – deshalb geht es zu, sobald der Fokus dorthin
        // wechselt (LauncherState).
        // Die Untermenues (Medien, Steuerung, ...) ebenfalls nicht – ausser es
        // wird in der Steuerung ein WLAN-Passwort oder eine PIN getippt.
        // Seit der Tastaturbedienung halten auch die offene Steuerung und die
        // aufgeklappte Settings-Karte den Fokus: nur dann erreichen Pfeile,
        // Enter und Escape die Menues.
        WlrLayershell.keyboardFocus: notch.authOpen
                                     || notch.appsOpen || notch.wallpaperOpen || notch.themeOpen || notch.powerOpen
                                     || notch.keysOpen || notch.clipboardOpen || notch.pluginViewOpen
                                     || notch.controlOpen
                                     || notch.controlTyping
                                     || (bar.pillSettings?.expanded ?? false)
                                     || (bar.pillSettings?.typingPassword ?? false)
                                     || (bar.pillSettings?.typingPin ?? false)
                                     ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        anchors {
            top: true
            left: true
            right: true
        }

        // Die Layer-Surface bleibt immer gleich hoch. Ein Resize von Kartenhoehe
        // auf Bildschirmhoehe beim Launcher-Start liess den Compositor die
        // gesamte Leiste kurz neu skalieren. Die Maske macht den transparenten
        // Rest weiterhin klick-durchlaessig; reserviert werden nur 40 px.
        implicitHeight: bar.modelData.height
        exclusionMode: ExclusionMode.Normal
        exclusiveZone: bar.barHeight
        color: "transparent"

        mask: Region {
            Region {
                width: bar.width
                // Beim Fangen gilt das ganze Fenster als Eingabeflaeche
                // Leisten-Layout: die Notch ist nur sichtbar, wenn Launcher
                // oder Datums-Karte offen sind – dann muss die Maske das
                // ganze Fenster freigeben, sonst bleibt die Karte
                // ungezeichnet (die Regionen unterhalb greifen fuer sie nicht).
                height: bar.catching || (bar.leisteMode && notch.open) ? bar.height : bar.barHeight
            }
            Region {
                item: notch
            }
            // Ohne die eigene Region kaemen Klicks in der ausgeklappten
            // Medien-Karte nicht an – die Maske ist die Eingabeflaeche.
            Region {
                item: pills.item?.media ?? null
            }
            Region {
                item: bar.pillSettings   // aufgeklappte Settings-Karte klickbar halten
            }
            Region {
                item: bar.pillSettings?.sleepMenu ?? null   // No-Sleep-Dropdown, solange offen
            }
            Region {
                item: bar.pillSettings?.vpnMenu ?? null     // VPN-Anbieter-Dropdown
            }
            Region {
                item: bar.pillSettings?.powerMenu ?? null   // Energieprofil-Dropdown
            }
            Region {
                item: pills.item?.notifications ?? null   // aufgeklappte Benachrichtigungs-Karte
            }
            Region {
                item: toast.visible ? toast : null        // Benachrichtigungs-Toast unter der Notch
            }
            Region {
                item: pills.item?.stats ?? null           // aufgeklappte System-Karte
            }
        }

        // Die Fangflaeche. Zuerst deklariert, damit sie unter allem liegt:
        // Klicks auf Notch, Karten und Leiste gehoeren denen.
        MouseArea {
            anchors.fill: parent
            enabled: bar.catching
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            onPressed: {
                // Klick daneben schliesst die Steuerungs-Karte
                if (bar.pillSettings)
                    bar.pillSettings.expanded = false;
                LauncherState.close();
            }
        }

        Item {
            id: row

            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
            }
            height: bar.barHeight


            // Alle Pillen ausser der Notch leben in diesem Wrapper – so bleiben
            // sie Geschwister und ihre Anker untereinander (stats -> workspaces,
            // notifications -> media) haengen an einer Stelle.
            Loader {
                id: pills

                anchors.fill: parent
                // Im Notch-Layout gibt es nur die Notch; die Inhalte der
                // Pillen stehen dort als Untermenues. Dann werden die Pillen
                // gar nicht erst gebaut – frueher lebten sie unsichtbar mit
                // (je Monitor eine komplette Settings-Karte samt Pollern,
                // Medien-Karte mit Visualiser-Ring, Tray-Menue, ...).
                active: !bar.notchMode

                sourceComponent: Item {
                    // Fuer Maske, Tastaturfokus und Dienst-Anforderungen der Leiste
                    readonly property alias settings: settings
                    readonly property alias media: media
                    readonly property alias stats: stats
                    readonly property alias notifications: notifications

                    /* Workspace Selektor */
                    WorkspaceSelector {
                        id: workspaces
                        visible: Config.bar.workspaces
                        style: bar.leisteMode ? Config.bar.workspaceStyle : "punkte"
                        anchors.leftMargin: HyprGaps.left
                        verticalMargin: bar.verticalMargin
                        borderWidth: bar.borderWidth
                        borderColor: bar.borderColor
                        cardRadius: bar.cardRadius
                    }


                    /* System-Pille – haengt rechts am Selektor und wandert mit, wenn
                       der breiter wird (Special-Workspaces). Anker deshalb hier und
                       nicht in der Komponente. */
                    StatsPill {
                        id: stats
                        // Im Leisten-Layout zeigt BarStats dieselben Werte
                        // plakativ nebeneinander; die Kreis-Pille bleibt aus.
                        visible: Config.bar.stats && !bar.leisteMode
                        // Ohne Workspace-Punkte rueckt sie an den linken Rand
                        anchors {
                            left: Config.bar.workspaces ? workspaces.right : parent.left
                            leftMargin: Config.bar.workspaces ? 10 : HyprGaps.left
                        }
                        verticalMargin: bar.verticalMargin
                        borderWidth: bar.borderWidth
                        borderColor: bar.borderColor
                        cardRadius: bar.cardRadius
                    }

                    /* Systemwerte im Leisten-Layout (CPU, Platte, RAM) */
                    BarStats {
                        id: barStats
                        // Gehoert zum Leisten-Layout dazu (wie die Uhr) – die
                        // Messung laeuft nur, solange die Leiste sichtbar ist.
                        visible: bar.leisteMode
                        anchors {
                            left: Config.bar.workspaces ? workspaces.right : parent.left
                            leftMargin: Config.bar.workspaces ? 10 : HyprGaps.left
                        }
                        verticalMargin: bar.verticalMargin
                        borderWidth: bar.borderWidth
                        borderColor: bar.borderColor
                        cardRadius: bar.cardRadius
                        // Die volle Auswertung steht auf der System-Seite
                        onClicked: LauncherState.showMode(bar.modelData, "system")
                    }

                    /* Uhr und Datum in der Mitte (Leisten-Layout) */
                    BarClock {
                        id: barClock
                        visible: bar.leisteMode && Config.bar.clock
                        anchors.horizontalCenter: parent.horizontalCenter
                        verticalMargin: bar.verticalMargin
                        borderWidth: bar.borderWidth
                        borderColor: bar.borderColor
                        cardRadius: bar.cardRadius
                        // Klick holt die Datums-Karte der Notch hervor
                        onClicked: notch.expanded = true
                    }


                    /* Systemtray – im Insel-Layout links der Notch, im
                       Leisten-Layout rechts der mittleren Uhr */
                    StatusBar {
                        id: statusBar
                        visible: Config.bar.tray
                        anchors {
                            right: bar.leisteMode ? undefined : parent.horizontalCenter
                            rightMargin: bar.leisteMode ? 0 : notch.width / 2 + 15
                            left: bar.leisteMode ? (Config.bar.clock ? barClock.right : parent.horizontalCenter) : undefined
                            leftMargin: bar.leisteMode && Config.bar.clock ? 10 : 0
                        }
                        verticalMargin: bar.verticalMargin
                        borderWidth: bar.borderWidth
                    }

                    Settings {
                        id: settings
                        visible: Config.bar.settings
                        // Im Leisten-Layout sitzt die Pille am rechten Rand und
                        // waechst nach LINKS auf (alignRight), damit die Karte
                        // nicht aus dem Bildschirm laeuft.
                        alignRight: bar.leisteMode
                        anchors {
                            left: bar.leisteMode ? undefined : parent.horizontalCenter
                            leftMargin: bar.leisteMode ? 0 : notch.width / 2 + 15
                            right: bar.leisteMode ? parent.right : undefined
                            rightMargin: bar.leisteMode ? HyprGaps.right : 0
                        }
                        verticalMargin: bar.verticalMargin
                        borderWidth: bar.borderWidth
                        cardRadius: bar.cardRadius
                    }

                    KdeConnectPill {
                        id: connectPill
                        visible: bar.leisteMode && connectPill.svc !== null
                                 && (connectPill.svc.showBadge ?? true)
                        anchors {
                            right: bar.leisteMode && Config.bar.settings ? settings.left : parent.right
                            rightMargin: bar.leisteMode && Config.bar.settings ? 10 : HyprGaps.right
                        }
                        verticalMargin: bar.verticalMargin
                        borderWidth: bar.borderWidth
                        borderColor: bar.borderColor
                        cardRadius: bar.cardRadius
                    }

                    MediaPlayer {
                        id: media
                        visible: Config.bar.media
                        // Im Leisten-Layout links von der Steuerung, sonst
                        // wie bisher am rechten Rand
                        anchors.right: bar.leisteMode && connectPill.visible ? connectPill.left
                                     : bar.leisteMode && Config.bar.settings ? settings.left : parent.right
                        anchors.rightMargin: bar.leisteMode
                                              && (connectPill.visible || Config.bar.settings) ? 10 : HyprGaps.right
                        verticalMargin: bar.verticalMargin    // Gesamt-Rand oben+unten; durchs Zentrieren je 10
                        borderWidth: bar.borderWidth   // `this` gibt es in QML-Bindings nicht
                        borderColor: bar.borderColor   // Quelle: eine Ebene weiter oben definiert
                        cardRadius: bar.cardRadius     // dito - teilt sich den Wert mit Notch und Selektor
                    }


                    /* Benachrichtigungen – haengen links an der Medien-Karte und
                       wachsen in die freie Luecke daneben hinein. Die Anker stehen
                       hier und nicht in der Komponente, damit sie der Medien-Karte
                       folgen, wenn die ihre Breite aendert. */
                    NotificationPill {
                        id: notifications
                        visible: Config.bar.notifications
                        // Ohne Medien-Karte rueckt sie vor die Settings-Karte
                        // (Leiste) bzw. an den rechten Rand (Insel)
                        readonly property bool leftNeighbour: bar.leisteMode
                            ? Config.bar.media || connectPill.visible || Config.bar.settings
                            : Config.bar.media
                        anchors {
                            right: Config.bar.media ? media.left
                                 : bar.leisteMode && connectPill.visible ? connectPill.left
                                 : bar.leisteMode && Config.bar.settings ? settings.left : parent.right
                            rightMargin: notifications.leftNeighbour ? 10 : HyprGaps.right
                        }
                        verticalMargin: bar.verticalMargin
                        borderWidth: bar.borderWidth
                        borderColor: bar.borderColor
                        cardRadius: bar.cardRadius
                    }
                }
            }


            Notch {
                id: notch
                // Leisten-Layout: die Notch erscheint nur, wenn Launcher,
                // Untermenue oder Datums-Karte sie brauchen – sonst traegt
                // die Leiste selbst Uhr, Tray und Steuerung.
                visible: !bar.leisteMode || notch.launcherOpen || notch.authOpen || notch.expanded
                verticalMargin: bar.verticalMargin    // Gesamt-Rand oben+unten; durchs Zentrieren je 10
                borderWidth: bar.borderWidth   // `this` gibt es in QML-Bindings nicht
                borderColor: bar.borderColor   // Quelle: eine Ebene weiter oben definiert
                cardRadius: bar.cardRadius     // dito – teilt sich den Wert mit dem Selektor
                hostScreen: bar.modelData      // der Bildschirm dieser Leiste
            }

            /* Neue Nachricht im Notch-Layout: die Karte waechst unter der
               Notch heraus. Dort gibt es keine Benachrichtigungs-Pille – ohne
               sie waere der Toast unsichtbar (frueher sprang mako ein). */
            NotchToast {
                id: toast

                anchors.horizontalCenter: parent.horizontalCenter
                y: notch.y + notch.height + 8
                // Beim Aufklappen (Hover, Untermenue, Launcher) Platz machen
                // und nur auf dem Monitor, auf dem man gerade arbeitet
                allowed: bar.notchMode && !notch.open
                         && Hyprland.focusedMonitor?.name === bar.modelData.name
            }

            // Beide Nachbarn hängen an der Bildschirmmitte plus der halben
            // *aktuellen* Notch-Breite: klappt die Notch auf, weichen sie
            // animiert zur Seite, statt unter der Karte zu verschwinden.
        }
    }
}
