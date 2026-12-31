pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "LobbyAccess.js" as LobbyAccess
import VideoVibeClient

ApplicationWindow {
    id: window
    required property LobbyDirectory directory
    property var updater: null
    AccountDialog {
        id: accountDialog
        directory: window.directory
        safeInsets: Qt.rect(window.safeInsets.x, window.safeInsets.y, window.safeInsets.width,
                            Math.max(window.safeInsets.height, window.height - window.keyboardTop))
    }
    onActiveChanged: {
        if (active && !inRoom && !accountDialog.visible && !profileDialog.visible && !serverDialog.visible
                && !joinDialog.visible && !createDialog.visible) directory.refreshAccount()
    }
    UpdateNotice { directory: window.directory; updates: window.updater }
    InviteDialog { directory: window.directory; joinForm: joinDialog; callActive: window.directory.callState !== LobbyDirectory.NoCall; otherForms: [accountDialog, serverDialog, createDialog, profileDialog]; safeInsets: window.safeInsets }

    // Qt 6.8 has no SafeArea attached type. The Android host can provide
    // left, top, right and bottom insets in logical pixels through this rect.
    property rect safeInsets: Qt.rect(0, 0, 0, 0)
    property string androidBuildLabel: ""
    property bool callNotificationsBlocked: false
    readonly property real keyboardTop: InputMethod.visible && InputMethod.keyboardRectangle.height > 0
                                       && InputMethod.keyboardRectangle.y > 0
                                       ? Math.min(height, InputMethod.keyboardRectangle.y) : height
    readonly property real usableHeight: Math.max(0, Math.min(height - safeInsets.height, keyboardTop) - safeInsets.y)
    readonly property real interfaceScale: directory.interfaceScale
    readonly property real usableWidth: Math.max(0, width - safeInsets.x - safeInsets.width)
    readonly property real layoutWidth: usableWidth / interfaceScale
    readonly property real layoutHeight: usableHeight / interfaceScale
    readonly property bool landscape: width > height && (height - safeInsets.y - safeInsets.height) / interfaceScale <= 500
    readonly property bool inRoom: directory.callState !== LobbyDirectory.NoCall && !directory.waitingAdmission
    readonly property bool joined: directory.callState === LobbyDirectory.InCall
    readonly property bool compactHall: layoutWidth <= 760
    readonly property var colors: directory.appearance
    readonly property color backdrop: colors.backdrop
    readonly property color panel: colors.panel
    readonly property color raised: colors.raised
    readonly property color outline: colors.outline
    readonly property color foreground: colors.foreground
    readonly property color muted: colors.muted
    readonly property color accent: colors.accent
    readonly property color focusRing: colors.focusRing
    readonly property color danger: colors.danger
    readonly property int memberCount: directory.participants.length + (joined ? 1 : 0)
    readonly property bool remoteScreen: {
        for (const person of directory.participants) {
            if (person.screen) return true
        }
        return false
    }
    property string query: ""
    property bool openOnly: false
    property string copiedRoom: ""
    property string copyError: ""

    readonly property var matchingRooms: {
        const name = query.trim().toLocaleLowerCase()
        const result = []
        for (const room of directory.rooms) {
            if ((!openOnly || !room.locked) && (!name || room.name.toLocaleLowerCase().includes(name)))
                result.push(room)
        }
        result.sort((first, second) => second.members - first.members || first.name.localeCompare(second.name))
        return result
    }

    width: 390
    height: 740
    visible: true
    title: "VideoVibe"
    color: backdrop
    palette.window: panel
    palette.windowText: foreground
    palette.base: backdrop
    palette.text: foreground
    palette.button: raised
    palette.buttonText: foreground
    palette.highlight: accent
    palette.highlightedText: colors.accentText
    palette.mid: outline

    function openRoom(room: var) {
        if (!directory.canJoin || inRoom) return
        InputMethod.hide()
        if (directory.nickname.length > 0 && !LobbyAccess.requiresAdmission(room, directory.account)) {
            directory.joinRoom(room.id, directory.nickname, "")
        } else {
            joinDialog.room = room
            joinDialog.open()
        }
    }

    function copyLink(id: string) {
        if (directory.copyRoomLink(id)) {
            copiedRoom = id
            copyError = ""
        } else {
            copiedRoom = ""
            copyError = qsTr("Could not copy the room link.")
        }
        copyFeedback.restart()
    }

    function toggleScreenSharing() {
        if (directory.sharing) directory.stopSharing()
        else directory.shareScreen(0)
    }

    function handleBack() {
        if (InputMethod.visible) InputMethod.hide()
        else if (leaveDialog.visible) leaveDialog.close()
        else if (roomMenu.visible) roomMenu.close()
        else if (accountDialog.visible) accountDialog.close()
        else if (serverDialog.visible) serverDialog.close()
        else if (joinDialog.visible) joinDialog.close()
        else if (createDialog.visible) {
            if (!directory.creatingRoom) createDialog.close()
        } else if (profileDialog.visible) profileDialog.close()
        else if (directory.workspace.boardId.length > 0 || sidebar.boardDialogOpen) sidebar.closeBoard()
        else if (sidebar.activeTab.length > 0) sidebar.close()
        else if (callScreen.focusedKey.length > 0) callScreen.focusedKey = ""
        else if (inRoom) directory.backgroundCall()
    }

    Shortcut {
        sequence: "Back"
        autoRepeat: false
        enabled: !directory.workspace.boardId.length && (InputMethod.visible || window.inRoom || serverDialog.visible || accountDialog.visible
                 || joinDialog.visible || createDialog.visible || profileDialog.visible)
        onActivated: window.handleBack()
    }

    Connections {
        target: window.directory
        function onCallChanged() {
            if (window.inRoom && createDialog.visible) createDialog.close()
            if (window.joined && joinDialog.visible) joinDialog.close()
            if (!window.inRoom) {
                sidebar.close()
                roomMenu.close()
                leaveDialog.close()
            }
        }
    }

    Timer {
        id: copyFeedback
        interval: 1800
        onTriggered: {
            window.copiedRoom = ""
            window.copyError = ""
        }
    }

    component MobileGlyph: WebIcon {
        property string symbol: ""
        property int size: 16
        name: symbol
        ink: window.muted
        implicitWidth: size
        implicitHeight: size
    }

    component MobileButton: Button {
        id: button
        property string symbol: ""
        property bool round: false
        property bool quiet: false
        property bool destructive: false
        property int extent: 40
        property int iconSize: 16
        readonly property color ink: !enabled ? window.muted : destructive ? "white"
                                     : highlighted ? window.colors.accentText : window.foreground
        implicitWidth: Math.max(extent, implicitContentWidth + leftPadding + rightPadding)
        implicitHeight: extent
        horizontalPadding: text.length > 0 ? 13 : 0
        font.pixelSize: 14
        hoverEnabled: true
        property real pressScale: down ? (round || !text.length ? 0.94 : 0.98) : 1
        Behavior on pressScale { NumberAnimation { duration: button.down ? 55 : 120; easing.type: Easing.OutCubic } }

        contentItem: RowLayout {
            scale: button.pressScale
            spacing: 7

            MobileGlyph {
                visible: button.symbol.length > 0
                symbol: button.symbol
                size: button.iconSize
                ink: button.quiet && !button.down ? window.muted : button.ink
                Layout.alignment: Qt.AlignCenter
            }
            Text {
                visible: button.text.length > 0
                text: button.text
                textFormat: Text.PlainText
                font: button.font
                color: button.ink
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                Layout.fillWidth: true
            }
        }

        background: Rectangle {
            scale: button.pressScale
            radius: button.round ? height / 2 : 8
            color: !button.enabled ? window.panel
                 : button.destructive ? (button.down || button.hovered ? Qt.darker(window.danger, 1.12) : window.danger)
                 : button.highlighted ? (button.down || button.hovered ? window.colors.accentHover : window.accent)
                 : button.quiet && !button.down && !button.hovered ? "transparent"
                 : button.down || button.hovered ? window.colors.buttonHover : window.raised
            Behavior on color { ColorAnimation { duration: 130 } }
            border.width: button.visualFocus ? 2 : 1
            border.color: button.visualFocus ? window.focusRing
                        : button.quiet || (button.enabled && (button.highlighted || button.destructive))
                          ? "transparent" : window.outline
        }
    }

    component MobileField: TextField {
        id: field
        property string symbol: ""
        property int extent: 40
        implicitHeight: extent
        leftPadding: symbol.length > 0 ? 35 : 12
        rightPadding: 12
        font.pixelSize: 15
        color: window.foreground
        placeholderTextColor: window.muted
        selectByMouse: true

        background: Rectangle {
            radius: 8
            color: window.backdrop
            border.width: field.activeFocus ? 2 : 1
            border.color: field.activeFocus ? window.focusRing : window.outline

            MobileGlyph {
                visible: field.symbol.length > 0
                symbol: field.symbol
                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    component MobileSheet: Popup {
        id: sheet
        default property alias fields: form.data
        property string heading: ""
        parent: Overlay.overlay
        modal: true
        focus: true
        padding: 28
        scale: window.interfaceScale
        width: Math.min(420, window.layoutWidth * 0.92)
        height: Math.min(sheetContents.implicitHeight + 2 * padding, Math.max(0, window.layoutHeight - 24))
        x: window.safeInsets.x + (window.usableWidth - width) / 2
        y: window.safeInsets.y + (window.usableHeight - height) / 2
        closePolicy: Popup.CloseOnEscape
        onAboutToHide: InputMethod.hide()

        Overlay.modal: Rectangle { color: "#8c000000" }

        background: Rectangle {
            radius: 14
            color: window.panel
            border.color: window.outline
        }

        contentItem: Flickable {
            id: scrollArea
            clip: true
            contentWidth: width
            contentHeight: sheetContents.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: sheetContents
                width: scrollArea.width
                spacing: 12

                Label {
                    Layout.fillWidth: true
                    text: sheet.heading
                    textFormat: Text.PlainText
                    color: window.foreground
                    font.pixelSize: 21
                    font.bold: true
                    wrapMode: Text.Wrap
                }

                ColumnLayout {
                    id: form
                    Layout.fillWidth: true
                    spacing: 8
                }
            }

            ScrollBar.vertical: ScrollBar { }
        }
    }


    PersonalSettings {
        id: profileDialog
        objectName: "settingsDialog"
        directory: window.directory
        android: true
        androidBuildLabel: window.androidBuildLabel
        callNotificationsBlocked: window.callNotificationsBlocked
        z: 5
        onChangeServerRequested: {
            profileDialog.close()
            serverDialog.open()
        }
        onShareRequested: {
            profileDialog.close()
            window.toggleScreenSharing()
        }
    }

    ServerPicker {
        id: serverDialog
        directory: window.directory
        safeInsets: Qt.rect(window.safeInsets.x, window.safeInsets.y, window.safeInsets.width,
                            Math.max(window.safeInsets.height, window.height - window.keyboardTop))
        onSelected: {
            window.query = ""
            window.openOnly = false
        }
    }

    MobileSheet {
        id: joinDialog
        objectName: "joinRoomDialog"
        property var room
        readonly property bool locked: LobbyAccess.requiresAdmission(room, window.directory.account)
        readonly property bool needsName: window.directory.nickname.length === 0
        heading: room ? qsTr("Join “%1”").arg(room.name) : ""
        onAboutToShow: joinName.text = window.directory.nickname
        onOpened: if (locked && !needsName) startAdmission()
        onClosed: {
            if (window.directory.waitingAdmission) window.directory.leaveRoom()
            joinPassword.clear()
            room = undefined
        }

        function startAdmission() {
            const name = joinDialog.needsName ? joinName.text.trim() : window.directory.nickname
            if (locked && name.length && !window.directory.waitingAdmission)
                window.directory.requestAdmission(room.id, name)
        }

        function joinSelected() {
            const name = joinDialog.needsName ? joinName.text.trim() : window.directory.nickname
            if (!joinDialog.room || name.length === 0) return
            if (locked) {
                if (!joinPassword.text.length) return
                startAdmission()
                window.directory.submitAdmissionPassword(joinPassword.text)
                joinPassword.clear()
                InputMethod.hide()
                return
            }
            const id = joinDialog.room.id
            const password = joinPassword.text
            if (joinDialog.needsName) window.directory.nickname = name
            joinDialog.close()
            window.directory.joinRoom(id, name, password)
        }

        MobileField {
            id: joinName
            visible: joinDialog.needsName
            Layout.fillWidth: true
            placeholderText: qsTr("Your name")
            Accessible.name: placeholderText
            maximumLength: 40
            onAccepted: {
                if (joinPassword.visible) {
                    joinDialog.startAdmission()
                    joinPassword.forceActiveFocus()
                } else joinDialog.joinSelected()
            }
        }

        MobileField {
            id: joinPassword
            visible: joinDialog.locked
            Layout.fillWidth: true
            placeholderText: qsTr("Lobby password")
            Accessible.name: placeholderText
            echoMode: TextInput.Password
            onAccepted: joinDialog.joinSelected()
        }

        Label {
            Layout.fillWidth: true
            visible: joinDialog.locked && window.directory.callError.length > 0
            text: window.directory.callError
            color: window.danger
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
        }

        RowLayout {
            Layout.fillWidth: true
            visible: joinDialog.locked && window.directory.waitingAdmission
            spacing: 8

            WaitPulse {
                directory: window.directory
                pending: joinDialog.locked && window.directory.waitingAdmission
            }
            Label {
                Layout.fillWidth: true
                text: qsTr("The lobby owner can see your request. Wait for them — or enter the password if you have it.")
                color: window.muted
                font.pixelSize: 13
                wrapMode: Text.Wrap
            }
        }

        RowLayout {
            Layout.fillWidth: true
            MobileButton {
                text: qsTr("Cancel")
                onClicked: joinDialog.close()
            }
            MobileButton {
                text: qsTr("Join")
                highlighted: true
                enabled: (!joinDialog.needsName || joinName.text.trim().length > 0)
                         && (!joinDialog.locked || joinPassword.text.length > 0)
                onClicked: joinDialog.joinSelected()
            }
            Item { Layout.fillWidth: true }
        }
        MobileButton {
            visible: joinDialog.locked && joinDialog.needsName && !window.directory.waitingAdmission
            enabled: joinName.text.trim().length > 0
            text: qsTr("Request admission")
            onClicked: joinDialog.startAdmission()
        }
    }

    MobileSheet {
        id: createDialog
        objectName: "createRoomDialog"
        property bool submitted: false
        readonly property bool needsName: window.directory.nickname.length === 0
        heading: qsTr("New lobby")
        closePolicy: window.directory.creatingRoom ? Popup.NoAutoClose : Popup.CloseOnEscape
        onAboutToShow: {
            submitted = false
            newRoomName.clear()
            newRoomPassword.clear()
            newRoomNickname.clear()
            keepRoom.checked = false
        }
        onClosed: newRoomPassword.clear()

        function createSelected() {
            const name = newRoomName.text.trim()
            const nickname = createDialog.needsName ? newRoomNickname.text.trim() : window.directory.nickname
            if (!name || !nickname || window.directory.creatingRoom || !window.directory.canCreate) return
            if (createDialog.needsName) window.directory.nickname = nickname
            InputMethod.hide()
            createDialog.submitted = true
            window.directory.createRoom(name, newRoomPassword.text, keepRoom.visible && keepRoom.checked)
        }

        MobileField {
            id: newRoomNickname
            visible: createDialog.needsName
            Layout.fillWidth: true
            placeholderText: qsTr("Your name")
            Accessible.name: placeholderText
            maximumLength: 40
        }

        Label { text: qsTr("Name"); color: window.muted; font.pixelSize: 13 }
        MobileField {
            id: newRoomName
            objectName: "newRoomName"
            Layout.fillWidth: true
            Accessible.name: qsTr("Name")
            maximumLength: 60
        }

        Label { text: qsTr("Password (may be left empty)"); color: window.muted; font.pixelSize: 13 }
        MobileField {
            id: newRoomPassword
            Layout.fillWidth: true
            Accessible.name: qsTr("Password (may be left empty)")
            echoMode: TextInput.Password
            onAccepted: createDialog.createSelected()
        }

        CheckBox {
            id: keepRoom
            visible: window.directory.persistentRooms
            Layout.fillWidth: true
            implicitHeight: 48
            text: qsTr("Keep this lobby")
        }

        Label {
            Layout.fillWidth: true
            visible: createDialog.submitted && window.directory.createError.length > 0
            text: window.directory.createError
            textFormat: Text.PlainText
            color: window.danger
            wrapMode: Text.Wrap
        }

        RowLayout {
            Layout.fillWidth: true
            MobileButton {
                text: qsTr("Cancel")
                enabled: !window.directory.creatingRoom
                onClicked: createDialog.close()
            }
            MobileButton {
                text: window.directory.creatingRoom ? qsTr("Creating…") : qsTr("Create and join")
                highlighted: true
                enabled: !window.directory.creatingRoom && newRoomName.text.trim().length > 0
                         && (!createDialog.needsName || newRoomNickname.text.trim().length > 0)
                onClicked: createDialog.createSelected()
            }
        }
    }

    Item {
        id: safeContent
        x: window.safeInsets.x
        y: window.safeInsets.y
        width: window.layoutWidth
        height: window.layoutHeight
        transformOrigin: Item.TopLeft
        scale: window.interfaceScale

        ColumnLayout {
            visible: !window.inRoom
            anchors.fill: parent
            spacing: 0

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: window.width > 640 ? 60 : 52
                color: window.panel

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    spacing: 10

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Label {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            elide: Text.ElideRight
                            text: "VideoVibe"
                            color: window.foreground
                            font.pixelSize: 18
                            font.bold: true
                        }
                        Label {
                            objectName: "lobbyVersion"
                            visible: text.length > 0
                            opacity: serverDialog.visible ? 0 : 1
                            text: serverDialog.versionLabel
                            textFormat: Text.PlainText
                            font.pixelSize: 11
                            color: window.muted
                        }
                    }
                    Label {
                        Layout.maximumWidth: safeContent.width * 0.3
                        text: window.directory.nickname
                        textFormat: Text.PlainText
                        color: window.muted
                        font.pixelSize: 13
                        elide: Text.ElideRight
                        visible: text.length > 0
                    }
                    MobileButton {
                        objectName: "accountButton"
                        visible: window.directory.account.available
                        enabled: !window.directory.creatingRoom
                        extent: 32
                        implicitWidth: 34
                        symbol: "users"
                        Accessible.name: window.directory.account.username ? "@" + window.directory.account.username
                                       : window.directory.language === "ru" ? "Аккаунт сервера" : "Server account"
                        onClicked: accountDialog.open()
                    }
                    MobileButton {
                        objectName: "changeServerButton"
                        visible: !window.directory.serverLocked
                        extent: 32
                        implicitWidth: 34
                        symbol: "globe"
                        Accessible.name: qsTr("Change server")
                        onClicked: serverDialog.open()
                    }
                    MobileButton {
                        objectName: "settingsButton"
                        extent: 32
                        implicitWidth: 34
                        symbol: "settings"
                        Accessible.name: qsTr("Settings")
                        onClicked: profileDialog.open()
                    }
                }

                Rectangle {
                    width: parent.width
                    height: 1
                    anchors.bottom: parent.bottom
                    color: window.outline
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.leftMargin: window.compactHall ? 12 : 16
                Layout.rightMargin: window.compactHall ? 12 : 16
                Layout.topMargin: window.compactHall ? 8 : 12
                Layout.bottomMargin: window.compactHall ? 12 : 16
                spacing: 8

                GridLayout {
                    Layout.fillWidth: true
                    Layout.bottomMargin: window.compactHall ? 0 : 4
                    columns: window.compactHall ? 1 : 2
                    rowSpacing: 8
                    columnSpacing: 8

                    RowLayout {
                        Layout.fillWidth: window.compactHall
                        spacing: 8
                        MobileButton {
                            objectName: "createRoomButton"
                            extent: 36
                            Layout.minimumWidth: 0
                            visible: window.directory.canCreate
                            symbol: "plus"
                            horizontalPadding: window.layoutWidth <= 285 ? 7 : 13
                            text: qsTr("New lobby")
                            highlighted: true
                            onClicked: createDialog.open()
                        }
                        MobileButton {
                            objectName: "refreshButton"
                            extent: 36
                            Layout.minimumWidth: 0
                            visible: window.directory.state === LobbyDirectory.Ready || window.directory.state === LobbyDirectory.Loading
                            enabled: window.directory.state === LobbyDirectory.Ready
                            symbol: "refresh"
                            horizontalPadding: window.layoutWidth <= 285 ? 7 : 13
                            text: qsTr("Refresh")
                            onClicked: window.directory.refresh()
                        }
                        Item { Layout.fillWidth: window.compactHall }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        visible: window.directory.state === LobbyDirectory.Ready

                        MobileField {
                            id: search
                            objectName: "roomSearch"
                            extent: 36
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            symbol: "search"
                            placeholderText: qsTr("Search lobbies by name...")
                            Accessible.name: placeholderText
                            text: window.query
                            inputMethodHints: Qt.ImhNoPredictiveText
                            onTextEdited: window.query = text
                            onAccepted: InputMethod.hide()
                        }
                        CheckBox {
                            id: openOnlyCheck
                            objectName: "openRoomsOnly"
                            text: qsTr("open only")
                            implicitHeight: 36
                            leftPadding: 21
                            rightPadding: 0
                            checked: window.openOnly
                            font.pixelSize: 13
                            onToggled: window.openOnly = checked

                            indicator: Rectangle {
                                width: 13
                                height: 13
                                x: 0
                                anchors.verticalCenter: parent.verticalCenter
                                radius: 2
                                color: openOnlyCheck.checked ? window.accent : window.raised
                                border.color: openOnlyCheck.visualFocus ? window.focusRing : window.muted

                                MobileGlyph {
                                    anchors.centerIn: parent
                                    visible: openOnlyCheck.checked
                                    symbol: "check"
                                    size: 12
                                    ink: window.colors.accentText
                                }
                            }
                            contentItem: Label {
                                text: openOnlyCheck.text
                                color: window.muted
                                font: openOnlyCheck.font
                                verticalAlignment: Text.AlignVCenter
                            }
                        }
                    }
                }

                Label {
                    Layout.fillWidth: true
                    visible: window.directory.server.length > 0 && window.directory.server !== window.directory.defaultServer
                    text: window.directory.server
                    textFormat: Text.PlainText
                    color: window.muted
                    font.pixelSize: 13
                    elide: Text.ElideRight
                }

                Label {
                    id: roomStatus
                    objectName: "roomStatus"
                    Layout.fillWidth: true
                    visible: text.length > 0
                    color: window.directory.state === LobbyDirectory.Failed ? window.danger : window.muted
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    text: {
                        switch (window.directory.state) {
                        case LobbyDirectory.Idle: return qsTr("Choose a server to see its rooms.")
                        case LobbyDirectory.Connecting: return qsTr("Connecting…")
                        case LobbyDirectory.Loading: return qsTr("Loading rooms…")
                        case LobbyDirectory.Failed: return window.directory.error
                        case LobbyDirectory.Ready:
                            if (window.directory.rooms.length === 0) return qsTr("No active lobbies yet")
                            if (window.matchingRooms.length === 0) return qsTr("Nothing found")
                        }
                        return ""
                    }
                }

                MobileButton {
                    objectName: "retryButton"
                    visible: window.directory.state === LobbyDirectory.Failed
                    text: qsTr("Try again")
                    symbol: "refresh"
                    highlighted: true
                    onClicked: window.directory.retry()
                }

                Label {
                    Layout.fillWidth: true
                    visible: !joinDialog.visible && (window.directory.callError.length > 0 || window.copyError.length > 0)
                    text: window.directory.callError || window.copyError
                    textFormat: Text.PlainText
                    color: window.danger
                    wrapMode: Text.Wrap
                }

                GridView {
                    id: rooms
                    objectName: "roomList"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumHeight: 0
                    clip: true
                    readonly property int gap: window.compactHall ? 6 : 8
                    Layout.rightMargin: window.compactHall ? 0 : -gap
                    cellWidth: Math.max(1, width / (window.compactHall ? 1 : 2))
                    cellHeight: (window.compactHall ? 68 : 78) + gap
                    model: window.matchingRooms
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar { }

                    delegate: LobbyCard {
                        required property var modelData
                        room: modelData
                        colors: window.colors
                        compact: window.compactHall
                        width: Math.max(0, rooms.cellWidth - (compact ? 0 : rooms.gap))
                        joinEnabled: window.directory.canJoin && !window.directory.creatingRoom
                        copied: window.copiedRoom === modelData.id
                        onJoinRequested: window.openRoom(modelData)
                        onCopyRequested: window.copyLink(modelData.id)
                    }
                }
            }
        }

        Item {
            id: callScreen
            objectName: "mobileCallScreen"
            visible: window.inRoom
            anchors.fill: parent

            WaitPulse {
                directory: window.directory
                anchors.centerIn: parent
                z: 31
                pending: window.inRoom && (!window.joined || window.directory.reconnecting)
                text: window.directory.reconnecting ? qsTr("Reconnecting…") : qsTr("Joining…")
            }
            property string focusedKey: ""
            readonly property var tiles: {
                if (!window.joined) return []
                const local = {
                    id: "local", name: window.directory.nickname, local: true,
                    microphone: window.directory.microphone, deafened: window.directory.deafened,
                    camera: window.directory.camera, screen: window.directory.sharing, away: false
                }
                const result = [{ key: "local:user", participant: local, kind: "user" }]
                for (const board of window.directory.workspace.activeBoards) {
                    result.push({
                        key: "board:" + board.id, kind: "board", board: board,
                        participant: { id: board.id, local: false, name: board.name, microphone: false,
                            deafened: false, camera: false, screen: false, away: false }
                    })
                }
                for (const person of window.directory.participants)
                    result.push({ key: person.id + ":user", participant: person, kind: "user" })
                if (local.screen && !window.directory.selfScreenHidden)
                    result.push({ key: "local:screen", participant: local, kind: "screen" })
                for (const person of window.directory.participants) {
                    if (person.screen && !window.directory.screenHidden[person.id]) result.push({ key: person.id + ":screen", participant: person, kind: "screen" })
                }
                return result
            }
            readonly property var focusedTile: tiles.find(tile => tile.key === focusedKey)
            readonly property var otherTiles: tiles.filter(tile => tile.key !== focusedKey)
            readonly property int tileColumns: tiles.length <= 1 ? 1 : tiles.length <= 4 ? 2 : tiles.length <= 9 ? 3 : 4
            readonly property bool canOpenRoomMenu: window.joined
                && (window.directory.hasCallLink || window.directory.workspace.canManageRoom)

            function focusTile(key: string) {
                focusedKey = focusedKey === key ? "" : key
            }

            onTilesChanged: {
                if (focusedKey && !tiles.some(tile => tile.key === focusedKey)) focusedKey = ""
            }

            onVisibleChanged: {
                if (!visible) focusedKey = ""
            }

            MobileButton {
                objectName: "blockedCallNotifications"
                visible: window.joined && window.callNotificationsBlocked
                z: 30
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.rightMargin: window.landscape ? callBar.width + 12 : 6
                anchors.topMargin: 3
                round: true
                extent: 34
                symbol: "bell"
                Accessible.name: qsTranslate("DeviceSettings", "Call notifications")
                    + " · " + qsTranslate("PersonalSettings", "Off")
                onClicked: window.directory.openCallNotifications()
                Rectangle {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    width: 9
                    height: 9
                    radius: 5
                    color: window.colors.warning
                }
            }

            RowLayout {
                id: roomChip
                z: 30
                x: 6
                y: 6
                spacing: 4
                width: Math.min(implicitWidth, callScreen.width * 0.55)

                MobileButton {
                    id: roomTitle
                    objectName: "roomNameButton"
                    extent: 24
                    Layout.minimumWidth: 0
                    Layout.maximumWidth: window.joined ? 85 : 132
                    Layout.fillWidth: true
                    round: true
                    quiet: !callScreen.canOpenRoomMenu
                    font.pixelSize: 11
                    horizontalPadding: 8
                    text: window.directory.callRoom
                    Accessible.name: text
                    enabled: callScreen.canOpenRoomMenu
                    onClicked: roomMenu.visible ? roomMenu.close() : roomMenu.open()
                }
                MobileButton {
                    objectName: "roomPeopleButton"
                    visible: window.joined
                    extent: 30
                    font.pixelSize: 11
                    horizontalPadding: 8
                    iconSize: 14
                    symbol: "users"
                    quiet: true
                    highlighted: sidebar.activeTab === "users"
                    text: window.memberCount.toString()
                    Accessible.name: qsTr("People, %1").arg(window.memberCount)
                    onClicked: {
                        roomMenu.close()
                        sidebar.toggle("users")
                    }
                }
            }

            Popup {
                id: roomMenu
                parent: Overlay.overlay
                objectName: "roomActionMenu"
                scale: window.interfaceScale
                transformOrigin: Popup.TopLeft
                x: window.safeInsets.x + roomChip.x * scale
                y: window.safeInsets.y + (roomChip.y + roomChip.height + 5) * scale
                padding: 6
                closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
                focus: true

                background: Rectangle {
                    radius: 12
                    color: window.panel
                    border.color: window.outline
                }

                contentItem: ColumnLayout {
                    spacing: 5

                    MobileButton {
                        objectName: "copyCallLinkButton"
                        visible: window.directory.hasCallLink
                        Layout.fillWidth: true
                        symbol: "link"
                        text: qsTr("Link")
                        extent: 36
                        onClicked: {
                            if (!window.directory.copyCurrentRoomLink()) {
                                window.copyError = qsTr("Could not copy the room link.")
                                copyFeedback.restart()
                            }
                            roomMenu.close()
                        }
                    }
                    MobileButton {
                        visible: window.directory.workspace.canManageRoom
                        Layout.fillWidth: true
                        symbol: "edit"
                        text: qsTr("Lobby settings")
                        extent: 36
                        onClicked: {
                            roomMenu.close()
                            sidebar.openRoomSettings()
                        }
                    }
                }
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.leftMargin: 6
                anchors.rightMargin: window.landscape ? callBar.width + 12 : 6
                anchors.topMargin: window.landscape && window.joined ? 6 : roomChip.height + 8
                anchors.bottomMargin: window.landscape ? 6 : callBar.height + 8
                spacing: 4

                Label {
                    Layout.fillWidth: true
                    visible: window.directory.reconnecting
                    text: qsTr("Lost contact with the server — reconnecting…")
                    color: window.muted
                    wrapMode: Text.Wrap
                }

                Label {
                    Layout.fillWidth: true
                    visible: window.directory.callError.length > 0 || window.copyError.length > 0
                    text: window.directory.callError || window.copyError
                    textFormat: Text.PlainText
                    color: window.danger
                    wrapMode: Text.Wrap
                }

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumHeight: 0

                    GridView {
                        id: people
                        objectName: "participantList"
                        visible: !callScreen.focusedTile && !window.directory.workspace.boardId.length
                        anchors.fill: parent
                        anchors.rightMargin: -8
                        clip: true
                        cellWidth: Math.max(1, Math.floor(width / callScreen.tileColumns))
                        cellHeight: cellWidth
                        model: KeyedRows { id: mobileRows; entries: callScreen.tiles }
                        displaced: TileReflow {}
                        boundsBehavior: Flickable.StopAtBounds

                        delegate: MobileTile {
                            id: compactTile
                            TileArrival { id: arrive; target: compactTile }
                            GridView.onAdd: if (!window.directory.reduceMotion) arrive.start()
                            required property string rowKey
                            entry: mobileRows.byKey[rowKey]
                            width: Math.max(0, people.cellWidth - 8)
                            height: width
                        }

                        ScrollBar.vertical: ScrollBar { }
                    }

                    GridLayout {
                        visible: !!callScreen.focusedTile && !window.directory.workspace.boardId.length
                        anchors.fill: parent
                        columns: window.landscape ? 2 : 1
                        rows: window.landscape ? 1 : 2
                        rowSpacing: 8
                        columnSpacing: 8

                        Loader {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.row: 0
                            Layout.column: 0
                            active: !!callScreen.focusedTile
                            sourceComponent: MobileTile { entry: callScreen.focusedTile }
                        }

                        ListView {
                            Layout.row: window.landscape ? 0 : 1
                            Layout.column: window.landscape ? 1 : 0
                            Layout.fillHeight: window.landscape
                            Layout.fillWidth: !window.landscape
                            Layout.preferredWidth: window.landscape ? Math.min(260, callScreen.width / 2) : -1
                            Layout.preferredHeight: window.landscape ? -1 : 88
                            visible: callScreen.otherTiles.length > 0
                            clip: true
                            model: KeyedRows { id: mobileStrip; entries: callScreen.focusedTile ? callScreen.otherTiles : [] }
                            displaced: TileReflow {}
                            orientation: window.landscape ? ListView.Vertical : ListView.Horizontal
                            spacing: 8
                            boundsBehavior: Flickable.StopAtBounds

                            delegate: MobileTile {
                                id: stripTile
                                TileArrival { id: arrive; target: stripTile }
                                ListView.onAdd: if (!window.directory.reduceMotion) arrive.start()
                                required property string rowKey
                                entry: mobileStrip.byKey[rowKey]
                                width: window.landscape && ListView.view ? ListView.view.width : 116
                                height: window.landscape ? width * 0.65 : (ListView.view ? ListView.view.height : 0)
                            }
                        }
                    }
                }
            }

            Rectangle {
                id: callBar
                objectName: "callControls"
                z: 30
                readonly property int controlCount: window.joined
                    ? 5 + (window.directory.sharing ? 1 : 0) + (window.directory.cameraAvailable ? 1 : 0)
                        + (window.directory.canSwitchCamera ? 1 : 0)
                        + ((window.directory.canShareScreen || window.remoteScreen) ? 1 : 0)
                        + (window.directory.workspace.boardsAvailable ? 1 : 0)
                    : 1
                // Wrap the controls before the touch targets collapse on short
                // landscape displays or when camera and screen actions appear.
                readonly property int availableLength: Math.max(1, window.landscape
                    ? callScreen.height - 26 : callScreen.width - 24)
                readonly property int bands: Math.min(2,
                    Math.ceil(controlCount / Math.max(1, Math.floor((availableLength + 3) / 39))))
                readonly property int perBand: Math.ceil(controlCount / bands)
                readonly property int buttonExtent: Math.min(42, Math.max(1,
                    Math.floor((availableLength + 3) / perBand) - 3))
                readonly property int shortEdge: bands * (buttonExtent + 3) + 9
                x: window.landscape ? callScreen.width - width - 6 : 6
                y: window.landscape ? (callScreen.height - height) / 2 : callScreen.height - height - 8
                width: window.landscape ? shortEdge : Math.max(1, callScreen.width - 12)
                height: window.landscape ? perBand * (buttonExtent + 3) + 9 : shortEdge
                radius: bands === 1 ? 28 : 18
                color: Qt.alpha(window.panel, 0.72)
                border.color: window.outline

                GridLayout {
                    id: callActions
                    anchors.fill: parent
                    anchors.margins: 6
                    flow: window.landscape ? GridLayout.TopToBottom : GridLayout.LeftToRight
                    columns: window.landscape ? callBar.bands : callBar.perBand
                    rows: window.landscape ? callBar.perBand : callBar.bands
                    columnSpacing: 3
                    rowSpacing: 3

                    MobileCallAction {
                        objectName: "microphoneButton"
                        visible: window.joined
                        symbol: window.directory.microphone ? "mic" : "micOff"
                        highlighted: window.directory.microphone
                        Accessible.name: window.directory.microphone ? qsTr("Mute microphone") : qsTr("Turn on microphone")
                        onClicked: window.directory.toggleMicrophone()
                    }
                    MobileCallAction {
                        objectName: "speakerButton"
                        visible: window.joined
                        symbol: window.directory.deafened ? "volumeOff" : "volume"
                        highlighted: !window.directory.deafened
                        Accessible.name: window.directory.deafened ? qsTr("Turn on sound") : qsTr("Turn off sound")
                        onClicked: window.directory.toggleSpeakers()
                    }
                    MobileCallAction {
                        objectName: "screenShareButton"
                        visible: window.joined && window.directory.canShareScreen
                        symbol: window.directory.sharing ? "screen" : "screenOff"
                        highlighted: window.directory.sharing
                        Accessible.name: window.directory.sharing ? qsTr("Stop sharing") : qsTr("Share screen")
                        onClicked: window.toggleScreenSharing()
                    }
                    MobileCallAction {
                        objectName: "screenAudioButton"
                        visible: window.joined && window.directory.sharing
                        symbol: window.directory.screenAudio ? "screenAudio" : "screenAudioOff"
                        highlighted: window.directory.screenAudio
                        Accessible.name: window.directory.screenAudio ? qsTr("Stop sharing audio") : qsTr("Share system audio")
                        onClicked: window.directory.toggleScreenAudio()
                    }
                    MobileCallAction {
                        objectName: "screenViewerButton"
                        visible: window.joined && window.remoteScreen && !window.directory.canShareScreen
                        symbol: "screen"
                        Accessible.name: qsTr("Open shared-screen window")
                        onClicked: window.directory.showScreen()
                    }
                    MobileCallAction {
                        objectName: "cameraButton"
                        visible: window.joined && window.directory.cameraAvailable
                        symbol: window.directory.camera ? "camera" : "cameraOff"
                        highlighted: window.directory.camera
                        Accessible.name: window.directory.camera ? qsTr("Turn off camera") : qsTr("Turn on camera")
                        onClicked: window.directory.toggleCamera()
                    }
                    MobileCallAction {
                        objectName: "switchCameraButton"
                        visible: window.joined && window.directory.canSwitchCamera
                        symbol: "refresh"
                        Accessible.name: qsTr("Switch camera")
                        onClicked: window.directory.switchCamera()
                    }
                    MobileCallAction {
                        objectName: "chatButton"
                        visible: window.joined
                        symbol: "chat"
                        highlighted: sidebar.activeTab === "chat"
                        attention: window.directory.workspace.visitors.length > 0
                        badge: attention ? window.directory.workspace.visitors.length : window.directory.workspace.unread
                        Accessible.name: qsTr("Chat and people")
                        onClicked: sidebar.toggle("chat")
                    }
                    MobileCallAction {
                        objectName: "boardsButton"
                        visible: window.joined && window.directory.workspace.boardsAvailable
                        symbol: "pencil"
                        highlighted: sidebar.activeTab === "boards"
                        badge: window.directory.workspace.boards.length
                        Accessible.name: qsTr("Boards")
                        onClicked: sidebar.toggle("boards")
                    }
                    MobileCallAction {
                        objectName: "callSettingsButton"
                        visible: window.joined
                        symbol: "settings"
                        Accessible.name: qsTr("Settings")
                        onClicked: profileDialog.open()
                    }
                    MobileCallAction {
                        objectName: "leaveRoomButton"
                        destructive: true
                        symbol: "leave"
                        Accessible.name: qsTr("Leave call")
                        onClicked: window.joined ? leaveDialog.open() : window.directory.leaveRoom()
                    }
                }
            }

            CallSidebar {
                id: sidebar
                objectName: "mobileSidebar"
                directory: window.directory
                colors: window.colors
                compact: true
                safeInsets: window.safeInsets
                onSettingsRequested: profileDialog.open()
                z: 20
                x: 6
                y: window.landscape ? Math.min(callScreen.height, 42)
                     : Math.max(6, callBar.y - height - 12)
                width: Math.max(1, callScreen.width - (window.landscape ? callBar.width + 18 : 12))
                height: Math.max(0, window.landscape ? callScreen.height - 48
                        : Math.min(520, callScreen.height * 0.6, callBar.y - 28))
            }
        }
    }

    MobileSheet {
        id: leaveDialog
        objectName: "leaveDialog"
        heading: qsTr("Leave this lobby?")

        RowLayout {
            Layout.fillWidth: true
            MobileButton {
                text: qsTr("Cancel")
                onClicked: leaveDialog.close()
            }
            MobileButton {
                objectName: "confirmLeaveButton"
                text: qsTr("Leave")
                destructive: true
                onClicked: {
                    leaveDialog.close()
                    window.directory.leaveRoom()
                }
            }
            Item { Layout.fillWidth: true }
        }
    }

    component MobileCallAction: MobileButton {
        id: action
        property int badge: 0
        property bool attention: false
        round: true
        extent: callBar.buttonExtent
        iconSize: Math.floor(extent * 0.58)
        Layout.preferredWidth: extent
        Layout.preferredHeight: extent
        Layout.alignment: Qt.AlignCenter

        Rectangle {
            visible: action.badge > 0
            x: action.width - width + 3
            y: -3
            width: Math.max(13, badgeText.implicitWidth + 4)
            height: 13
            radius: 7
            color: action.attention ? window.colors.warning : window.accent

            Label {
                id: badgeText
                anchors.centerIn: parent
                text: action.badge > 99 ? "99+" : action.badge.toString()
                color: action.attention ? "#1a1200" : window.colors.accentText
                font.pixelSize: 9
                font.bold: true
            }
        }
    }

    component TileArrival: NumberAnimation {
        property: "opacity"
        from: 0.4; to: 1; duration: 110; easing.type: Easing.OutCubic
    }
    component TileReflow: Transition {
        enabled: !window.directory.reduceMotion
        NumberAnimation { properties: "x,y"; duration: 125; easing.type: Easing.OutCubic }
    }

    component MobileTile: CallTile {
        id: tile
        required property var entry
        objectName: entry ? "mobileTile:" + entry.key : ""
        directory: window.directory
        participant: entry ? entry.participant : ({})
        kind: entry ? entry.kind : "user"
        boardInfo: entry?.board ?? null
        focusedTile: !!entry && callScreen.focusedKey === entry.key
        colors: window.colors
        compact: true
        viewerAvailable: !board && !participant.local && (kind === "screen"
                         || (!!participant.camera && window.directory.canViewCameras))
        onTileActivated: {
            if (entry?.board) window.directory.workspace.openBoard(entry.board.id, "")
            else if (entry) callScreen.focusTile(entry.key)
        }
        onBoardFocusRequested: if (entry) callScreen.focusTile(entry.key)
        onViewerRequested: {
            if (!entry || !viewerAvailable) return
            if (kind === "screen") window.directory.showScreen(participant.id)
            else window.directory.showCamera(participant.id)
        }
    }
}
