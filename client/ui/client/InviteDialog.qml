pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "LobbyAccess.js" as LobbyAccess

Popup {
    id: prompt
    objectName: "inviteDialog"
    required property var directory
    required property var joinForm
    required property var otherForms
    required property bool callActive
    property rect safeInsets: Qt.rect(0, 0, 0, 0)
    property var nextRoom
    readonly property var invite: directory.invitation
    readonly property var colors: directory.appearance
    readonly property real availableSpace: Math.max(1, parent.width - safeInsets.x - safeInsets.width - 16)
    readonly property real verticalSpace: Math.max(1, parent.height - safeInsets.y - safeInsets.height - 16)
    parent: Overlay.overlay
    modal: true
    focus: true
    z: 40
    transformOrigin: Popup.TopLeft
    scale: Math.max(.1, Math.min(directory.interfaceScale, availableSpace / 244))
    width: Math.min(374, availableSpace / scale)
    height: Math.min(form.implicitHeight + 2 * padding, verticalSpace / scale)
    x: safeInsets.x + 8 + (availableSpace - width * scale) / 2
    y: safeInsets.y + 8 + (verticalSpace - height * scale) / 2
    padding: 18
    closePolicy: invite.canCancel ? Popup.CloseOnEscape : Popup.NoAutoClose

    function enterRoom(room: var) {
        for (const other of otherForms)
            if (other?.visible) other.close()
        if (joinForm.visible) {
            nextRoom = room
            joinForm.close()
            return
        }
        nextRoom = undefined
        if (!directory.canJoin || callActive) return
        if (directory.nickname.length > 0 && !LobbyAccess.requiresAdmission(room, directory.account)) {
            directory.joinRoom(room.id, directory.nickname, "")
        } else {
            joinForm.room = room
            joinForm.open()
        }
    }

    Connections {
        target: prompt.directory
        function onInvitationChanged() {
            if (!prompt.directory.invitation.origin) prompt.close()
            else if (!prompt.visible) prompt.open()
        }
        function onInvitationReady(room: var) { prompt.enterRoom(room) }
    }
    Connections {
        target: prompt.joinForm
        function onClosed() {
            if (prompt.nextRoom) Qt.callLater(prompt.enterRoom, prompt.nextRoom)
        }
    }
    Component.onCompleted: if (invite.origin) open()
    onAboutToShow: InputMethod.hide()
    onOpened: cancel.forceActiveFocus(Qt.TabFocusReason)
    onClosed: if (invite.origin && invite.canCancel) directory.cancelInvitation()

    background: Rectangle {
        color: prompt.colors.panel
        radius: 16
        border.width: 1
        border.color: prompt.colors.outline
    }
    contentItem: Flickable {
        clip: true
        contentHeight: form.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}
        Keys.onShortcutOverride: event => {
            if (event.key === Qt.Key_Escape || event.key === Qt.Key_Back) event.accepted = true
        }
        Keys.onBackPressed: if (prompt.invite.canCancel) prompt.directory.cancelInvitation()
        Keys.onEscapePressed: if (prompt.invite.canCancel) prompt.directory.cancelInvitation()
        ColumnLayout {
            id: form
            width: parent.width
            spacing: 10
            Label {
                Layout.fillWidth: true
                text: prompt.invite.failed ? qsTr("This invitation is unavailable.")
                    : prompt.invite.busy ? qsTr("Finding the lobby…")
                    : prompt.invite.unknown ? qsTr("Connect to another server?") : qsTr("Lobby invitation")
                color: prompt.colors.foreground
                font.bold: true
                font.pixelSize: 18
                wrapMode: Text.Wrap
            }
            Label {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: prompt.invite.origin ? prompt.invite.origin
                    + (prompt.invite.alias ? "/s/" + prompt.invite.alias : "") + "/l/" + prompt.invite.slug : ""
                wrapMode: Text.WrapAnywhere
                color: prompt.colors.foreground
                font.pixelSize: 14
            }
            Label {
                Layout.fillWidth: true
                visible: !!prompt.invite.unknown && !prompt.invite.busy && !prompt.invite.failed
                text: qsTr("Only continue if you trust this server.")
                color: prompt.colors.muted
                wrapMode: Text.Wrap
            }
            Label {
                Layout.fillWidth: true
                visible: prompt.callActive && !prompt.invite.failed && !prompt.invite.busy
                text: qsTr("Joining will end your current call.")
                color: prompt.colors.foreground
                wrapMode: Text.Wrap
            }
            BusyIndicator {
                running: !!prompt.invite.busy
                visible: running
                Layout.alignment: Qt.AlignHCenter
                implicitHeight: 34
                implicitWidth: 34
            }
            WebButton {
                objectName: "acceptInvitation"
                visible: !prompt.invite.busy && !prompt.invite.failed
                enabled: !prompt.directory.creatingRoom
                Layout.fillWidth: true
                highlighted: true
                colors: prompt.colors
                buttonHeight: 44
                text: qsTr("Open invitation")
                onClicked: prompt.directory.acceptInvitation()
            }
            WebButton {
                id: cancel
                objectName: "cancelInvitation"
                visible: !!prompt.invite.canCancel
                Layout.fillWidth: true
                colors: prompt.colors
                buttonHeight: 44
                text: prompt.invite.failed ? qsTr("Close") : qsTr("Cancel")
                onClicked: prompt.directory.cancelInvitation()
            }
        }
    }
}
