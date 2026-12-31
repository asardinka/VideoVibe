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
    AccountDialog { id: accountDialog; directory: window.directory }
    onActiveChanged: {
        if (active && !inRoom && !accountDialog.visible && !profile.showing && !serverDialog.visible
                && !joinDialog.visible && !createDialog.visible) directory.refreshAccount()
    }
    UpdateNotice { directory: window.directory; updates: window.updater }
    Component.onCompleted: directory.watchHotkeyWindow(window)
    InviteDialog { directory: window.directory; joinForm: joinDialog; callActive: window.directory.callState !== LobbyDirectory.NoCall; otherForms: [accountDialog, serverDialog, createDialog, profile.item] }
    readonly property real interfaceScale: directory.interfaceScale
    WindowViewport {
        id: viewport
        objectName: "windowViewport"
        requested: Qt.size(window.width, window.height)
        coalesce: window.useWindowsFrame && window.visibility === Window.Windowed
    }
    readonly property real layoutWidth: viewport.current.width / interfaceScale
    readonly property real layoutHeight: (viewport.current.height - captionHeight) / interfaceScale
    readonly property bool narrow: layoutWidth < 560
    readonly property bool compactHall: layoutWidth <= 760
    readonly property bool compactCall: layoutWidth <= 640 || layoutHeight <= 500
    readonly property bool landscapeCall: layoutWidth > layoutHeight && layoutHeight <= 500
    readonly property bool inRoom: directory.callState !== LobbyDirectory.NoCall && !directory.waitingAdmission
    readonly property bool connected: directory.callState === LobbyDirectory.InCall
    readonly property int gutter: compactHall ? 12 : 16
    readonly property int controlHeight: 35
    readonly property var colors: directory.appearance
    readonly property color backdrop: colors.backdrop
    readonly property color foreground: colors.foreground
    readonly property color muted: colors.muted
    readonly property color panel: colors.panel
    readonly property color raised: colors.raised
    readonly property color outline: colors.outline
    readonly property color accent: colors.accent
    readonly property color accentText: colors.accentText
    readonly property color focusRing: colors.focusRing
    readonly property color danger: colors.danger
    readonly property var visibleRooms: {
        const query = search.text.trim().toLocaleLowerCase()
        return directory.rooms.filter(room => (!openOnly.checked || !room.locked)
            && room.name.toLocaleLowerCase().includes(query))
            .sort((a, b) => b.members - a.members || a.name.localeCompare(b.name))
    }
    readonly property var sidebarItem: sidebarLoader.item
    readonly property string activeSidebarTab: sidebarItem ? sidebarItem.activeTab : ""
    property real sidebarWidth: 320

    function toggleSidebar(tab: string) {
        if (sidebarLoader.item) sidebarLoader.item.toggle(tab)
    }

    function closeSidebar() {
        if (sidebarLoader.item) sidebarLoader.item.close()
    }

    function openRoomSettings() {
        if (sidebarLoader.item) sidebarLoader.item.openRoomSettings()
    }

    readonly property bool useWindowsFrame: Qt.platform.os === "windows"
    readonly property int captionHeight: useWindowsFrame && visibility !== Window.FullScreen ? 34 : 0
    readonly property int captionButtonWidth: 46
    readonly property int captionIconWidth: 36
    property var windowMenuAction: null
    property string captionHover: ""
    flags: useWindowsFrame
        ? Qt.Window | Qt.FramelessWindowHint | Qt.WindowSystemMenuHint | Qt.WindowMinMaxButtonsHint | Qt.WindowCloseButtonHint
        : Qt.Window
    header: WindowsTitleBar {
        objectName: "windowsTitleBar"
        visible: window.captionHeight > 0
        height: window.captionHeight
        host: window
        colors: window.colors
        iconWidth: window.captionIconWidth
        buttonWidth: window.captionButtonWidth
        menuAction: window.windowMenuAction
        captionHover: window.captionHover
    }

    width: 1100
    height: 720
    minimumWidth: 315
    minimumHeight: 340
    visible: true
    title: "VideoVibe"
    color: backdrop
    font.family: "Segoe UI"
    palette.window: panel
    palette.windowText: foreground
    palette.text: foreground
    palette.base: backdrop
    palette.button: raised
    palette.buttonText: foreground
    palette.highlight: accent
    palette.highlightedText: accentText
    palette.mid: outline

    component ActionButton: WebButton { colors: window.colors }

    component CallButton: ActionButton {
        id: control
        property int badge: 0
        property bool attention: false
        iconOnly: true
        round: true
        buttonHeight: callBar.buttonExtent
        glyphSize: window.compactCall ? Math.floor(buttonHeight * 0.58) : 21
        Layout.alignment: Qt.AlignCenter
        Label {
            anchors.top: parent.top
            anchors.right: parent.right
            visible: control.badge > 0
            text: control.badge > 99 ? "99+" : control.badge
            color: control.attention ? "#1a1200" : window.accentText
            font.pixelSize: 10
            font.bold: true
            leftPadding: 4
            rightPadding: 4
            width: Math.max(16, implicitWidth)
            height: 16
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            background: Rectangle { radius: 8; color: control.attention ? window.colors.warning : window.accent }
        }
    }

    component CardDialog: Dialog {
        id: card
        property Item form
        parent: Overlay.overlay
        anchors.centerIn: parent
        modal: true
        focus: true
        scale: window.interfaceScale
        width: Math.min(420, window.layoutWidth * 0.92)
        height: Math.min(implicitHeight, Math.max(0, window.layoutHeight - 16))
        padding: window.narrow ? 18 : 29
        background: Rectangle { radius: 14; color: window.panel; border.color: window.outline }
        Overlay.modal: Rectangle { color: "#99000000" }
        header: Label {
            text: card.title
            textFormat: Text.PlainText
            color: window.foreground
            font.pixelSize: 23
            font.bold: true
            leftPadding: card.padding
            rightPadding: card.padding
            topPadding: card.padding
            wrapMode: Text.Wrap
        }
        contentItem: Flickable {
            id: scroll
            implicitHeight: card.form ? card.form.implicitHeight : 0
            contentWidth: width
            contentHeight: implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { }
        }
        onAboutToShow: scroll.contentY = 0
        Component.onCompleted: {
            if (form) form.parent = scroll.contentItem
        }
        Binding {
            target: card.form
            property: "width"
            // The hidden Flickable still has its initial width at open time.
            // Size the form from the dialog so its first hit targets are final.
            value: card.availableWidth
            when: !!card.form
        }
    }

    component AddressField: TextField {
        id: field
        property string glyph
        implicitHeight: 37
        leftPadding: glyph.length ? 34 : 11
        rightPadding: 12
        font.pixelSize: 15
        color: window.foreground
        placeholderTextColor: window.muted

        background: Rectangle {
            radius: 8
            color: window.backdrop
            border.width: field.activeFocus ? 2 : 1
            border.color: field.activeFocus ? window.focusRing : window.outline
        }
        WebIcon {
            anchors.left: parent.left
            anchors.leftMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            visible: field.glyph.length > 0
            name: field.glyph
            width: 16
            height: 16
            ink: window.muted
        }
    }

    ServerPicker {
        id: serverDialog
        directory: window.directory
        safeInsets: Qt.rect(0, window.captionHeight, 0, 0)
        onSelected: {
            search.clear()
            openOnly.checked = false
        }
    }

    CardDialog {
        id: joinDialog
        objectName: "joinRoomDialog"
        property var room
        readonly property bool locked: LobbyAccess.requiresAdmission(room, window.directory.account)
        title: room ? qsTr("Join %1").arg(room.name) : ""
        modal: true
        anchors.centerIn: Overlay.overlay
        width: Math.min(window.layoutWidth * 0.92, 420)
        onClosed: {
            if (window.directory.waitingAdmission) window.directory.leaveRoom()
            password.clear()
            room = undefined
        }
        onAboutToShow: nickname.text = window.directory.nickname
        onOpened: {
            if (locked && nickname.text.length) startAdmission()
            const field = nickname.text.length && password.visible ? password : nickname
            field.forceActiveFocus()
        }

        function startAdmission() {
            if (locked && nickname.text.trim().length && !window.directory.waitingAdmission)
                window.directory.requestAdmission(room.id, nickname.text)
        }

        function join() {
            if (!room || !nickname.text.trim().length) return
            if (locked) {
                if (!password.text.length) return
                startAdmission()
                window.directory.submitAdmissionPassword(password.text)
                password.clear()
                return
            }
            window.directory.joinRoom(room.id, nickname.text, password.text)
            close()
        }

        form: ColumnLayout {
            spacing: 10

            AddressField {
                id: nickname
                Layout.fillWidth: true
                visible: !window.directory.waitingAdmission
                placeholderText: qsTr("Your name")
                Accessible.name: placeholderText
                maximumLength: 40
                onAccepted: if (password.visible) password.forceActiveFocus(); else joinDialog.join()
            }
            AddressField {
                id: password
                visible: joinDialog.locked
                Layout.fillWidth: true
                placeholderText: qsTr("Room password")
                Accessible.name: placeholderText
                echoMode: TextInput.Password
                onAccepted: joinDialog.join()
            }
            WaitPulse {
                directory: window.directory
                pending: joinDialog.locked && window.directory.waitingAdmission
                Layout.alignment: Qt.AlignHCenter
            }
            Label {
                Layout.fillWidth: true
                visible: joinDialog.locked && (window.directory.waitingAdmission || window.directory.callError.length > 0)
                text: window.directory.callError || qsTr("Waiting for the room owner…")
                color: window.directory.callError.length ? window.danger : window.muted
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
            }
            ActionButton {
                visible: joinDialog.locked && !window.directory.waitingAdmission
                enabled: nickname.text.trim().length > 0
                text: qsTr("Request admission")
                onClicked: joinDialog.startAdmission()
            }
            RowLayout {
                spacing: 10
                ActionButton { text: qsTr("Cancel"); onClicked: joinDialog.close() }
                ActionButton {
                    text: qsTr("Join call")
                    enabled: !!joinDialog.room && nickname.text.trim().length > 0 && (!joinDialog.locked || password.text.length > 0)
                    highlighted: true
                    onClicked: joinDialog.join()
                }
            }
        }
    }

    CardDialog {
        id: shareDialog
        objectName: "screenShareDialog"
        z: 6
        title: qsTr("Screen sharing")
        width: Math.min(window.layoutWidth - 24, 510)
        padding: window.narrow ? 14 : 20
        footer: RowLayout {
            spacing: 8
            Item { Layout.fillWidth: true }
            WebButton {
                colors: window.colors
                text: qsTr("Cancel")
                plain: true
                buttonHeight: 40
                onClicked: shareDialog.reject()
                Layout.bottomMargin: shareDialog.padding
            }
            WebButton {
                objectName: "startScreenShare"
                enabled: displays.currentIndex >= 0 && window.connected && !window.directory.sharing
                colors: window.colors
                text: qsTr("Share screen")
                glyph: window.layoutWidth < 360 ? "" : "screen"
                highlighted: true
                buttonHeight: 40
                horizontalInset: window.narrow ? 10 : 16
                Layout.rightMargin: shareDialog.padding
                Layout.bottomMargin: shareDialog.padding
                onClicked: shareDialog.accept()
            }
        }
        property string thumbnail: ""
        property bool previewFailed: false
        property bool loading: false
        function clearPreview() {
            thumbnail = ""
            previewFailed = false
            loading = false
        }
        property int snapshot: 0
        function refreshSources() {
            ++snapshot
            clearPreview()
            displays.model = window.directory.screenSources()
            displays.currentIndex = displays.count > 0 ? 0 : -1
        }
        component Choice: ComboBox {
            id: choice
            required property string glyph
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            hoverEnabled: true
            implicitHeight: 42
            delegate: ItemDelegate {
                id: option
                required property int index
                objectName: choice.objectName + "Option" + index
                width: options.width
                height: 38
                padding: 0
                hoverEnabled: true
                highlighted: choice.highlightedIndex === index
                readonly property bool chosen: choice.currentIndex === index
                text: choice.textAt(index)
                Accessible.name: text
                background: Rectangle {
                    radius: 7
                    color: option.down ? Qt.alpha(window.accent, 0.26)
                        : option.hovered || option.highlighted ? window.colors.buttonHover
                        : option.chosen ? Qt.alpha(window.accent, 0.12) : "transparent"
                }
                contentItem: RowLayout {
                    spacing: 9
                    WebIcon {
                        Layout.leftMargin: 10
                        implicitWidth: 16
                        implicitHeight: 16
                        name: choice.glyph
                        ink: option.chosen ? window.accent : window.muted
                    }
                    Label {
                        id: optionTitle
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        text: option.text
                        color: window.foreground
                        font.pixelSize: 13
                        textFormat: Text.PlainText
                        elide: Text.ElideMiddle
                    }
                    WebIcon {
                        Layout.rightMargin: 13
                        implicitWidth: 16
                        implicitHeight: 16
                        name: "check"
                        opacity: option.chosen ? 1 : 0
                        ink: window.accent
                    }
                }
                ToolTip.visible: hovered && optionTitle.truncated
                ToolTip.delay: 550
                ToolTip.text: text
            }
            popup: Popup {
                id: optionsPopup
                objectName: choice.objectName + "Popup"
                y: choice.height + 5
                width: choice.width
                padding: 5
                margins: 8
                topMargin: window.captionHeight + 4
                implicitHeight: Math.min(options.contentHeight + 2 * padding,
                    Math.max(50, Math.min(238, window.layoutHeight * 0.48)))
                background: Rectangle {
                    radius: 11
                    color: window.panel
                    border.color: window.outline
                }
                contentItem: ListView {
                    id: options
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: optionsPopup.visible ? choice.delegateModel : null
                    currentIndex: choice.highlightedIndex
                    highlightMoveDuration: 0
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                }
                onOpened: options.positionViewAtIndex(choice.currentIndex, ListView.Contain)
            }
            leftPadding: 38
            rightPadding: 32
            background: Rectangle {
                radius: 10
                color: window.backdrop
                border.width: choice.visualFocus ? 2 : 1
                border.color: choice.visualFocus || choice.down ? window.accent : window.outline
                WebIcon {
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: 17; height: 17
                    name: choice.glyph
                    ink: window.muted
                }
            }
            indicator: WebIcon {
                x: choice.width - width - 12
                y: (choice.height - height) / 2
                width: 15; height: 15
                name: "chevron"
                rotation: choice.down ? -90 : 90
                ink: window.muted
            }
            contentItem: Label {
                text: choice.displayText
                textFormat: Text.PlainText
                verticalAlignment: Text.AlignVCenter
                color: choice.enabled ? window.foreground : window.muted
                font.pixelSize: 13
                elide: Text.ElideMiddle
                ToolTip.visible: choice.hovered && truncated
                ToolTip.text: text
            }
        }
        onAccepted: if (window.connected && !window.directory.sharing && displays.currentIndex >= 0)
            window.directory.shareScreen(displays.currentIndex)
        onClosed: {
            clearPreview()
            displays.model = []
        }

        onOpened: {
            form.ensurePolished()
            sourceTabs.ensurePolished()
        }
        form: ColumnLayout {
            spacing: 12
            ShareSourceTabs {
                id: sourceTabs
                directory: window.directory
                onSelected: shareDialog.refreshSources()
            }
            RowLayout {
                Layout.fillWidth: true
                Choice {
                    id: displays
                    objectName: "screenPickerList"
                    glyph: window.directory.shareApplication ? "dockLeft" : "screen"
                    enabled: count > 0
                    Accessible.name: window.directory.shareApplication ? qsTr("Application window") : qsTr("Entire screen")
                    displayText: count > 0 ? currentText : window.directory.shareApplication
                        ? qsTr("No available windows") : qsTr("No available displays")
                    onCurrentIndexChanged: shareDialog.clearPreview()
                }
                WebButton {
                    colors: window.colors
                    iconOnly: true
                    glyph: "refresh"
                    plain: true
                    buttonHeight: 40
                    text: qsTr("Refresh sources")
                    onClicked: shareDialog.refreshSources()
                }
            }
            Rectangle {
                visible: displays.count > 0
                Layout.fillWidth: true
                implicitHeight: shareDialog.thumbnail.length ? Math.max(110, Math.min(258, window.layoutHeight * 0.32))
                                                         : Math.min(120, Math.max(76, window.layoutHeight * 0.18))
                color: window.backdrop
                radius: 12
                border.color: window.outline
                Image {
                    anchors.fill: parent
                    anchors.margins: 4
                    source: shareDialog.thumbnail
                    fillMode: Image.PreserveAspectFit
                    cache: false
                }
                WebButton {
                    anchors.centerIn: parent
                    visible: !shareDialog.thumbnail.length
                    enabled: !shareDialog.loading && displays.currentIndex >= 0
                    colors: window.colors
                    glyph: "eye"
                    buttonHeight: 38
                    text: shareDialog.loading ? qsTr("Loading…") : qsTr("Preview")
                    onClicked: {
                        const source = displays.currentIndex
                        const snapshot = shareDialog.snapshot
                        shareDialog.loading = true
                        Qt.callLater(() => {
                            if (!shareDialog.visible || !shareDialog.loading || shareDialog.snapshot !== snapshot || displays.currentIndex !== source) return
                            const image = window.directory.screenPreview(source)
                            if (!shareDialog.visible || shareDialog.snapshot !== snapshot || displays.currentIndex !== source) return
                            shareDialog.thumbnail = image
                            shareDialog.previewFailed = image.length === 0
                            shareDialog.loading = false
                        })
                    }
                }
            }
            Label {
                visible: shareDialog.previewFailed
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                color: window.colors.danger
                text: qsTr("Preview unavailable. Restore the window or choose another source.")
            }
            Label {
                Layout.fillWidth: true
                text: qsTr("Screen quality")
                color: window.foreground
                font.pixelSize: 13
                font.weight: Font.DemiBold
                Layout.bottomMargin: -6
            }
            Choice {
                objectName: "screenQualityChoice"
                glyph: "resize"
                Accessible.name: qsTr("Screen quality")
                textRole: "name"
                valueRole: "id"
                model: [
                    { name: qsTr("Standard · 1080p, up to 60 fps"), id: "basic" },
                    { name: qsTr("Slides · 1080p, up to 15 fps"), id: "economy" },
                    { name: qsTr("Maximum · 2160p, up to 60 fps"), id: "max" }
                ]
                currentIndex: window.directory.shareQuality === "max" ? 2 : window.directory.shareQuality === "economy" ? 1 : 0
                onActivated: window.directory.shareQuality = String(currentValue)
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                WebIcon {
                    Layout.alignment: Qt.AlignTop
                    implicitWidth: 16; implicitHeight: 16
                    ink: window.muted
                    name: "screenAudioOff"
                }
                Label {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    wrapMode: Text.Wrap
                    text: qsTr("Starts without audio. Enabling system audio can include sounds from other windows.")
                    color: window.muted
                    font.pixelSize: 12
                }
            }
        }
    }

    Shortcut {
        sequence: "Escape"
        enabled: window.connected && !profile.showing && !leaveDialog.visible && !shareDialog.visible
                 && !window.directory.workspace.boardId.length && !window.activeSidebarTab.length
                 && !!stageLoader.item && stageLoader.item.focusKey.length > 0
        autoRepeat: false
        onActivated: stageLoader.item.focusKey = ""
    }

    Loader {
        id: profile
        active: false
        readonly property bool showing: item?.visible ?? false
        function open() {
            active = true
            item?.open()
        }
        function unload() {
            if (!showing) active = false
        }
        sourceComponent: PersonalSettings {
            objectName: "settingsDialog"
            directory: window.directory
            compact: window.compactCall
            z: 5
            onShareRequested: { close(); window.toggleShare() }
            onClosed: Qt.callLater(profile.unload)
        }
    }

    CardDialog {
        id: createDialog
        objectName: "createRoomDialog"
        title: qsTr("New lobby")
        modal: true
        focus: true
        width: Math.min(window.layoutWidth - 24, 420)
        anchors.centerIn: Overlay.overlay
        property bool submitted: false
        closePolicy: window.directory.creatingRoom ? Popup.NoAutoClose : Popup.CloseOnEscape | Popup.CloseOnPressOutside
        onAboutToShow: {
            submitted = false
            creator.text = window.directory.nickname
            newName.clear()
            newPassword.clear()
            persistent.checked = false
        }
        onOpened: (creator.visible ? creator : newName).forceActiveFocus()
        onClosed: newPassword.clear()

        function create() {
            if (!createButton.enabled) return
            submitted = true
            window.directory.nickname = creator.text
            window.directory.createRoom(newName.text, newPassword.text, persistent.checked)
        }

        form: ColumnLayout {
            spacing: 8
            AddressField {
                id: creator
                visible: !window.directory.nickname.length
                Layout.fillWidth: true
                placeholderText: qsTr("Your name")
                Accessible.name: placeholderText
                maximumLength: 40
                onAccepted: newName.forceActiveFocus()
            }
            AddressField {
                id: newName
                Layout.fillWidth: true
                placeholderText: qsTr("Room name")
                Accessible.name: placeholderText
                maximumLength: 60
                enabled: !window.directory.creatingRoom
                onAccepted: createDialog.create()
            }
            AddressField {
                id: newPassword
                Layout.fillWidth: true
                placeholderText: qsTr("Password (optional)")
                Accessible.name: placeholderText
                echoMode: TextInput.Password
                enabled: !window.directory.creatingRoom
                onAccepted: createDialog.create()
            }
            CheckBox {
                id: persistent
                visible: window.directory.persistentRooms
                enabled: !window.directory.creatingRoom
                text: qsTr("Persistent lobby")
            }
            Label {
                visible: createDialog.submitted && window.directory.createError.length > 0
                Layout.fillWidth: true
                text: window.directory.createError
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: window.danger
            }
            RowLayout {
                spacing: 10
                ActionButton { text: qsTr("Cancel"); enabled: !window.directory.creatingRoom; onClicked: createDialog.close() }
                ActionButton {
                    id: createButton
                    text: window.directory.creatingRoom ? qsTr("Creating…") : qsTr("Create and join")
                    enabled: window.directory.canCreate && !window.directory.creatingRoom
                        && newName.text.trim().length > 0 && creator.text.trim().length > 0
                    highlighted: true
                    onClicked: createDialog.create()
                }
            }
        }
    }

    CardDialog {
        id: leaveDialog
        title: qsTr("Leave the call?")
        form: RowLayout {
            spacing: 10
            Item { Layout.fillWidth: true }
            ActionButton { text: qsTr("Cancel"); onClicked: leaveDialog.close() }
            ActionButton {
                objectName: "confirmLeaveButton"
                text: qsTr("Leave")
                highlighted: true
                onClicked: { leaveDialog.close(); window.directory.leaveRoom() }
            }
        }
    }

    function toggleShare() {
        if (directory.sharing) directory.stopSharing()
        else {
            if (shareDialog.visible) return
            shareDialog.refreshSources()
            shareDialog.open()
        }
    }

    function copyCallLink() {
        if (directory.copyCurrentRoomLink()) {
            roomLink.copied = true
            copyReset.restart()
        }
    }

    Connections {
        target: window.directory
        function onCallChanged() {
            if (window.inRoom && createDialog.visible) createDialog.close()
            if (window.connected && joinDialog.visible) joinDialog.close()
            if (!window.inRoom) {
                leaveDialog.close()
                shareDialog.close()
                compactRoomMenu.close()
            }
        }
        function onScreenSharePickerRequested() {
            if (!window.connected || window.directory.sharing) return
            window.toggleShare()
        }
    }

    ColumnLayout {
        width: window.layoutWidth
        height: window.layoutHeight
        transformOrigin: Item.TopLeft
        scale: window.interfaceScale
        spacing: 0

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: window.inRoom ? 56 : viewport.current.width > 640 ? 60 : 52
            visible: !window.inRoom || !window.compactCall
            color: window.panel
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: window.outline }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: window.gutter
                anchors.rightMargin: window.gutter
                spacing: 14
                ColumnLayout {
                    Layout.minimumWidth: 0
                    Layout.maximumWidth: Math.max(80, parent.width * 0.62)
                    spacing: 0
                    Label {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        text: window.inRoom ? window.directory.callRoom : window.useWindowsFrame
                            ? (window.directory.server || window.directory.defaultServer).replace(/^https?:\/\//, "").replace(/\/$/, "")
                            : "VideoVibe"
                        textFormat: Text.PlainText
                        font.pixelSize: 18
                        font.bold: true
                        color: window.foreground
                        elide: Text.ElideRight
                    }
                    Label {
                        objectName: "lobbyVersion"
                        visible: !window.inRoom && text.length > 0
                        opacity: serverDialog.visible ? 0 : 1
                        text: serverDialog.versionLabel
                        textFormat: Text.PlainText
                        font.pixelSize: 11
                        color: window.muted
                    }
                }
                ActionButton {
                    visible: window.inRoom && window.directory.workspace.canManageRoom
                    text: qsTr("Room settings")
                    glyph: "edit"
                    iconOnly: true
                    onClicked: window.openRoomSettings()
                }
                Item { Layout.fillWidth: true }
                Label {
                    visible: !window.narrow && !window.inRoom
                    Layout.maximumWidth: 150
                    text: window.directory.nickname
                    textFormat: Text.PlainText
                    color: window.muted
                    elide: Text.ElideRight
                    font.pixelSize: 14
                }
                ActionButton {
                    objectName: "accountButton"
                    visible: !window.inRoom && window.directory.account.available
                    enabled: !window.directory.creatingRoom
                    text: window.directory.account.username ? "@" + window.directory.account.username
                         : window.directory.language === "ru" ? "Аккаунт сервера" : "Server account"
                    glyph: "users"
                    iconOnly: true
                    highlighted: !!window.directory.account.username
                    onClicked: accountDialog.open()
                }
                ActionButton {
                    objectName: "changeServerButton"
                    visible: !window.inRoom
                    text: qsTr("Change server")
                    glyph: "globe"
                    iconOnly: true
                    ToolTip.text: window.directory.server || window.directory.defaultServer
                    ToolTip.visible: hovered || visualFocus
                    onClicked: serverDialog.open()
                }
                ActionButton {
                    objectName: "settingsButton"
                    visible: !window.inRoom
                    text: qsTr("Settings")
                    glyph: "settings"
                    iconOnly: true
                    onClicked: profile.open()
                }
                ActionButton {
                    id: roomLink
                    visible: window.connected && window.directory.hasCallLink
                    property bool copied: false
                    text: copied ? qsTr("Link copied") : qsTr("Link")
                    glyph: copied ? "check" : "link"
                    iconOnly: window.narrow
                    onClicked: window.copyCallLink()
                    Timer { id: copyReset; interval: 1500; onTriggered: roomLink.copied = false }
                }
                ActionButton {
                    objectName: "participantsButton"
                    visible: window.inRoom
                    text: (window.directory.participants.length + 1).toString()
                    glyph: "users"
                    plain: true
                    enabled: window.connected
                    ink: window.activeSidebarTab === "users" ? window.accent : window.muted
                    Accessible.name: qsTr("Participants")
                    onClicked: window.toggleSidebar("users")
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: window.gutter
            Layout.topMargin: window.compactHall ? 8 : 12
            visible: !window.inRoom
            spacing: 0

            GridLayout {
                Layout.fillWidth: true
                columns: window.compactHall ? 1 : 2
                rowSpacing: 8
                columnSpacing: 8
                Layout.bottomMargin: window.compactHall ? 8 : 12

                RowLayout {
                    spacing: 8
                    ActionButton {
                        objectName: "createRoomButton"
                        text: qsTr("New lobby")
                        glyph: "plus"
                        horizontalInset: window.layoutWidth <= 285 ? 7 : 17
                        highlighted: true
                        enabled: window.directory.canCreate
                        onClicked: createDialog.open()
                    }
                    ActionButton {
                        objectName: "refreshButton"
                        text: qsTr("Refresh")
                        glyph: "refresh"
                        horizontalInset: window.layoutWidth <= 285 ? 7 : 17
                        enabled: window.directory.state === LobbyDirectory.Ready
                        onClicked: window.directory.refresh()
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    AddressField {
                        id: search
                        objectName: "roomSearch"
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        placeholderText: qsTr("Search lobbies by name…")
                        Accessible.name: qsTr("Search lobbies")
                        glyph: "search"
                    }
                    CheckBox {
                        id: openOnly
                        objectName: "openOnlyFilter"
                        text: qsTr("open only")
                        font.pixelSize: 14
                        leftPadding: 21
                        rightPadding: 0
                        indicator: Rectangle {
                            width: 13
                            height: 13
                            anchors.verticalCenter: parent.verticalCenter
                            radius: 2
                            color: openOnly.checked ? window.accent : window.raised
                            border.color: openOnly.visualFocus ? window.focusRing : window.muted
                            WebIcon {
                                anchors.centerIn: parent
                                visible: openOnly.checked
                                name: "check"
                                width: 12
                                height: width
                                ink: window.accentText
                            }
                        }
                        contentItem: Label {
                            text: openOnly.text
                            color: window.muted
                            font: openOnly.font
                            verticalAlignment: Text.AlignVCenter
                        }
                    }
                }
            }

            Label {
                id: roomStatus
                objectName: "roomStatus"
                Layout.fillWidth: true
                Layout.topMargin: 28
                visible: text.length > 0
                horizontalAlignment: Text.AlignHCenter
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: window.directory.state === LobbyDirectory.Failed ? window.danger : window.muted
                font.pixelSize: 14
                text: {
                    switch (window.directory.state) {
                    case LobbyDirectory.Idle: return qsTr("Choose a server to see its rooms.")
                    case LobbyDirectory.Connecting: return qsTr("Connecting…")
                    case LobbyDirectory.Loading: return window.directory.rooms.length ? "" : qsTr("Loading rooms…")
                    case LobbyDirectory.Failed: return window.directory.error
                    case LobbyDirectory.Ready:
                        if (!window.directory.rooms.length) return qsTr("No active rooms.")
                        return window.visibleRooms.length ? "" : qsTr("Nothing found.")
                    }
                    return ""
                }
            }
            ActionButton {
                objectName: "retryButton"
                visible: window.directory.state === LobbyDirectory.Failed
                Layout.alignment: Qt.AlignHCenter
                text: qsTr("Try again")
                highlighted: true
                onClicked: window.directory.retry()
            }
            Label {
                visible: !joinDialog.visible && window.directory.callError.length > 0
                Layout.fillWidth: true
                text: window.directory.callError
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: window.danger
            }

            GridView {
                id: roomList
                objectName: "roomList"
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: 0
                clip: true
                readonly property int gap: window.compactHall ? 6 : 8
                Layout.rightMargin: window.compactHall ? 0 : -gap
                cellWidth: Math.max(1, width / (window.compactHall ? 1 : 2))
                cellHeight: (window.compactHall ? 68 : 78) + gap
                model: window.visibleRooms
                ScrollBar.vertical: ScrollBar {}

                delegate: LobbyCard {
                    id: roomCard
                    required property var modelData
                    room: modelData
                    colors: window.colors
                    compact: window.compactHall
                    joinEnabled: window.directory.canJoin && !window.directory.creatingRoom
                    width: Math.max(0, roomList.cellWidth - (compact ? 0 : roomList.gap))
                    onJoinRequested: {
                        if (window.directory.nickname.length && !LobbyAccess.requiresAdmission(modelData, window.directory.account)) {
                            window.directory.joinRoom(modelData.id, window.directory.nickname, "")
                        } else {
                            joinDialog.room = modelData
                            joinDialog.open()
                        }
                    }
                    onCopyRequested: {
                        if (window.directory.copyRoomLink(modelData.id)) {
                            copied = true
                            roomCardCopyReset.restart()
                        }
                    }
                    Timer { id: roomCardCopyReset; interval: 1700; onTriggered: roomCard.copied = false }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 34
            visible: window.inRoom && window.directory.reconnecting
            color: window.panel
            WaitPulse {
                anchors.centerIn: parent
                directory: window.directory
                text: qsTr("Reconnecting…")
                pending: window.directory.reconnecting
            }
        }

        Item {
            id: callBody
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: window.inRoom

            RowLayout {
                id: compactRoom
                x: 6
                y: 6
                z: 30
                visible: window.compactCall
                spacing: 4
                width: Math.min(implicitWidth, callBody.width * 0.55)

                ActionButton {
                    objectName: "roomNameButton"
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    Layout.maximumWidth: 85
                    text: window.directory.callRoom
                    buttonHeight: 24
                    textSize: 11
                    horizontalInset: 8
                    round: true
                    enabled: window.connected && (window.directory.hasCallLink || window.directory.workspace.canManageRoom)
                    onClicked: compactRoomMenu.visible ? compactRoomMenu.close() : compactRoomMenu.open()
                }
                ActionButton {
                    objectName: "compactParticipantsButton"
                    visible: window.connected
                    text: (window.directory.participants.length + 1).toString()
                    Accessible.name: qsTr("People, %1").arg(text)
                    glyph: "users"
                    glyphSize: 14
                    buttonHeight: 30
                    horizontalInset: 7
                    textSize: 11
                    round: true
                    plain: true
                    highlighted: window.activeSidebarTab === "users"
                    onClicked: window.toggleSidebar("users")
                }
            }

            Popup {
                id: compactRoomMenu
                parent: Overlay.overlay
                scale: window.interfaceScale
                transformOrigin: Popup.TopLeft
                x: compactRoom.mapToItem(parent, 0, 0).x
                y: compactRoom.mapToItem(parent, 0, compactRoom.height + 5).y
                focus: true
                padding: 6
                closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
                background: Rectangle { radius: 12; color: window.panel; border.color: window.outline }
                contentItem: ColumnLayout {
                    spacing: 5
                    ActionButton {
                        Layout.fillWidth: true
                        visible: window.directory.hasCallLink
                        text: roomLink.text
                        glyph: roomLink.glyph
                        onClicked: { window.copyCallLink(); compactRoomMenu.close() }
                    }
                    ActionButton {
                        Layout.fillWidth: true
                        visible: window.directory.workspace.canManageRoom
                        text: qsTr("Lobby settings")
                        glyph: "edit"
                        onClicked: { compactRoomMenu.close(); window.openRoomSettings() }
                    }
                }
            }

            WaitPulse {
                anchors.centerIn: parent
                directory: window.directory
                pending: window.inRoom && !window.connected
                text: qsTr("Joining…")
            }

            RowLayout {
                anchors.fill: parent
                anchors.topMargin: window.compactCall && !window.landscapeCall ? 38 : 0
                anchors.rightMargin: window.landscapeCall ? callBar.width + 10 : 0
                anchors.bottomMargin: window.compactCall && !window.landscapeCall ? callBar.height + 8 : 0
                spacing: 0
                layoutDirection: window.directory.chatSide === "left" ? Qt.RightToLeft : Qt.LeftToRight
                visible: window.connected

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumWidth: 0
                    Loader {
                        id: stageLoader
                        anchors.fill: parent
                        anchors.margins: 8
                        active: window.connected
                        sourceComponent: CallStage {
                            resizing: viewport.running
                            directory: window.directory
                            colors: window.colors
                            compact: window.compactCall
                        }
                    }
                }

                Item {
                    id: dockedSidebar
                    Layout.fillHeight: true
                    Layout.minimumWidth: 0
                    Layout.preferredWidth: Math.max(0, Math.min(window.sidebarWidth, callBody.width - 240))
                    visible: !window.compactCall && window.activeSidebarTab.length > 0
                    MouseArea {
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        x: window.directory.chatSide === "left" ? parent.width - 3 : -3
                        width: 6
                        z: 2
                        hoverEnabled: true
                        cursorShape: Qt.SizeHorCursor
                        onPositionChanged: mouse => {
                            if (pressed) {
                                const position = mapToItem(callBody, mouse.x, mouse.y).x
                                const requested = window.directory.chatSide === "left" ? position : callBody.width - position
                                window.sidebarWidth = Math.max(260, Math.min(1000, requested))
                            }
                        }
                    }
                }
            }

            Item {
                id: floatingSidebar
                z: 20
                visible: window.compactCall && window.connected
                x: 6
                y: window.landscapeCall ? 42 : Math.max(6, floatingBar.y - height - 12)
                width: Math.max(1, callBody.width - (window.landscapeCall ? floatingBar.width + 18 : 12))
                height: Math.max(0, window.landscapeCall ? callBody.height - 48
                             : Math.min(520, callBody.height * 0.6, floatingBar.y - 28))
            }

            Item {
                id: floatingBar
                z: 30
                visible: window.compactCall
                x: window.landscapeCall ? callBody.width - width - 6 : 6
                y: window.landscapeCall ? (callBody.height - height) / 2 : callBody.height - height - 8
                width: window.landscapeCall ? callBar.buttonExtent + 12 : Math.max(1, callBody.width - 12)
                height: window.landscapeCall ? callBar.controlCount * callBar.buttonExtent + (callBar.controlCount - 1) * 3 + 12
                                             : callBar.buttonExtent + 12
            }
        }

        Label {
            visible: window.inRoom && window.directory.callError.length > 0
            Layout.fillWidth: true
            Layout.margins: 10
            text: window.directory.callError
            textFormat: Text.PlainText
            color: window.danger
            wrapMode: Text.Wrap
        }

        Item {
            id: dockedBar
            Layout.fillWidth: true
            Layout.preferredHeight: 82
            visible: window.inRoom && !window.compactCall
        }
    }

    Loader {
        id: sidebarLoader
        parent: window.compactCall ? floatingSidebar : dockedSidebar
        anchors.fill: parent
        active: window.inRoom
        sourceComponent: CallSidebar {
            objectName: "callSidebar"
            windowViewport: viewport.current
            directory: window.directory
            colors: window.colors
            safeInsets: Qt.rect(0, window.captionHeight, 0, 0)
            compact: window.compactCall
            onSettingsRequested: profile.open()
        }
    }

    Rectangle {
        id: callBar
        parent: window.compactCall ? floatingBar : dockedBar
        anchors.fill: parent
        readonly property int controlCount: window.connected
            ? 5 + (window.directory.sharing ? 1 : 0) + (window.directory.cameraAvailable ? 1 : 0)
                + (window.directory.canShareScreen ? 1 : 0)
                + (window.directory.workspace.boardsAvailable ? 1 : 0) : 1
        readonly property int buttonExtent: !window.compactCall ? 52 : window.landscapeCall
            ? Math.min(24, Math.max(1, Math.floor((callBody.height - 26 - (controlCount - 1) * 3) / controlCount)))
            : Math.min(40, Math.max(1, Math.floor((callBody.width - 24 - (controlCount - 1) * 3) / controlCount)))
        radius: window.compactCall ? 28 : 0
        color: window.compactCall ? Qt.alpha(window.panel, 0.72) : window.panel
        border.width: window.compactCall ? 1 : 0
        border.color: window.outline
        Rectangle { visible: !window.compactCall; width: parent.width; height: 1; color: window.outline }

        GridLayout {
            id: callActions
            anchors.centerIn: parent
            width: window.compactCall ? callBar.width - 12 : implicitWidth
            columns: window.landscapeCall ? 1 : callBar.controlCount
            columnSpacing: window.compactCall ? 3 : 10
            rowSpacing: 3
            CallButton {
                text: window.directory.microphone ? qsTr("Mute microphone") : qsTr("Turn on microphone")
                tooltip: window.directory.hotkeyToggleMic.length
                    ? text + " (" + window.directory.hotkeyToggleMic + ")" : text
                glyph: window.directory.microphone ? "mic" : "micOff"
                highlighted: window.directory.microphone
                visible: window.connected
                onClicked: window.directory.toggleMicrophone()
            }
            CallButton {
                text: window.directory.deafened ? qsTr("Unmute speakers") : qsTr("Mute speakers")
                tooltip: window.directory.hotkeyToggleAudio.length
                    ? text + " (" + window.directory.hotkeyToggleAudio + ")" : text
                glyph: window.directory.deafened ? "volumeOff" : "volume"
                highlighted: !window.directory.deafened
                visible: window.connected
                onClicked: window.directory.toggleSpeakers()
            }
            CallButton {
                text: window.directory.sharing ? qsTr("Stop sharing") : qsTr("Share screen")
                tooltip: window.directory.hotkeyToggleScreen.length
                    ? text + " (" + window.directory.hotkeyToggleScreen + ")" : text
                glyph: window.directory.sharing ? "screen" : "screenOff"
                highlighted: window.directory.sharing
                visible: window.connected && window.directory.canShareScreen
                onClicked: window.toggleShare()
            }
            CallButton {
                objectName: "screenAudioButton"
                visible: window.connected && window.directory.sharing
                glyph: window.directory.screenAudio ? "screenAudio" : "screenAudioOff"
                highlighted: window.directory.screenAudio
                text: window.directory.screenAudio ? qsTr("Stop sharing audio") : qsTr("Share system audio")
                tooltip: window.directory.hotkeyToggleScreenAudio.length
                    ? text + " (" + window.directory.hotkeyToggleScreenAudio + ")" : text
                onClicked: window.directory.toggleScreenAudio()
            }
            CallButton {
                text: window.directory.camera ? qsTr("Turn off camera") : qsTr("Turn on camera")
                glyph: window.directory.camera ? "camera" : "cameraOff"
                highlighted: window.directory.camera
                visible: window.connected && window.directory.cameraAvailable
                tooltip: window.directory.hotkeyToggleCamera.length
                    ? text + " (" + window.directory.hotkeyToggleCamera + ")" : text
                onClicked: window.directory.toggleCamera()
            }
            CallButton {
                objectName: "chatButton"
                text: qsTr("Chat")
                glyph: "chat"
                visible: window.connected
                highlighted: window.activeSidebarTab.length > 0
                attention: window.directory.workspace.visitors.length > 0
                badge: attention ? window.directory.workspace.visitors.length : window.directory.workspace.unread
                onClicked: window.activeSidebarTab.length ? window.closeSidebar() : window.toggleSidebar("chat")
            }
            CallButton {
                objectName: "boardsButton"
                text: qsTr("Boards")
                glyph: "pencil"
                visible: window.connected && window.directory.workspace.boardsAvailable
                highlighted: window.activeSidebarTab === "boards"
                badge: window.directory.workspace.boards.length
                onClicked: window.toggleSidebar("boards")
            }
            CallButton {
                objectName: "callSettingsButton"
                text: qsTr("Settings")
                glyph: "settings"
                visible: window.connected
                onClicked: profile.open()
            }
            CallButton {
                text: qsTr("Leave call")
                glyph: "leave"
                destructive: true
                onClicked: leaveDialog.open()
            }
        }
    }
}
