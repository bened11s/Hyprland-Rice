pragma ComponentBehavior: Bound
import QtQuick

import qs
import qs.modules.services.config
import qs.modules.services.user
import qs.modules.widgets
import qs.modules.settings.system
import qs.modules.settings.account

// Unterseite "Nutzer bearbeiten" (Config.meta editor "useredit"): das in
// Accounts.selected gewaehlte Konto. usermgr.py prueft die Sperren
// (letzter Administrator, angemeldete Nutzer) selbst noch einmal.
Column {
    id: editor

    spacing: 20
    bottomPadding: 4

    readonly property var user: Accounts.current
    readonly property bool idle: Accounts.busy === ""
    readonly property bool lastAdmin: (editor.user?.admin ?? false) && Accounts.admins <= 1
    // Loeschen waehrend des Einrichtens liesse den halben Rice zurueck
    readonly property bool inUse: (editor.user?.online ?? false) || Accounts.settingUp === editor.user?.user

    property bool pwOpen: false
    property bool deleteAsk: false
    property bool wipe: false
    readonly property bool pwValid: newPw.text !== "" && newPw.text === repeatPw.text
    readonly property bool pwMismatch: repeatPw.text !== "" && newPw.text !== repeatPw.text

    function closePw(): void {
        newPw.clear();
        repeatPw.clear();
        editor.pwOpen = false;
    }

    function savePw(): void {
        if (editor.pwValid && editor.idle)
            Accounts.setPassword(newPw.text);
        else
            repeatPw.shake();
    }

    onVisibleChanged: {
        if (visible)
            Accounts.refresh();
    }

    Component.onCompleted: Accounts.lastDone = ""

    Connections {
        target: Accounts

        function onBusyChanged(): void {
            if (Accounts.busy !== "" || Accounts.lastError !== "")
                return;
            if (Accounts.lastDone === "user-password")
                editor.closePw();
            else if (Accounts.lastDone === "user-delete")
                SettingsState.openPage("users", {});
        }
    }

    Rectangle {
        width: parent.width
        height: 124
        radius: 16
        color: Colors.alpha(Colors.fgSurface, 0.04)

        AvatarShape {
            id: avatar

            anchors {
                left: parent.left
                leftMargin: 24
                verticalCenter: parent.verticalCenter
            }
            width: 84
            height: 84
            source: Accounts.faceUrl(editor.user)
        }

        Column {
            anchors {
                left: avatar.right
                leftMargin: 20
                right: parent.right
                rightMargin: 24
                verticalCenter: parent.verticalCenter
            }
            spacing: 4

            Text {
                width: parent.width
                text: editor.user?.name ?? ""
                color: Colors.fgSurface
                font.family: Config.font
                font.pixelSize: 24
                font.weight: Font.Medium
                elide: Text.ElideRight
            }

            Text {
                width: parent.width
                text: editor.user?.user ?? ""
                color: Colors.fgSurfaceVariant
                font.family: Config.font
                font.pixelSize: 13
                elide: Text.ElideRight
            }
        }
    }

    SectionCard {
        width: parent.width
        title: I18n.tr("Profil")

        FieldRow {
            label: I18n.tr("Profilbild")

            TextButton {
                label: Accounts.busy === "user-face" ? "…" : I18n.tr("Ändern")
                enabled: editor.idle
                onClicked: Accounts.pickFace()
            }
        }

        FieldRow {
            last: true
            label: I18n.tr("Anzeigename")

            // Gespeichert wird mit Enter oder beim Verlassen des Felds
            AccountField {
                id: nameField

                width: 200
                value: editor.user?.name ?? ""
                onEditingFinished: {
                    const name = nameField.text.trim();
                    if (name !== "" && name !== editor.user?.name)
                        Accounts.setName(name);
                }
            }
        }
    }

    SectionCard {
        width: parent.width
        title: I18n.tr("Zugang")

        FieldRow {
            label: I18n.tr("Administrator")
            desc: editor.lastAdmin ? I18n.tr("Der einzige Administrator") : I18n.tr("Darf das System und andere Konten ändern")

            SettingsSwitch {
                checked: editor.user?.admin ?? false
                enabled: editor.idle && !editor.lastAdmin
                onToggled: Accounts.setAdmin(!editor.user.admin)
            }
        }

        FieldRow {
            label: I18n.tr("Konto sperren")
            desc: I18n.tr("Keine Anmeldung mehr, Dateien bleiben")

            SettingsSwitch {
                checked: editor.user?.locked ?? false
                enabled: editor.idle && (checked || !editor.lastAdmin)
                onToggled: Accounts.setLocked(!editor.user.locked)
            }
        }

        FieldRow {
            last: true
            label: I18n.tr("Passwort")
            desc: Accounts.lastDone === "user-password" && !editor.pwOpen ? I18n.tr("Geändert") : ""

            TextButton {
                visible: !editor.pwOpen
                label: I18n.tr("Neu setzen")
                enabled: editor.idle
                onClicked: {
                    Accounts.lastDone = "";
                    editor.pwOpen = true;
                    newPw.forceActiveFocus();
                }
            }
        }

        Column {
            width: parent.width
            visible: editor.pwOpen
            padding: 16
            topPadding: 4
            spacing: 8

            PasswordField {
                id: newPw

                width: parent.width - 32
                placeholder: I18n.tr("Neues Passwort")
                checking: Accounts.busy === "user-password"
                onAccepted: repeatPw.forceActiveFocus()
            }

            PasswordField {
                id: repeatPw

                width: parent.width - 32
                placeholder: I18n.tr("Wiederholen")
                error: editor.pwMismatch
                checking: Accounts.busy === "user-password"
                onAccepted: editor.savePw()
            }

            Item {
                width: parent.width - 32
                height: 30

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    leftPadding: 4
                    visible: editor.pwMismatch
                    text: I18n.tr("Stimmt nicht überein")
                    color: Colors.error
                    font.family: Config.font
                    font.pixelSize: 11
                }

                Row {
                    anchors.right: parent.right
                    spacing: 8

                    TextButton {
                        label: I18n.tr("Abbrechen")
                        enabled: editor.idle
                        onClicked: editor.closePw()
                    }

                    TextButton {
                        filled: true
                        label: I18n.tr("Speichern")
                        enabled: editor.pwValid && editor.idle
                        onClicked: editor.savePw()
                    }
                }
            }
        }
    }

    SectionCard {
        width: parent.width

        FieldRow {
            visible: !editor.deleteAsk
            last: true
            label: I18n.tr("Konto löschen")
            desc: editor.lastAdmin ? I18n.tr("Der einzige Administrator")
                : Accounts.settingUp === editor.user?.user ? I18n.tr("Wird eingerichtet …")
                : editor.inUse ? I18n.tr("Erst abmelden") : ""

            TextButton {
                danger: true
                label: I18n.tr("Löschen")
                enabled: editor.idle && !editor.lastAdmin && !editor.inUse
                onClicked: {
                    editor.wipe = false;
                    editor.deleteAsk = true;
                }
            }
        }

        FieldRow {
            visible: editor.deleteAsk
            label: I18n.tr("Dateien mitlöschen")
            desc: I18n.tr("Sonst bleibt der Home-Ordner liegen")

            SettingsSwitch {
                checked: editor.wipe
                enabled: editor.idle
                onToggled: editor.wipe = !editor.wipe
            }
        }

        FieldRow {
            visible: editor.deleteAsk
            last: true
            label: I18n.tr("%1 wirklich löschen?").arg(editor.user?.name ?? "")

            TextButton {
                label: I18n.tr("Abbrechen")
                enabled: editor.idle
                onClicked: editor.deleteAsk = false
            }

            TextButton {
                danger: true
                label: I18n.tr("Löschen")
                enabled: editor.idle
                onClicked: Accounts.remove(editor.wipe)
            }
        }
    }

    Text {
        width: parent.width
        visible: text !== ""
        leftPadding: 4
        text: Accounts.busy !== "" && Accounts.busy !== "user-face" ? I18n.tr("Warte auf Bestätigung …") : Accounts.lastError
        color: Accounts.busy !== "" ? Colors.fgSurfaceVariant : Colors.error
        font.family: Config.font
        font.pixelSize: 11
        wrapMode: Text.Wrap
    }
}
