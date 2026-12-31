pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: people
    required property var directory
    required property var colors
    readonly property var workspace: directory.workspace
    property var selectedPeer
    property string expandedPeer: ""
    function openRoomSettings() {
        if (workspace.canManageRoom) roomSettings.open()
    }

    Connections {
        target: people.workspace
        function onRoomChanged() {
            if (people.workspace.canManageRoom) return
            roomSettings.close()
            confirmKick.close()
            people.selectedPeer = undefined
        }
    }

    component ParticipantVolume: Control {
        id: volume
        required property string peerId
        required property string peerName
        required property bool screen
        readonly property string title: screen ? qsTr("Screen volume") : qsTr("Microphone volume")
        readonly property var levels: people.directory.participantVolumes[peerId]
        readonly property real currentVolume: (screen ? levels?.screen : levels?.microphone) ?? 1.0
        property real restoreVolume: 1.0
        padding: 2
        background: null

        contentItem: GridLayout {
            columns: 4
            rowSpacing: 0
            columnSpacing: 5
            WebIcon { name: volume.screen ? "volume" : "mic"; implicitWidth: 16; implicitHeight: 16; ink: people.colors.muted }
            Label {
                Layout.columnSpan: 2
                Layout.fillWidth: true
                text: volume.title
                color: people.colors.muted
                font.pixelSize: 11
            }
            WebButton {
                Layout.rowSpan: 2
                colors: people.colors
                text: volume.currentVolume === 0 ? qsTr("Unmute") : qsTr("Mute")
                glyph: volume.currentVolume === 0 ? "volumeOff" : "volume"
                plain: true
                iconOnly: true
                buttonHeight: 34
                onClicked: {
                    if (volume.currentVolume > 0) volume.restoreVolume = volume.currentVolume
                    people.directory.setParticipantVolume(volume.peerId, volume.screen, volume.currentVolume === 0 ? volume.restoreVolume : 0)
                }
            }
            Slider {
                id: slider
                Layout.columnSpan: 2
                Layout.fillWidth: true
                Layout.minimumWidth: 24
                implicitHeight: 22
                from: 0.0
                to: 2.0
                stepSize: 0.01
                value: volume.currentVolume
                Accessible.name: qsTr("%1: %2").arg(volume.title).arg(volume.peerName)
                onMoved: people.directory.setParticipantVolume(volume.peerId, volume.screen, value)
            }
            Label {
                Layout.preferredWidth: 32
                text: Math.round(slider.value * 100) + "%"
                horizontalAlignment: Text.AlignRight
                color: slider.value > 1 ? people.colors.warning : people.colors.muted
                font.pixelSize: 11
            }
        }
    }

    component PersonHeader: RowLayout {
        id: header
        required property var person
        property bool local: false
        spacing: 6
        AvatarImage {
            objectName: "rosterAvatar"
            Layout.preferredWidth: 32
            Layout.preferredHeight: 32
            source: header.local ? (people.directory.profileAvatar ?? "") : (header.person.avatar ?? "")
            displayName: header.person.name || ""
            backdrop: Qt.tint(people.colors.panel, Qt.alpha(people.colors.accent, 0.18))
            ink: people.colors.accent
            Accessible.name: qsTr("Profile picture: %1").arg(displayName)
        }
        Label {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: header.person.name
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: people.colors.foreground
            font.weight: Font.Bold
            font.pixelSize: 13
        }
        Label { visible: header.local; text: qsTr("you"); color: people.colors.muted; font.pixelSize: 11 }
        Rectangle {
            visible: !!header.person.away
            implicitWidth: 9
            implicitHeight: 9
            radius: 5
            color: people.colors.warning
            Accessible.name: qsTr("Away")
        }
        WebIcon { visible: header.local && people.workspace.owner; name: "crown"; implicitWidth: 14; implicitHeight: 14; ink: people.colors.warning }
        WebIcon { visible: !header.person.microphone; name: "micOff"; implicitWidth: 14; implicitHeight: 14; ink: people.colors.muted }
        WebIcon { visible: !!header.person.deafened; name: "volumeOff"; implicitWidth: 14; implicitHeight: 14; ink: people.colors.muted }
        WebIcon { visible: !!header.person.screen; name: "screen"; implicitWidth: 14; implicitHeight: 14; ink: people.colors.accent }
        WebButton {
            visible: !header.local
            colors: people.colors
            plain: true
            highlighted: people.expandedPeer === header.person.id
            iconOnly: true
            buttonHeight: 32
            glyph: "volume"
            text: qsTr("%1: %2").arg(qsTr("Microphone volume")).arg(header.person.name)
            onClicked: people.expandedPeer = highlighted ? "" : header.person.id
        }
        WebButton {
            visible: !header.local && !!header.person.camera && people.directory.canViewCameras
            colors: people.colors
            plain: true
            iconOnly: true
            buttonHeight: 28
            glyph: "camera"
            text: qsTr("View camera: %1").arg(header.person.name)
            onClicked: people.directory.showCamera(header.person.id)
        }
        WebButton {
            objectName: "removePeer:" + (header.person.id ?? "")
            visible: !header.local && people.workspace.canManageRoom
            colors: people.colors
            plain: true
            iconOnly: true
            buttonHeight: 28
            glyph: "close"
            text: qsTr("Remove")
            onClicked: { people.selectedPeer = header.person; confirmKick.open() }
        }
    }

    Dialog {
        id: roomSettings
        objectName: "roomSettingsDialog"
        title: qsTr("Room settings")
        modal: true
        anchors.centerIn: Overlay.overlay
        scale: people.directory.interfaceScale
        width: Math.min(420, Math.max(0, (Overlay.overlay?.width ?? people.width) / scale - 24))
        standardButtons: Dialog.Cancel
        onOpened: {
            roomName.text = people.directory.callRoom
            changePassword.checked = false
            roomPassword.clear()
        }
        onClosed: roomPassword.clear()
        contentItem: ColumnLayout {
            TextField {
                id: roomName
                Layout.fillWidth: true
                maximumLength: 60
                placeholderText: qsTr("Room name")
            }
            CheckBox {
                id: changePassword
                text: qsTr("Change password")
            }
            TextField {
                id: roomPassword
                Layout.fillWidth: true
                visible: changePassword.checked
                placeholderText: qsTr("Leave empty to remove the password")
                echoMode: TextInput.Password
            }
            Button {
                text: qsTr("Save room settings")
                enabled: roomName.text.trim().length > 0
                onClicked: {
                    people.workspace.updateRoom(roomName.text, roomPassword.text, changePassword.checked)
                    roomSettings.close()
                }
            }
        }
    }
    Dialog {
        id: confirmKick
        objectName: "confirmKickDialog"
        title: people.selectedPeer ? qsTr("Remove %1 from the call?").arg(people.selectedPeer.name) : ""
        modal: true
        anchors.centerIn: Overlay.overlay
        scale: people.directory.interfaceScale
        standardButtons: Dialog.Yes | Dialog.No
        onAccepted: if (people.selectedPeer) people.workspace.kick(people.selectedPeer.id)
    }

    ScrollView {
        id: roster
        anchors.fill: parent
        contentWidth: availableWidth
        clip: true
        padding: 8
        topPadding: 3
        ColumnLayout {
            width: roster.availableWidth
            spacing: 3
            Control {
                Layout.fillWidth: true
                padding: 5
                background: Rectangle { radius: 8; color: Qt.alpha(people.colors.accent, 0.08) }
                contentItem: PersonHeader {
                    local: true
                    person: ({ name: people.directory.nickname, microphone: people.directory.microphone,
                        deafened: people.directory.deafened, screen: people.directory.sharing })
                }
            }
            ListView {
                id: members
                objectName: "callMemberRows"
                Layout.fillWidth: true
                Layout.preferredHeight: contentHeight
                spacing: 3
                interactive: false
                model: KeyedRows { id: memberRows; entries: people.directory.participants; keyField: "id" }
                remove: Transition {
                    enabled: !people.directory.reduceMotion
                    NumberAnimation { property: "opacity"; to: 0; duration: 85; easing.type: Easing.OutQuad }
                }
                displaced: Transition {
                    enabled: !people.directory.reduceMotion
                    NumberAnimation { property: "y"; duration: 125; easing.type: Easing.OutCubic }
                }
                delegate: Control {
                    id: row
                    required property string rowKey
                    property var modelData: memberRows.byKey[rowKey] ?? ({id: rowKey, name: ""})
                    NumberAnimation {
                        id: arrive
                        target: row
                        property: "opacity"
                        from: 0.4; to: 1; duration: 110; easing.type: Easing.OutCubic
                    }
                    ListView.onAdd: if (!people.directory.reduceMotion) arrive.start()
                    ListView.onRemove: {
                        arrive.stop()
                        // Freeze the departing label, with no live actions during its fade.
                        modelData = memberRows.byKey[rowKey] ?? modelData
                        enabled = false
                    }
                    width: members.width
                    readonly property bool expanded: people.expandedPeer === modelData.id
                    padding: 5
                    background: Rectangle { radius: 8; color: row.expanded ? Qt.alpha(people.colors.foreground, 0.05) : "transparent" }
                    contentItem: ColumnLayout {
                        spacing: 6
                        PersonHeader { Layout.fillWidth: true; person: row.modelData }
                        ParticipantVolume { visible: row.expanded; Layout.fillWidth: true; peerId: row.modelData.id; peerName: row.modelData.name; screen: false }
                        ParticipantVolume { visible: row.expanded && !!row.modelData.screen; Layout.fillWidth: true; peerId: row.modelData.id; peerName: row.modelData.name; screen: true }
                    }
                }
            }
            Label {
                visible: people.workspace.visitors.length > 0
                text: qsTr("Waiting to join")
                font.bold: true
            }
            Repeater {
                model: people.workspace.visitors
                delegate: RowLayout {
                    id: visitor
                    required property var modelData
                    Layout.fillWidth: true
                    AvatarImage {
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        source: visitor.modelData.avatarUrl ?? ""
                        displayName: visitor.modelData.displayName || ""
                        backdrop: Qt.tint(people.colors.panel, Qt.alpha(people.colors.accent, 0.18))
                        ink: people.colors.accent
                        Accessible.name: qsTr("Profile picture: %1").arg(displayName)
                    }
                    Label {
                        Layout.fillWidth: true
                        text: visitor.modelData.displayName
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                    }
                    WebButton { colors: people.colors; text: qsTr("Admit"); highlighted: true; onClicked: people.workspace.decideAdmission(visitor.modelData.id, true) }
                    WebButton { colors: people.colors; text: qsTr("Decline"); onClicked: people.workspace.decideAdmission(visitor.modelData.id, false) }
                }
            }
        }
    }
}
