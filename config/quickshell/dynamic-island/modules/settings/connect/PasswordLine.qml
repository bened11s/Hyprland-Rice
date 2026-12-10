pragma ComponentBehavior: Bound
import QtQuick

import qs
import qs.modules.settings.account
import qs.modules.settings.system

// WLAN-Passwort eingeben und verbinden
Item {
    id: line

    property string placeholder: I18n.tr("Passwort")
    property bool autoFocus: false
    signal submitted(password: string)
    signal escaped()

    function submit(): void {
        const password = field.text;
        if (password === "")
            return;
        // Zuerst leeren: submitted kann die Zeile zuklappen und damit abbauen
        field.clear();
        line.submitted(password);
    }

    width: parent?.width ?? 200
    height: 46

    Component.onCompleted: if (line.autoFocus) Qt.callLater(field.focusInput)

    AccountField {
        id: field

        anchors {
            left: parent.left
            leftMargin: 14
            right: button.left
            rightMargin: 8
            verticalCenter: parent.verticalCenter
        }
        password: true
        placeholder: line.placeholder
        onAccepted: line.submit()
        onEscaped: line.escaped()
    }

    TextButton {
        id: button

        anchors {
            right: parent.right
            rightMargin: 14
            verticalCenter: parent.verticalCenter
        }
        label: I18n.tr("Verbinden")
        filled: true
        enabled: field.text !== ""
        onClicked: line.submit()
    }
}
