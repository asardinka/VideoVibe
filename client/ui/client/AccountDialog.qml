pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Popup {
    id: panel
    objectName: "accountDialog"
    required property var directory
    property rect safeInsets: Qt.rect(0, 0, 0, 0)
    property bool registering: false
    property string claimId
    property string claimName
    property bool choosing: false
    property var editedOptions: ({})
    property string editingUser
    readonly property bool live: profile.live === true
    readonly property bool windows: Qt.platform.os === "windows"
    readonly property var profile: directory.account
    readonly property bool signedIn: !!profile.username
    readonly property bool lobbyAdmin: signedIn && profile.lobbyAdmin === true
    readonly property bool ru: directory.language === "ru"
    readonly property var colors: directory.appearance
    readonly property string scope: profile.scope
    readonly property real roomWidth: Math.max(1, parent.width - safeInsets.x - safeInsets.width - 20)
    readonly property real roomHeight: Math.max(1, parent.height - safeInsets.y - safeInsets.height - 20)
    readonly property var rooms: choosing && visible && !lobbyAdmin
        ? directory.rooms.filter(room => !profile.owned.includes(room.id)) : []

    parent: Overlay.overlay
    modal: true
    focus: true
    padding: width < 330 ? 12 : 20
    transformOrigin: Popup.TopLeft
    scale: Math.max(.1, Math.min(directory.interfaceScale, roomWidth / 264))
    width: Math.min(420, roomWidth / scale)
    height: Math.min(form.implicitHeight + 2 * padding, roomHeight / scale)
    x: safeInsets.x + 10 + (roomWidth - width * scale) / 2
    y: safeInsets.y + 10 + (roomHeight - height * scale) / 2
    closePolicy: Popup.CloseOnEscape
    Overlay.modal: Rectangle { color: "#99000000" }
    background: Rectangle { color: panel.colors.panel; radius: 16; border.color: panel.colors.outline }

    function refreshOptions() {
        const disabled = profile.disabled || []
        if (editedOptions.nickname === undefined)
            nickname.checked = live ? !disabled.includes("nickname") : !!profile.settings.nickname
        if (editedOptions.language === undefined) language.checked = !!profile.settings.language
        if (editedOptions.theme === undefined) theme.checked = !!profile.settings.theme
        if (editedOptions.avatar === undefined) avatar.checked = live && !disabled.includes("avatar")
        if (editedOptions.windowsHotkeys === undefined)
            hotkeys.checked = live && windows && !disabled.includes("windowsHotkeys")
    }
    function resetOptions() {
        editedOptions = ({})
        editingUser = profile.username || ""
        refreshOptions()
        choosing = false
        claimId = ""
        claimName = ""
        scroll.contentY = 0
    }
    function submit() {
        if (profile.busy || !username.text.trim() || !secret.text || signedIn) return
        const password = secret.text
        secret.clear()
        InputMethod.hide()
        directory.authenticateAccount(username.text, password, registering)
    }
    function problem(code) {
        switch (code) {
        case "": return ""
        case "username_taken": return ru ? "Этот логин занят." : "This username is taken."
        case "invalid_username": return ru ? "Используйте 3–32 латинские буквы, цифры или . _ -" : "Use 3–32 letters A–Z, digits or . _ -"
        case "invalid_password": return ru ? "Пароль должен занимать 10–72 байта UTF-8." : "Use a password of 10–72 UTF-8 bytes."
        case "invalid_credentials": return ru ? "Проверьте логин и пароль." : "Check your username and password."
        case "invalid_hotkeys": return ru ? "Не все сочетания доступны на этом компьютере. Проверьте горячие клавиши." : "Check the shortcuts available on this computer."
        case "invalid_settings": return ru ? "Проверьте ник в настройках профиля." : "Check your nickname in profile settings."
        case "account_changed":
        case "account_required": return ru ? "Войдите в аккаунт ещё раз." : "Please sign in again."
        case "owner_proof_required": return ru ? "На этом устройстве нет прав владельца лобби." : "No valid owner key on this device."
        case "lobby_owner_in_call": return ru ? "Сначала выйдите из этого лобби на прежнем устройстве." : "Leave the room on your old device first."
        case "lobby_already_claimed": return ru ? "Лобби уже привязано." : "This room is already linked."
        case "revision_conflict": return ru ? "Настройки изменились на другом устройстве. Проверьте и сохраните снова." : "Settings changed elsewhere. Review them and save again."
        case "local_logout": return ru ? "Вы вышли на этом устройстве. Сервер не подтвердил выход." : "Signed out locally. The server did not confirm sign-out."
        case "rate_limited": return ru ? "Слишком много попыток. Попробуйте позже." : "Too many attempts. Try again later."
        default: return ru ? "Не удалось выполнить запрос. Попробуйте ещё раз." : "Request failed. Please try again."
        }
    }

    onScopeChanged: if (visible) close()
    onAboutToShow: {
        registering = false
        resetOptions()
        if (signedIn && !profile.error) directory.refreshAccount()
    }
    onClosed: {
        secret.clear()
        username.clear()
        InputMethod.hide()
    }
    Connections {
        target: panel.directory
        function onAccountChanged() {
            if (!panel.visible || panel.directory.account.busy) return
            if (panel.editingUser !== (panel.directory.account.username || "")) panel.resetOptions()
            else panel.refreshOptions()
        }
    }

    component Note: Label {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        color: panel.colors.muted
        font.pixelSize: 13
    }
    component Field: TextField {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        implicitHeight: 44
        leftPadding: 12
        rightPadding: 12
        font.pixelSize: 15
        color: panel.colors.foreground
        placeholderTextColor: panel.colors.muted
        selectByMouse: true
        background: Rectangle {
            radius: 9
            color: panel.colors.backdrop
            border.width: parent.activeFocus ? 2 : 1
            border.color: parent.activeFocus ? panel.colors.focusRing : panel.colors.outline
        }
    }
    component Action: WebButton {
        colors: panel.colors
        buttonHeight: 40
        horizontalInset: 8
        Layout.fillWidth: true
        Layout.minimumWidth: 0
    }
    component Option: CheckBox {
        required property string field
        onToggled: panel.editedOptions[field] = checked
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        implicitHeight: 38
        palette.windowText: panel.colors.foreground
        palette.text: panel.colors.foreground
        palette.highlight: panel.colors.accent
        font.pixelSize: 15
    }

    contentItem: Flickable {
        id: scroll
        clip: true
        contentWidth: width
        contentHeight: form.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}
        ColumnLayout {
            id: form
            width: panel.availableWidth
            spacing: 10
            RowLayout {
                Layout.fillWidth: true
                Note {
                    font.pixelSize: 21
                    font.weight: Font.DemiBold
                    color: panel.colors.foreground
                    text: panel.signedIn ? "@" + panel.profile.username
                        : panel.registering ? (panel.ru ? "Регистрация" : "Create account")
                        : (panel.ru ? "Аккаунт сервера" : "Server account")
                }
                WebButton {
                    colors: panel.colors
                    visible: panel.signedIn
                    enabled: !panel.profile.busy
                    iconOnly: true
                    glyph: "refresh"
                    text: panel.ru ? "Обновить" : "Refresh"
                    onClicked: panel.directory.refreshAccount()
                }
                WebButton {
                    colors: panel.colors
                    iconOnly: true
                    glyph: "close"
                    text: panel.ru ? "Закрыть" : "Close"
                    onClicked: panel.close()
                }
            }
            Note { text: panel.profile.origin }
            Note {
                objectName: "accountStatus"
                visible: text.length > 0
                color: panel.profile.busy ? panel.colors.muted : panel.colors.danger
                text: panel.profile.busy ? (panel.ru ? "Проверяем…" : "Checking…") : panel.problem(panel.profile.error)
            }
            ColumnLayout {
                Layout.fillWidth: true
                visible: !panel.signedIn
                enabled: !panel.profile.busy
                spacing: 10
                Field {
                    id: username
                    objectName: "accountUsername"
                    maximumLength: 32
                    placeholderText: panel.ru ? "Логин" : "Username"
                    inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
                    onAccepted: secret.forceActiveFocus()
                }
                Field {
                    id: secret
                    objectName: "accountPassword"
                    echoMode: TextInput.Password
                    inputMethodHints: Qt.ImhHiddenText | Qt.ImhNoPredictiveText | Qt.ImhSensitiveData | Qt.ImhNoAutoUppercase
                    placeholderText: panel.ru ? "Пароль" : "Password"
                    onAccepted: panel.submit()
                }
                Note {
                    visible: panel.registering
                    text: panel.ru ? "Логин от 3 до 32 символов (A–Z, 0–9, . _ -). Пароль от 10 до 72 байт UTF-8."
                                   : "Username of 3–32 characters (A–Z, 0–9, . _ -). Password of 10–72 UTF-8 bytes."
                }
                Action {
                    objectName: "accountSubmit"
                    highlighted: true
                    enabled: !!username.text.trim() && !!secret.text
                    text: panel.registering ? (panel.ru ? "Создать аккаунт" : "Create account") : (panel.ru ? "Войти" : "Sign in")
                    onClicked: panel.submit()
                }
                Action {
                    objectName: "accountMode"
                    plain: true
                    text: panel.registering ? (panel.ru ? "Уже есть аккаунт" : "Already registered")
                                            : (panel.ru ? "Создать аккаунт" : "Create account")
                    onClicked: { panel.registering = !panel.registering; secret.clear() }
                }
                Note {
                    text: panel.ru ? "Аккаунт действует только на этом сервере. После перезапуска приложения войдите снова."
                                   : "Only valid on this server. Sign in again after restarting the app."
                }
            }
            ColumnLayout {
                visible: panel.signedIn
                enabled: !panel.profile.busy
                Layout.fillWidth: true
                spacing: 6
                Note {
                    text: panel.ru ? "Синхронизировать на этом сервере" : "Sync on this server"
                    color: panel.colors.foreground
                    font.weight: Font.DemiBold
                }
                Note {
                    visible: panel.live
                    text: panel.ru ? "Изменения выбранных настроек появятся на других устройствах после сохранения."
                                   : "Changes to selected settings appear on your other devices after saving."
                }
                Option {
                    id: nickname
                    objectName: "syncNickname"
                    field: "nickname"
                    enabled: !!panel.directory.nickname
                    text: panel.ru ? "Ник" : "Nickname"
                }
                Option {
                    id: avatar
                    objectName: "syncAvatar"
                    field: "avatar"
                    visible: panel.live
                    text: panel.ru ? "Фото профиля" : "Profile picture"
                }
                Option {
                    id: hotkeys
                    objectName: "syncWindowsHotkeys"
                    field: "windowsHotkeys"
                    visible: panel.live && panel.windows
                    text: panel.ru ? "Горячие клавиши Windows" : "Windows shortcuts"
                }
                Option { id: language; field: "language"; objectName: "syncLanguage"; text: panel.ru ? "Язык" : "Language" }
                Option { id: theme; field: "theme"; objectName: "syncTheme"; text: panel.ru ? "Светлая или тёмная тема" : "Light or dark theme" }
                Action {
                    objectName: "syncSave"
                    text: panel.ru ? "Сохранить выбор" : "Save selection"
                    highlighted: true
                    onClicked: {
                        if (panel.live) {
                            panel.directory.saveAccountSelection(panel.editedOptions)
                            panel.editedOptions = ({})
                            panel.refreshOptions()
                        } else panel.directory.saveAccountSettings(nickname.checked, language.checked, theme.checked)
                    }
                }
                Note {
                    Layout.topMargin: 8
                    text: (panel.ru ? "Лобби в аккаунте · " : "Linked rooms · ") + panel.profile.owned.length
                }
                Note {
                    objectName: "lobbyAdminRole"
                    visible: panel.lobbyAdmin
                    text: panel.ru ? "Администратор всех лобби этого сервера" : "Lobby administrator on this server"
                    color: panel.colors.foreground
                }
                Action {
                    objectName: "chooseLobby"
                    visible: !panel.lobbyAdmin && !panel.claimId
                    text: panel.choosing ? (panel.ru ? "Свернуть" : "Collapse") : (panel.ru ? "Привязать своё лобби" : "Link my room")
                    onClicked: panel.choosing = !panel.choosing
                }
                Note {
                    visible: !panel.lobbyAdmin && panel.choosing && !panel.claimId
                    text: panel.ru ? "Выберите лобби, созданное на этом устройстве." : "Select a room created on this device."
                }
                ListView {
                    visible: !panel.lobbyAdmin && panel.choosing && !panel.claimId
                    Layout.fillWidth: true
                    implicitHeight: Math.min(140, contentHeight)
                    clip: true
                    model: panel.rooms
                    spacing: 4
                    delegate: WebButton {
                        required property var modelData
                        width: ListView.view.width
                        colors: panel.colors
                        text: modelData.name
                        onClicked: { panel.claimName = modelData.name; panel.claimId = modelData.id }
                    }
                }
                Note {
                    visible: !panel.lobbyAdmin && !!panel.claimId
                    color: panel.colors.foreground
                    text: panel.ru ? "Передать права на «" + panel.claimName + "» аккаунту @" + panel.profile.username
                                     + "? Это необратимо. Старый ключ перестанет действовать. Для управления потребуется вход."
                                   : "Transfer “" + panel.claimName + "” to @" + panel.profile.username
                                     + "? This cannot be undone. Your old key will stop working. Sign in to manage the room."
                }
                RowLayout {
                    visible: !panel.lobbyAdmin && !!panel.claimId
                    Layout.fillWidth: true
                    Action { text: panel.ru ? "Отмена" : "Cancel"; onClicked: panel.claimId = "" }
                    Action {
                        objectName: "confirmClaim"
                        text: panel.ru ? "Передать" : "Transfer"
                        highlighted: true
                        onClicked: if (!panel.lobbyAdmin) panel.directory.claimLobby(panel.claimId)
                    }
                }
                Action {
                    objectName: "accountLogout"
                    text: panel.ru ? "Выйти из аккаунта" : "Sign out"
                    plain: true
                    onClicked: panel.directory.logoutAccount()
                }
            }
        }
    }
}
