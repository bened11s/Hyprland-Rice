import QtQuick

import qs.modules.settings.system

// Loeschen-Knopf: der erste Klick fragt nach, der zweite tut es
TextButton {
    id: button

    required property string text
    required property string question
    property bool asking: false
    signal confirmed()

    label: button.asking ? button.question : button.text
    danger: true
    onClicked: {
        if (button.asking)
            button.confirmed();
        button.asking = !button.asking;
    }

    Timer {
        interval: 4000
        running: button.asking
        onTriggered: button.asking = false
    }
}
