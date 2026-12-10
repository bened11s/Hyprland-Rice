pragma ComponentBehavior: Bound
import QtQuick

import qs
import qs.modules.services.config
import qs.modules.services.user
import qs.modules.widgets
import qs.modules.settings.system
import qs.modules.settings.account

// Unterseite "Nutzer hinzufügen" (Config.meta editor "useradd").
Column {
    id: editor

    spacing: 20
    bottomPadding: 4

    property bool admin: false
    property bool rice: true

    // Vorschlag aus dem Anzeigenamen, bis jemand den Benutzernamen selbst tippt
    property string suggested: ""

    readonly property string login: loginField.text
    readonly property bool loginTaken: Accounts.list.some(u => u.user === editor.login)
    readonly property bool loginBad: editor.login !== "" && !/^[a-z][a-z0-9_-]{0,30}$/.test(editor.login)
    readonly property bool pwMismatch: repeatPw.text !== "" && pw.text !== repeatPw.text
    readonly property bool valid: nameField.text.trim() !== "" && editor.login !== "" && !editor.loginTaken && !editor.loginBad
                                  && pw.text !== "" && pw.text === repeatPw.text
    readonly property bool working: Accounts.busy === "user-add"

    function slug(name: string): string {
        return name.toLowerCase().replace(/ä/g, "ae").replace(/ö/g, "oe").replace(/ü/g, "ue").replace(/ß/g, "ss")
            .replace(/[^a-z0-9_-]/g, "").replace(/^[^a-z]+/, "").slice(0, 31);
    }

    function submit(): void {
        if (editor.valid && Accounts.busy === "")
            Accounts.add(editor.login, nameField.text.trim(), editor.admin, editor.rice, pw.text);
    }

    Connections {
        target: Accounts

        function onBusyChanged(): void {
            if (Accounts.busy === "" && Accounts.lastDone === "user-add" && Accounts.lastError === "")
                SettingsState.openPage("users", {});
        }
    }

    Component.onCompleted: Accounts.lastDone = ""

    SectionCard {
        width: parent.width

        FieldRow {
            label: I18n.tr("Anzeigename")

            AccountField {
                id: nameField

                width: 200
                onTextChanged: {
                    if (loginField.text === editor.suggested)
                        editor.suggested = editor.slug(nameField.text);
                }
            }
        }

        FieldRow {
            last: true
            label: I18n.tr("Benutzername")
            desc: editor.loginTaken ? I18n.tr("Gibt es schon")
                : editor.loginBad ? I18n.tr("Nur a–z, 0–9, - und _")
                : I18n.tr("Lässt sich später nicht ändern")
            descColor: editor.loginTaken || editor.loginBad ? Colors.error : Colors.fgSurfaceVariant

            AccountField {
                id: loginField

                width: 200
                value: editor.suggested
            }
        }
    }

    SectionCard {
        width: parent.width
        title: I18n.tr("Passwort")

        Column {
            width: parent.width
            padding: 16
            spacing: 8

            PasswordField {
                id: pw

                width: parent.width - 32
                checking: editor.working
                onAccepted: repeatPw.forceActiveFocus()
            }

            PasswordField {
                id: repeatPw

                width: parent.width - 32
                placeholder: I18n.tr("Wiederholen")
                error: editor.pwMismatch
                checking: editor.working
                onAccepted: editor.valid ? editor.submit() : repeatPw.shake()
            }

            Text {
                visible: editor.pwMismatch
                leftPadding: 4
                text: I18n.tr("Stimmt nicht überein")
                color: Colors.error
                font.family: Config.font
                font.pixelSize: 11
            }
        }
    }

    SectionCard {
        width: parent.width

        FieldRow {
            label: I18n.tr("Administrator")
            desc: I18n.tr("Darf das System und andere Konten ändern")

            SettingsSwitch {
                checked: editor.admin
                onToggled: editor.admin = !editor.admin
            }
        }

        FieldRow {
            last: true
            label: I18n.tr("Dynamic Island einrichten")
            desc: I18n.tr("Sonst startet ein leeres Hyprland")

            SettingsSwitch {
                checked: editor.rice
                onToggled: editor.rice = !editor.rice
            }
        }
    }

    Item {
        width: parent.width
        height: 30

        Text {
            anchors {
                left: parent.left
                leftMargin: 4
                right: buttons.left
                rightMargin: 12
                verticalCenter: parent.verticalCenter
            }
            text: editor.working ? I18n.tr("Warte auf Bestätigung …") : Accounts.lastError
            color: editor.working ? Colors.fgSurfaceVariant : Colors.error
            font.family: Config.font
            font.pixelSize: 11
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }

        Row {
            id: buttons

            anchors.right: parent.right
            spacing: 8

            TextButton {
                label: I18n.tr("Abbrechen")
                enabled: !editor.working
                onClicked: SettingsState.openPage("users", {})
            }

            TextButton {
                filled: true
                label: I18n.tr("Anlegen")
                enabled: editor.valid && Accounts.busy === ""
                onClicked: editor.submit()
            }
        }
    }
}
