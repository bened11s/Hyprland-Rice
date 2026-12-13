pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts

// Stil "Streifen": je Nutzer ein schraeger Streifen mit seinem Wallpaper, der
// gewaehlte ist gross und traegt Uhr und Passwortfeld. Nach dem Anmelden
// fuellt er den ganzen Bildschirm.
// Zugleich die Vorlage fuer eigene Stile (README.md).
FocusScope {
    id: view

    required property var login

    readonly property var cfg: login.config
    readonly property bool leaving: login.phase === "success"
    readonly property color accent: cfg.accent ? (login.user?.accent ?? "#9fcedd") : "#ffffff"
    // k: Bildmasse (Entwurf 720 hoch), u: Bedienelemente (dazu der Groessenregler)
    readonly property real k: height / 720
    readonly property real u: k * 0.8 * cfg.size / 100
    readonly property real slant: Math.tan(6 * Math.PI / 180)
    readonly property real overhang: slant * height / 2 + 22 * k
    readonly property string fontName: "Rubik"

    function shear(dir: int): matrix4x4 {
        return Qt.matrix4x4(1, dir * slant, 0, -dir * slant * height / 2, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1);
    }

    Rectangle {
        anchors.fill: parent
        color: "black"
    }

    Row {
        id: row

        x: -view.overhang
        width: view.width + 2 * view.overhang
        height: view.height
        spacing: view.leaving ? 0 : 6 * view.k

        Behavior on spacing { NumberAnimation { duration: 600; easing.type: Easing.OutCubic } }

        readonly property real total: {
            let t = 0;
            for (let i = 0; i < rep.count; i++)
                t += rep.itemAt(i)?.weight ?? 1;
            return Math.max(t, 0.01);
        }

        Repeater {
            id: rep

            model: view.login.users

            Item {
                id: strip

                required property var modelData
                required property int index
                readonly property bool current: index === view.login.index
                property real weight: current ? 5 : view.leaving ? 0 : 1

                width: Math.max(0, (row.width - row.spacing * (rep.count - 1)) * weight / row.total)
                height: row.height
                clip: true
                transform: Matrix4x4 { matrix: view.shear(-1) }

                Behavior on weight {
                    NumberAnimation { duration: 600; easing.type: view.leaving ? Easing.OutCubic : Easing.OutBack; easing.overshoot: 0.9 }
                }

                Item {
                    id: picture

                    x: (strip.width - width) / 2
                    width: view.width + 2 * view.overhang
                    height: view.height
                    transform: Matrix4x4 { matrix: view.shear(1) }

                    // bis das Wallpaper geladen ist
                    Rectangle {
                        anchors.fill: parent
                        visible: image.status !== Image.Ready
                        color: Qt.darker(strip.modelData.accent, 3.2)
                    }

                    Image {
                        id: image

                        anchors.fill: parent
                        source: strip.modelData.wallpaper
                        onStatusChanged: if (status === Image.Error) source = view.login.fallback
                        sourceSize: Qt.size(width, height)
                        fillMode: Image.PreserveAspectCrop
                        visible: view.cfg.blur === 0
                    }

                    MultiEffect {
                        anchors.fill: parent
                        visible: view.cfg.blur > 0 && image.status === Image.Ready
                        source: image
                        blurEnabled: true
                        blurMax: 64
                        blur: view.cfg.blur / 100
                    }

                    Rectangle {
                        anchors.fill: parent
                        color: "black"
                        opacity: strip.current ? view.cfg.dim / 100 : 0.5

                        Behavior on opacity { NumberAnimation { duration: 600 } }
                    }

                    Rectangle {
                        anchors.fill: parent
                        opacity: strip.current && !view.leaving ? 1 : 0
                        gradient: Gradient {
                            GradientStop { position: 0; color: "#59000000" }
                            GradientStop { position: 0.3; color: "#00000000" }
                            GradientStop { position: 0.5; color: "#00000000" }
                            GradientStop { position: 1; color: "#bf000000" }
                        }

                        Behavior on opacity { NumberAnimation { duration: 600 } }
                    }
                }

                Item {
                    id: tag

                    // sichtbare Breite des Streifens auf Hoehe des Namens
                    readonly property real lean: view.slant * view.height * 0.4
                    readonly property real from: Math.max(-lean, -row.x - strip.x)
                    readonly property real to: Math.min(strip.width - lean, view.width - row.x - strip.x)

                    anchors.fill: parent
                    transform: Matrix4x4 { matrix: view.shear(1) }

                    Text {
                        x: (tag.from + tag.to - height) / 2
                        y: view.height - 48 * view.k
                        transformOrigin: Item.TopLeft
                        rotation: -90
                        visible: opacity > 0
                        opacity: strip.current || view.leaving ? 0 : 1
                        text: strip.modelData.label
                        color: "white"
                        font { family: view.fontName; pixelSize: 22 * view.u; weight: Font.DemiBold }
                        style: Text.Raised
                        styleColor: "#99000000"

                        Behavior on opacity { NumberAnimation { duration: 250 } }
                    }
                }

                // Der Zuschnitt selbst ist nicht geglaettet, diese Kanten schon
                Repeater {
                    model: 2

                    Rectangle {
                        required property int index

                        x: index === 0 ? -1.5 : strip.width - 1.5
                        width: 3
                        height: strip.height
                        color: "black"
                        antialiasing: true
                        visible: !view.leaving
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: !strip.current
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: view.login.select(strip.index)
                }
            }
        }
    }

    // ---- Uhr und Anmeldung, wandern mit dem gewaehlten Streifen ----
    Item {
        id: front

        x: row.x + (rep.count > 0 ? rep.itemAt(view.login.index)?.x ?? 0 : 0)
        height: view.height
        opacity: view.leaving ? 0 : 1

        Behavior on opacity { NumberAnimation { duration: 250 } }

        NumberAnimation {
            id: appear
            target: front
            property: "opacity"
            from: 0
            to: 1
            duration: 500
            easing.type: Easing.InCubic
        }

        Column {
            x: view.overhang + 60 * view.k + view.slant * view.height / 4
            y: 36 * view.k
            spacing: 4 * view.u

            Text {
                visible: view.cfg.clock
                text: Qt.formatTime(view.login.now, "HH:mm")
                color: "white"
                font { family: view.fontName; pixelSize: 84 * view.u; weight: Font.Black; letterSpacing: -2 * view.u; features: ({ "tnum": 1 }) }
            }

            Text {
                visible: view.cfg.date
                text: view.login.now.toLocaleDateString(Qt.locale("de_DE"), "dddd, d. MMMM")
                color: "white"
                font { family: view.fontName; pixelSize: 19 * view.u; weight: Font.Medium }
            }
        }

        Column {
            id: form

            x: view.overhang + 50 * view.k
            y: view.height - height - 48 * view.k
            spacing: 10 * view.u

            Text {
                text: view.login.user?.label ?? ""
                color: "white"
                font { family: view.fontName; pixelSize: 38 * view.u; weight: Font.DemiBold }
            }

            Rectangle {
                id: field

                width: 270 * view.u
                height: 40 * view.u
                radius: height / 2
                color: "#99000000"
                border.width: Math.max(1, view.u)
                border.color: view.login.phase === "failed" ? "#fa746f" : Qt.alpha("white", 0.28)
                opacity: view.login.phase === "checking" ? 0.6 : 1

                Behavior on opacity { NumberAnimation { duration: 150 } }

                transform: Translate { id: shift }

                SequentialAnimation {
                    id: shake

                    NumberAnimation { target: shift; property: "x"; to: -12 * view.u; duration: 55 }
                    NumberAnimation { target: shift; property: "x"; to: 9 * view.u; duration: 80 }
                    NumberAnimation { target: shift; property: "x"; to: -5 * view.u; duration: 70 }
                    NumberAnimation { target: shift; property: "x"; to: 0; duration: 70 }
                }

                TextInput {
                    id: input

                    anchors { fill: parent; leftMargin: 18 * view.u; rightMargin: 44 * view.u }
                    verticalAlignment: TextInput.AlignVCenter
                    focus: true
                    clip: true
                    echoMode: TextInput.Password
                    passwordCharacter: "•"
                    readOnly: view.login.busy
                    color: "white"
                    selectionColor: view.accent
                    font { family: view.fontName; pixelSize: 17 * view.u; weight: Font.Medium; letterSpacing: text === "" ? 0 : 2 * view.u }
                    Accessible.name: "Passwort"

                    onAccepted: view.login.submit(text)
                    Keys.onTabPressed: view.login.select(view.login.index + 1)
                    Keys.onBacktabPressed: view.login.select(view.login.index - 1)
                    Keys.onUpPressed: menu.show()
                    Keys.onDownPressed: menu.show()
                    Keys.onEscapePressed: text = ""
                    Keys.onPressed: event => {
                        if (text !== "" || (event.key !== Qt.Key_Left && event.key !== Qt.Key_Right))
                            return;
                        view.login.select(view.login.index + (event.key === Qt.Key_Right ? 1 : -1));
                        event.accepted = true;
                    }

                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        visible: input.text === ""
                        text: "Passwort"
                        color: "#b3ffffff"
                        font { family: view.fontName; pixelSize: 15 * view.u }
                    }
                }

                Rectangle {
                    anchors { right: parent.right; rightMargin: 4 * view.u; verticalCenter: parent.verticalCenter }
                    width: 32 * view.u
                    height: width
                    radius: width / 2
                    color: view.accent

                    Text {
                        anchors.centerIn: parent
                        text: "arrow_forward"
                        color: "#0a0f10"
                        font { family: "Material Symbols Outlined"; pixelSize: 19 * view.u; weight: Font.DemiBold }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: input.accepted()
                    }
                }
            }

            Text {
                // feste Groesse: eine leere Zeile liesse die Spalte zusammenruecken
                width: field.width
                height: 20 * view.u
                text: view.login.message
                color: view.login.phase === "failed" ? "#ff9993" : "white"
                font { family: view.fontName; pixelSize: 14 * view.u; weight: Font.Medium }
            }
        }
    }

    Connections {
        target: view.login

        function onIndexChanged(): void {
            input.text = "";
            appear.restart();
        }

        function onFailuresChanged(): void {
            input.text = "";
            shake.restart();
        }

        function onPhaseChanged(): void {
            menu.open = false;
            if (view.login.phase === "idle")
                input.text = "";
            input.forceActiveFocus();
        }
    }

    // ---- oben rechts ----
    // Klicks knapp neben den Knoepfen wechselten sonst den Nutzer (Streifen darunter)
    MouseArea {
        anchors { right: parent.right; top: parent.top }
        width: tools.width + 24 * view.k + 40 * view.u
        height: tools.y + tools.height + 12 * view.u
    }

    // offene Sitzungsliste: ein Klick daneben schliesst nur sie
    MouseArea {
        anchors.fill: parent
        visible: menu.open
        onClicked: menu.close()
    }

    Row {
        id: tools

        anchors { right: parent.right; top: parent.top; rightMargin: 24 * view.k; topMargin: 20 * view.k }
        spacing: 6 * view.u
        opacity: view.leaving ? 0 : 1

        Behavior on opacity { NumberAnimation { duration: 250 } }

        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "black"
            shadowBlur: 0.5
        }

        Row {
            id: picker

            readonly property bool several: view.login.sessions.length > 1
            readonly property color tint: several && (word.hovered || arrow.hovered || menu.open) ? view.accent : "white"

            visible: view.cfg.session && view.login.sessions.length > 0

            Control {
                id: word

                rightPadding: picker.several ? 0 : leftPadding
                color: picker.tint
                text: view.login.sessions[view.login.sessionIndex]?.name ?? ""
                onClicked: menu.open ? menu.close() : menu.show()
            }

            Control {
                id: arrow

                visible: picker.several
                icon: true
                leftPadding: 2 * view.u
                color: picker.tint
                font.pixelSize: 16 * view.u
                text: menu.open ? "expand_less" : "expand_more"
                Accessible.name: "Sitzung wählen"
                onClicked: menu.open ? menu.close() : menu.show()
            }
        }

        Control {
            visible: view.cfg.power
            icon: true
            text: "restart_alt"
            Accessible.name: "Neu starten"
            onClicked: view.login.reboot()
        }

        Control {
            visible: view.cfg.power
            icon: true
            text: "power_settings_new"
            Accessible.name: "Herunterfahren"
            onClicked: view.login.poweroff()
        }
    }

    // Sitzungsliste; nicht in der Row, deren Schatten-Ebene schnitte sie ab
    Rectangle {
        id: menu

        property bool open: false
        // per Maus oder Tastatur markiert, gewaehlt ist login.sessionIndex
        property int choice: 0

        function show(): void {
            if (!picker.visible || !picker.several || view.login.busy)
                return;
            choice = view.login.sessionIndex;
            open = true;
            forceActiveFocus();
        }

        function close(): void {
            open = false;
            input.forceActiveFocus();
        }

        function pick(i: int): void {
            view.login.sessionIndex = i;
            close();
        }

        x: tools.x + picker.x + picker.width - width
        y: tools.y + tools.height + 2 * view.u
        width: list.width + 8 * view.u
        height: list.height + 8 * view.u
        radius: 12 * view.u
        color: "#e6080a0e"
        visible: open || opacity > 0
        opacity: open ? 1 : 0

        Behavior on opacity { NumberAnimation { duration: 120 } }

        Keys.onPressed: event => {
            // nichts durchlassen: Tab und Pfeile wechseln im Passwortfeld den Nutzer
            event.accepted = true;
            const n = view.login.sessions.length;
            switch (event.key) {
            case Qt.Key_Down:
            case Qt.Key_Tab:
                choice = (choice + 1) % n;
                break;
            case Qt.Key_Up:
            case Qt.Key_Backtab:
                choice = (choice + n - 1) % n;
                break;
            case Qt.Key_Return:
            case Qt.Key_Enter:
            case Qt.Key_Space:
                pick(choice);
                break;
            case Qt.Key_Escape:
                close();
            }
        }

        ColumnLayout {
            id: list

            x: 4 * view.u
            y: 4 * view.u
            spacing: 0

            Repeater {
                model: view.login.sessions

                Rectangle {
                    id: entry

                    required property var modelData
                    required property int index
                    readonly property bool current: index === view.login.sessionIndex

                    Layout.fillWidth: true
                    implicitWidth: label.x + label.width + 13 * view.u
                    implicitHeight: 32 * view.u
                    radius: 9 * view.u
                    color: index === menu.choice ? "#26ffffff" : "transparent"

                    Text {
                        x: 8 * view.u
                        anchors.verticalCenter: parent.verticalCenter
                        visible: entry.current
                        text: "check"
                        color: view.accent
                        font { family: "Material Symbols Outlined"; pixelSize: 16 * view.u; weight: Font.DemiBold }
                    }

                    Text {
                        id: label

                        x: 30 * view.u
                        anchors.verticalCenter: parent.verticalCenter
                        text: entry.modelData.name
                        color: entry.current ? view.accent : "white"
                        font { family: view.fontName; pixelSize: 15 * view.u; weight: Font.Medium }
                        Accessible.role: Accessible.MenuItem
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: menu.choice = entry.index
                        onClicked: menu.pick(entry.index)
                    }
                }
            }
        }
    }

    component Control: Text {
        id: control

        property bool icon: false
        readonly property alias hovered: area.containsMouse
        signal clicked

        height: 32 * view.u
        leftPadding: 6 * view.u
        rightPadding: 6 * view.u
        verticalAlignment: Text.AlignVCenter
        color: area.containsMouse ? view.accent : "white"
        font { family: icon ? "Material Symbols Outlined" : view.fontName; pixelSize: (icon ? 20 : 15) * view.u; weight: Font.Medium }
        Accessible.role: Accessible.Button

        MouseArea {
            id: area

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: control.clicked()
        }
    }
}
