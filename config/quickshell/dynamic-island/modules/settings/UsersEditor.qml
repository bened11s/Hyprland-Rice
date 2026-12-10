pragma ComponentBehavior: Bound
import QtQuick

import qs
import qs.modules.services.config
import qs.modules.services.user
import qs.modules.settings.system
import qs.modules.settings.account

// Einstellungsseite Nutzer (Config.meta editor "users"): alle Konten des
// Rechners. Das eigene fuehrt zur Seite Konto, die anderen zu UserEditEditor.
Column {
    id: editor

    spacing: 12
    bottomPadding: 4

    // Wer angemeldet ist, kann sich anderswo geaendert haben
    onVisibleChanged: {
        if (visible)
            Accounts.refresh();
    }

    function subText(u: var): string {
        if (u.user === Accounts.settingUp)
            return I18n.tr("Wird eingerichtet …");
        return [u.admin ? I18n.tr("Administrator") : I18n.tr("Standardkonto"),
                u.locked ? I18n.tr("gesperrt") : u.online ? I18n.tr("angemeldet") : ""].filter(s => s !== "").join(" · ");
    }

    SectionCard {
        width: parent.width

        Repeater {
            model: Accounts.list

            Item {
                id: entry

                required property var modelData

                width: parent?.width ?? 0
                height: 68

                Rectangle {
                    anchors.fill: parent
                    radius: 16
                    color: Colors.alpha(Colors.fgSurface, entryHover.hovered ? 0.04 : 0)
                }

                AvatarShape {
                    id: avatar

                    anchors {
                        left: parent.left
                        leftMargin: 16
                        verticalCenter: parent.verticalCenter
                    }
                    width: 42
                    height: 42
                    ring: 0
                    source: Accounts.faceUrl(entry.modelData)
                    opacity: entry.modelData.locked ? 0.5 : 1
                }

                Column {
                    anchors {
                        left: avatar.right
                        leftMargin: 14
                        right: chevron.left
                        rightMargin: 14
                        verticalCenter: parent.verticalCenter
                    }
                    spacing: 3

                    Text {
                        width: parent.width
                        text: entry.modelData.name
                        color: Colors.fgSurface
                        font.family: Config.font
                        font.pixelSize: 14
                        elide: Text.ElideRight
                    }

                    Text {
                        width: parent.width
                        text: editor.subText(entry.modelData)
                        color: Colors.fgSurfaceVariant
                        font.family: Config.font
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }
                }

                Text {
                    id: chevron

                    anchors {
                        right: parent.right
                        rightMargin: 16
                        verticalCenter: parent.verticalCenter
                    }
                    text: "chevron_right"
                    color: Colors.fgSurfaceVariant
                    font.family: "Material Symbols Outlined"
                    font.pixelSize: 20
                }

                Divider {}

                HoverHandler {
                    id: entryHover

                    cursorShape: Qt.PointingHandCursor
                }

                TapHandler {
                    onTapped: {
                        if (entry.modelData.self) {
                            SettingsState.openPage("account", {});
                            return;
                        }
                        Accounts.selected = entry.modelData.user;
                        Accounts.lastError = "";
                        SettingsState.openPage("users-edit", {});
                    }
                }
            }
        }

        Item {
            width: parent.width
            height: 60

            Rectangle {
                anchors.fill: parent
                radius: 16
                color: Colors.alpha(Colors.fgSurface, addHover.hovered ? 0.04 : 0)
            }

            Text {
                x: 16
                width: 42
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: Text.AlignHCenter
                text: "person_add"
                color: Colors.primary
                font.family: "Material Symbols Outlined"
                font.pixelSize: 22
            }

            Text {
                x: 72
                anchors.verticalCenter: parent.verticalCenter
                text: I18n.tr("Nutzer hinzufügen")
                color: Colors.primary
                font.family: Config.font
                font.pixelSize: 13
                font.weight: Font.Medium
            }

            HoverHandler {
                id: addHover

                cursorShape: Qt.PointingHandCursor
            }

            TapHandler {
                onTapped: {
                    Accounts.lastError = "";
                    SettingsState.openPage("users-add", {});
                }
            }
        }
    }

    // etwa, wenn das Einrichten im Hintergrund scheiterte
    Text {
        width: parent.width
        visible: text !== ""
        leftPadding: 4
        text: Accounts.lastError
        color: Colors.error
        font.family: Config.font
        font.pixelSize: 11
        wrapMode: Text.Wrap
    }
}
