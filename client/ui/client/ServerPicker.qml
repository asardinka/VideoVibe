pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Popup {
    id: picker
    objectName: "serverDialog"
    required property var directory
    property rect safeInsets: Qt.rect(0, 0, 0, 0)
    property bool changing: false
    property bool confirming: false
    signal selected()
    readonly property var colors: directory.appearance
    readonly property string versionLabel: Qt.application.version ? "v" + Qt.application.version : ""
    readonly property var prompt: directory.serverPrompt
    readonly property bool protectedServer: !!prompt.password
    readonly property bool busy: !!prompt.busy
    readonly property real roomWidth: Math.max(1, parent.width - safeInsets.x - safeInsets.width - 20)
    readonly property real roomHeight: Math.max(1, parent.height - safeInsets.y - safeInsets.height - 20)
    readonly property string query: address.text.trim().toLowerCase()
    readonly property var results: {
        if (!visible || confirming) return []
        const servers = directory.servers
        if (!query) return servers
        const exact = servers.find(server => server.alias === query)
        if (exact) return [exact]
        return servers.filter(server => server.alias.includes(query) || server.name.toLowerCase().includes(query)
                              || server.origin.toLowerCase().includes(query))
    }
    parent: Overlay.overlay
    z: 50
    modal: true
    focus: true
    padding: width < 330 ? 12 : 20
    transformOrigin: Popup.TopLeft
    scale: Math.max(.1, Math.min(directory.interfaceScale, roomWidth / 264))
    width: Math.min(458, roomWidth / scale)
    height: Math.min(form.implicitHeight + 2 * padding, roomHeight / scale)
    x: safeInsets.x + 10 + (roomWidth - width * scale) / 2
    y: safeInsets.y + 10 + (roomHeight - height * scale) / 2
    closePolicy: Popup.CloseOnEscape
    Overlay.modal: Rectangle { color: "#99000000" }
    background: Rectangle {
        color: picker.colors.panel
        radius: 16
        border.color: picker.colors.outline
    }

    function finish() {
        changing = true
        selected()
        close()
    }
    function submit(input: string) {
        const value = input.trim()
        if (!value) return
        if (!/^[a-z0-9](?:[a-z0-9-]{0,30}[a-z0-9])?$/i.test(value)) finish()
        directory.selectServer(value)
    }
    function approve() {
        if (busy || (protectedServer && !password.text.length)) return
        const secret = password.text
        password.clear()
        InputMethod.hide()
        directory.confirmServer(secret)
    }
    Connections {
        target: picker.directory
        function onChooseServerRequested() { picker.open() }
        function onServerPromptChanged() {
            if (picker.directory.serverPrompt.origin) {
                picker.confirming = true
                scroll.contentY = 0
                if (!picker.visible) picker.open()
            } else if (picker.confirming) {
                picker.confirming = false
                if (picker.visible) picker.finish()
            }
        }
        function onInvitationChanged() {
            if (picker.visible && !picker.confirming && picker.directory.invitation.origin) picker.finish()
        }
    }
    onAboutToShow: {
        changing = false
        scroll.contentY = 0
        address.clear()
        password.clear()
        if (!confirming) directory.requestServers()
    }
    onOpened: {
        if (protectedServer) password.forceActiveFocus(Qt.PopupFocusReason)
        else if (!confirming && Qt.platform.os !== "android") address.forceActiveFocus(Qt.PopupFocusReason)
    }
    onClosed: {
        password.clear()
        if (!changing) directory.cancelServerPrompt()
        confirming = false
    }

    component Field: TextField {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        implicitHeight: 44
        leftPadding: 12
        rightPadding: 12
        font.pixelSize: 15
        color: picker.colors.foreground
        placeholderTextColor: picker.colors.muted
        selectByMouse: true
        background: Rectangle {
            radius: 9
            color: picker.colors.backdrop
            border.width: parent.activeFocus ? 2 : 1
            border.color: parent.activeFocus ? picker.colors.focusRing : picker.colors.outline
        }
    }
    component ButtonAction: WebButton {
        colors: picker.colors
        buttonHeight: 42
        horizontalInset: 10
        Layout.fillWidth: true
        Layout.minimumWidth: 0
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
            width: picker.availableWidth
            spacing: 10
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Label {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: picker.protectedServer ? qsTr("Server password") : picker.confirming
                          ? qsTr("Connect to this server?") : qsTr("Choose a server")
                    font.pixelSize: 21
                    font.weight: Font.DemiBold
                    color: picker.colors.foreground
                    wrapMode: Text.Wrap
                }
                Label {
                    objectName: "serverVersion"
                    visible: !picker.confirming && text.length > 0
                    text: picker.versionLabel
                    textFormat: Text.PlainText
                    font.pixelSize: 12
                    color: picker.colors.muted
                }
            }
            Label {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: picker.confirming ? (picker.prompt.name || "") + "\n" + (picker.prompt.origin || "")
                    : qsTr("Choose from the directory or enter an alias or HTTPS address.")
                color: picker.confirming ? picker.colors.foreground : picker.colors.muted
                font.pixelSize: 14
                wrapMode: Text.WrapAnywhere
            }
            Field {
                id: address
                objectName: "serverAddress"
                visible: !picker.confirming
                placeholderText: "asard · https://example.org"
                Accessible.name: qsTr("Alias or server address")
                maximumLength: 512
                inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoAutoUppercase
                onAccepted: picker.submit(text)
            }
            Field {
                id: password
                objectName: "serverPassword"
                visible: picker.protectedServer
                enabled: !picker.busy
                echoMode: TextInput.Password
                placeholderText: qsTr("Server password")
                Accessible.name: placeholderText
                inputMethodHints: Qt.ImhSensitiveData | Qt.ImhHiddenText | Qt.ImhNoPredictiveText
                onAccepted: picker.approve()
            }
            Label {
                Layout.fillWidth: true
                visible: text.length > 0
                text: picker.confirming ? picker.prompt.error || "" : picker.directory.serversLoading
                      ? qsTr("Loading servers…") : picker.directory.serversError
                color: picker.confirming || !picker.directory.serversLoading ? picker.colors.danger : picker.colors.muted
                font.pixelSize: 13
                wrapMode: Text.Wrap
                textFormat: Text.PlainText
            }
            ListView {
                id: choices
                objectName: "serverList"
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(222, count * 71)
                visible: count > 0
                clip: true
                spacing: 5
                model: picker.results
                ScrollBar.vertical: ScrollBar {}
                delegate: Button {
                    id: card
                    required property var modelData
                    objectName: "server_" + modelData.alias
                    width: choices.width
                    height: 66
                    leftPadding: 12
                    rightPadding: 12
                    hoverEnabled: true
                    Accessible.name: modelData.name + " " + modelData.origin
                    contentItem: RowLayout {
                        spacing: 9
                        WebIcon {
                            name: card.modelData.requiresPassword ? "lock" : "globe"
                            ink: picker.colors.accent
                            Layout.preferredWidth: 19
                            Layout.preferredHeight: 19
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 3
                            Label {
                                Layout.fillWidth: true
                                text: card.modelData.name + "  ·  " + card.modelData.alias
                                textFormat: Text.PlainText
                                font.weight: Font.DemiBold
                                color: picker.colors.foreground
                                elide: Text.ElideRight
                            }
                            Label {
                                Layout.fillWidth: true
                                text: card.modelData.origin
                                textFormat: Text.PlainText
                                color: picker.colors.muted
                                font.pixelSize: 13
                                elide: Text.ElideMiddle
                            }
                        }
                    }
                    background: Rectangle {
                        radius: 10
                        color: card.hovered || card.pressed ? picker.colors.buttonHover : picker.colors.raised
                        border.color: card.visualFocus ? picker.colors.focusRing : picker.colors.outline
                    }
                    onClicked: {
                        const alias = modelData.alias
                        picker.finish()
                        picker.directory.selectCard(alias)
                    }
                }
            }
            ButtonAction {
                objectName: "defaultServerButton"
                visible: !picker.confirming
                text: qsTr("Main server")
                glyph: "globe"
                tooltip: picker.directory.defaultServer
                onClicked: {
                    picker.finish()
                    picker.directory.connectTo(picker.directory.defaultServer)
                }
            }
            RowLayout {
                Layout.fillWidth: true
                ButtonAction {
                    text: qsTr("Cancel")
                    onClicked: picker.close()
                }
                ButtonAction {
                    objectName: "connectButton"
                    text: picker.busy ? qsTr("Checking…") : qsTr("Connect")
                    highlighted: true
                    enabled: picker.confirming ? !picker.busy && (!picker.protectedServer || password.text.length > 0)
                             : picker.query.length > 0
                    onClicked: picker.confirming ? picker.approve() : picker.submit(address.text)
                }
            }
        }
    }
}
