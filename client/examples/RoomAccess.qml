import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../ui/client"
import "../ui/client/LobbyAccess.js" as LobbyAccess

// All profiles and rooms live in this window. No credentials or server needed.
ApplicationWindow {
    id: demo
    title: "VideoVibe · Доступ к комнатам"
    width: 440
    height: 610
    minimumWidth: 310
    minimumHeight: 420
    visible: true
    color: colors.backdrop

    readonly property var colors: ({
        backdrop: "#101522", panel: "#192238", raised: "#263451", outline: "#394768",
        foreground: "#f1f5ff", muted: "#aebcd8", accent: "#a5bbff", accentText: "#101522",
        accentHover: "#bdccff", focusRing: "#c5d6ff", danger: "#ff7485", buttonHover: "#324362"
    })
    property alias role: picker.currentIndex
    property alias profile: details
    readonly property var rooms: [
        { id: "studio", name: "Студия", locked: true },
        { id: "team", name: "Команда", locked: true },
        { id: "hall", name: "Общий зал", locked: false }
    ]

    function needsCode(index) {
        return LobbyAccess.requiresAdmission(rooms[index], mockDirectory.account)
    }

    QtObject {
        id: mockDirectory
        readonly property string language: "ru"
        readonly property string nickname: "Пример"
        readonly property real interfaceScale: 1
        readonly property var appearance: demo.colors
        readonly property var rooms: []  // No guest ownership records to transfer.
        property var settings: ({})
        readonly property var account: ({
            username: ["participant", "owner", "admin"][demo.role] || "guest",
            origin: "Локальный пример",
            scope: String(demo.role),
            settings: mockDirectory.settings,
            owned: demo.role === 1 ? ["studio"] : [],
            lobbyAdmin: demo.role === 2,
            busy: false, error: ""
        })

        function refreshAccount() {}
        function saveAccountSettings(nick, language, theme) {
            settings = { nickname: nick, language: language, theme: theme }
        }
        function logoutAccount() {
            details.close()
            settings = {}
            demo.role = 0
        }
    }
    AccountDialog { id: details; directory: mockDirectory }

    ColumnLayout {
        anchors.centerIn: parent
        width: Math.min(380, parent.width - 36)
        spacing: 16
        Label {
            text: "Доступ к комнатам"
            color: demo.colors.foreground
            font.pixelSize: 24
            font.weight: Font.DemiBold
        }
        ComboBox {
            id: picker
            Layout.fillWidth: true
            model: ["Участник", "Владелец студии", "Администратор"]
            Accessible.name: "Роль"
        }
        Repeater {
            model: demo.rooms
            delegate: Rectangle {
                required property int index
                required property var modelData
                Layout.fillWidth: true
                implicitHeight: 54
                radius: 12
                color: demo.colors.panel
                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    Label {
                        Layout.fillWidth: true
                        color: demo.colors.foreground
                        text: modelData.name
                        elide: Text.ElideRight
                    }
                    Label {
                        color: demo.colors.accent
                        text: demo.needsCode(index) ? "Нужен пароль" : "Свободный вход"
                    }
                }
            }
        }
        WebButton {
            Layout.fillWidth: true
            colors: demo.colors
            text: "Профиль"
            highlighted: true
            onClicked: details.open()
        }
        Label {
            Layout.fillWidth: true
            text: "Выберите роль и сравните доступ. Все изменения остаются в этом окне."
            color: demo.colors.muted
            wrapMode: Text.Wrap
        }
    }
}
