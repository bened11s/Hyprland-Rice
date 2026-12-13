//@ pragma UseQApplication
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland

// Login-Screen: ein Fenster je Monitor, der Stil (streifen/ oder ein eigener
// aus /var/lib/login-screen/screens) laeuft nur auf dem Anmelde-Monitor.
// LOGIN_DEMO=1: Vorschau im Fenster, ohne greetd.
ShellRoot {
    id: root

    Backend {
        id: backend
    }

    readonly property var primary: Quickshell.screens.find(s => s.name === backend.config.monitor)
        ?? Quickshell.screens.find(s => s.name === Quickshell.env("LOGIN_MONITOR")) ?? Quickshell.screens[0] ?? null

    // Die Maus startet auf dem Monitor mit dem Passwortfeld
    function parkMouse(): void {
        const s = root.primary;
        if (s && !backend.demo)
            Quickshell.execDetached(["swaymsg", `seat - cursor set ${Math.round(s.x + s.width / 2)} ${Math.round(s.y + s.height / 2)}`]);
    }

    onPrimaryChanged: parkMouse()

    component Style: Loader {
        id: loader

        readonly property url builtin: Qt.resolvedUrl("streifen/Login.qml")
        property bool fallback: false
        // F1 gilt fuer den gerade eingestellten Stil
        readonly property string wanted: backend.config.style
        // `login-screen preview <ordner>`
        readonly property string file: backend.demo ? Quickshell.env("LOGIN_FILE") ?? "" : ""
        readonly property url target: file !== "" && !loader.fallback ? "file://" + file : loader.fallback || !/^[a-z0-9_-]+$/.test(loader.wanted) || loader.wanted === "streifen"
            ? loader.builtin : "file://" + backend.screenDir + "/" + loader.wanted + "/Login.qml"

        anchors.fill: parent
        focus: true
        onWantedChanged: fallback = false
        onTargetChanged: setSource(target, { login: backend })
        Component.onCompleted: setSource(target, { login: backend })
        // Kaputter eigener Stil: zurueck auf den eingebauten
        onStatusChanged: if (status === Loader.Error) Qt.callLater(() => loader.fallback = true)
        onLoaded: item.forceActiveFocus()

        Shortcut {
            sequence: "F1"
            onActivated: loader.fallback = !loader.fallback
        }
    }

    Variants {
        // erst mit den Nutzern oeffnen, sonst ist das erste Bild schwarz
        model: backend.demo || backend.users.length === 0 ? [] : Quickshell.screens

        PanelWindow {
            id: win

            required property var modelData
            readonly property bool main: modelData === root.primary

            screen: modelData
            color: "black"
            exclusionMode: ExclusionMode.Ignore
            anchors { top: true; bottom: true; left: true; right: true }
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "login-screen"
            WlrLayershell.keyboardFocus: main ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            Loader {
                anchors.fill: parent
                focus: true
                sourceComponent: win.main ? style : backend.config.others === "wallpaper" ? wall : null
            }

            Component {
                id: style

                Style {}
            }

            Component {
                id: wall

                Item {
                    Repeater {
                        model: backend.users

                        Image {
                            required property var modelData
                            required property int index

                            anchors.fill: parent
                            source: modelData.wallpaper
                            onStatusChanged: if (status === Image.Error) source = backend.fallback
                            sourceSize: Qt.size(width, height)
                            fillMode: Image.PreserveAspectCrop
                            opacity: index === backend.index ? 1 : 0

                            Behavior on opacity { NumberAnimation { duration: 600; easing.type: Easing.InOutCubic } }
                        }
                    }
                }
            }
        }
    }

    // Vorladen waehrend der Startanimation (default.nix): einmal zeichnen, fertig
    Timer {
        running: Quickshell.env("LOGIN_WARM") === "1"
        interval: 600
        onTriggered: Qt.quit()
    }

    Loader {
        active: backend.demo

        sourceComponent: FloatingWindow {
            title: "login-screen"
            implicitWidth: 1280
            implicitHeight: 720
            color: "black"
            onVisibleChanged: if (!visible) Qt.quit()

            Style {}
        }
    }
}
