import QtQuick
import Quickshell
import Quickshell.Wayland

// Ausschalt-/Neustart-Animation ueber der laufenden Sitzung, Aufruf ueber
// `exit-animation` (default.nix). Bleibt schwarz stehen, bis die Sitzung endet.
ShellRoot {
    id: root

    readonly property string dir: Quickshell.env("EXIT_DIR")
    readonly property int count: parseInt(Quickshell.env("EXIT_COUNT"))
    readonly property bool loop: Quickshell.env("EXIT_LOOP") === "1"
    readonly property int tick: Math.floor(clock.elapsedTime * 25)
    readonly property int frame: root.loop ? root.tick % root.count : Math.min(root.tick, root.count - 1)

    FrameAnimation {
        id: clock
        running: true
    }

    // geht das Ausschalten schief, nicht ewig vor dem Desktop stehen
    Timer {
        running: true
        interval: 30000
        onTriggered: Qt.quit()
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win

            required property var modelData

            screen: modelData
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            anchors { top: true; bottom: true; left: true; right: true }
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "exit-animation"

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.BlankCursor
            }

            Rectangle {
                anchors.fill: parent
                color: "black"
                opacity: Math.min(1, clock.elapsedTime / 0.3)
            }

            Image {
                anchors.centerIn: parent
                source: `file://${root.dir}/${root.frame}.png`
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                y: parent.height * 0.85
                text: Quickshell.env("EXIT_TEXT")
                color: "#9fcedd"
                font { family: "Rubik"; pointSize: 14 }
                // der Text geht mit dem Logo aus
                opacity: Math.min(1, clock.elapsedTime / 0.3)
                    * (root.loop ? 1 : Math.max(0, Math.min(1, (root.count - 20 - root.tick) / 8)))
            }
        }
    }
}
