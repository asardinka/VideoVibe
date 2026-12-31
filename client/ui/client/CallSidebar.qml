pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import VideoVibeClient

Item {
    id: sidebar
    required property LobbyDirectory directory
    required property var colors
    property bool compact: false
    property size windowViewport: Qt.size(0, 0)
    property rect safeInsets: Qt.rect(0, 0, 0, 0)
    property string activeTab: ""
    signal settingsRequested()
    readonly property bool stacked: width <= 371
    visible: activeTab.length > 0

    function toggle(tab: string) {
        activeTab = activeTab === tab ? "" : tab
    }

    function close() { activeTab = "" }
    function openRoomSettings() { people.openRoomSettings() }
    function closeBoard() { boards.dismissOverlay() }
    readonly property bool boardDialogOpen: boards.dialogOpen

    Connections {
        target: sidebar.directory
        function onCallChanged() {
            if (sidebar.directory.callState === LobbyDirectory.NoCall) sidebar.close()
        }
    }
    Shortcut {
        sequence: "Escape"
        enabled: sidebar.visible && !sidebar.directory.workspace.boardId.length
        onActivated: sidebar.close()
    }

    Rectangle {
        anchors.fill: parent
        radius: sidebar.compact ? 18 : 0
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.tint(sidebar.colors.panel, Qt.alpha(sidebar.colors.accent, 0.07)) }
            GradientStop { position: 0.34; color: sidebar.colors.panel }
            GradientStop { position: 1; color: sidebar.colors.panel }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            Layout.margins: 8
            Layout.minimumHeight: sidebar.stacked ? 50 : 40
            Layout.maximumHeight: Layout.minimumHeight
            Layout.fillHeight: false
            spacing: 6

            RowLayout {
                Layout.fillWidth: true
                spacing: 3

                Repeater {
                    model: [
                        { tab: "chat", title: qsTr("Chat"), glyph: "chat" },
                        { tab: "users", title: qsTr("People"), glyph: "users" },
                        { tab: "boards", title: qsTr("Boards"), glyph: "grid" }
                    ]
                    delegate: Button {
                        id: tabButton
                        required property var modelData
                        objectName: "roomTab:" + modelData.tab
                        readonly property bool selected: sidebar.activeTab === modelData.tab
                        readonly property int unread: modelData.tab === "chat" ? sidebar.directory.workspace.unread : 0
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredWidth: 1
                        Layout.minimumWidth: 0
                        padding: 0
                        text: modelData.title
                        enabled: modelData.tab !== "boards" || sidebar.directory.workspace.boardsAvailable
                        opacity: enabled ? 1 : 0.45
                        Accessible.role: Accessible.PageTab
                        Accessible.name: text
                        Accessible.selected: selected
                        onClicked: sidebar.activeTab = modelData.tab
                        background: Rectangle {
                            radius: 9
                            color: "transparent"
                            border.width: tabButton.visualFocus ? 2 : 0
                            border.color: sidebar.colors.focusRing
                        }
                        contentItem: Item {
                            GridLayout {
                                anchors.centerIn: parent
                                anchors.verticalCenterOffset: -2
                                columns: sidebar.stacked ? 1 : 2
                                rowSpacing: 4
                                columnSpacing: 5
                                Item {
                                    Layout.alignment: Qt.AlignHCenter
                                    implicitWidth: 17
                                    implicitHeight: width
                                    WebIcon {
                                        anchors.fill: parent
                                        name: tabButton.modelData.glyph
                                        ink: tabButton.selected ? sidebar.colors.accent : sidebar.colors.muted
                                    }
                                    Label {
                                        visible: tabButton.unread > 0
                                        x: 11
                                        y: -5
                                        text: tabButton.unread > 99 ? "99+" : tabButton.unread
                                        color: sidebar.colors.accentText
                                        font.pixelSize: 9
                                        font.bold: true
                                        horizontalAlignment: Text.AlignHCenter
                                        verticalAlignment: Text.AlignVCenter
                                        width: Math.max(15, implicitWidth)
                                        height: 15
                                        background: Rectangle { radius: 8; color: sidebar.colors.accent }
                                    }
                                }
                                Label {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: tabButton.text
                                    color: tabButton.selected || tabButton.hovered ? sidebar.colors.foreground : sidebar.colors.muted
                                    font.pixelSize: sidebar.width <= 251 ? 10 : 12
                                    font.weight: tabButton.selected ? Font.Bold : Font.DemiBold
                                }
                            }
                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 1
                                visible: tabButton.selected
                                width: 18
                                height: 2
                                radius: 1
                                color: sidebar.colors.accent
                            }
                        }
                    }
                }
            }
            WebButton {
                colors: sidebar.colors
                buttonHeight: sidebar.width <= 251 ? 28 : 34
                text: qsTr("Close")
                glyph: "close"
                iconOnly: true
                plain: true
                onClicked: sidebar.close()
            }
        }

        Item {
            id: panelContent
            Layout.fillWidth: true
            Layout.fillHeight: true
            PaneFade {
                target: panelContent
                selection: sidebar.activeTab
                reduceMotion: sidebar.directory.reduceMotion
            }
            Loader {
                anchors.fill: parent
                visible: sidebar.activeTab === "chat" && !sidebar.directory.workspace.boardId.length
                // Keep drafts across tabs, but only create the editor on first use.
                active: false
                onVisibleChanged: if (visible) active = true
                onLoaded: item.visible = true
                sourceComponent: RoomChat {
                    visible: false
                    workspace: sidebar.directory.workspace
                    colors: sidebar.colors
                    textSize: sidebar.directory.chatFontSize
                    compact: sidebar.compact
                    overlayScale: sidebar.directory.interfaceScale
                    safeInsets: sidebar.safeInsets
                }
            }
            RoomPeople {
                id: people
                anchors.fill: parent
                visible: sidebar.activeTab === "users"
                directory: sidebar.directory
                colors: sidebar.colors
            }
            RoomBoards {
                windowViewport: sidebar.windowViewport
                safeInsets: sidebar.safeInsets
                id: boards
                anchors.fill: parent
                visible: sidebar.activeTab === "boards"
                directory: sidebar.directory
                colors: sidebar.colors
                compact: sidebar.compact
                onSettingsRequested: sidebar.settingsRequested()
            }
        }
    }
}
