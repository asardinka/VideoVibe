pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: card
    required property var room
    required property var colors
    property bool compact: false
    property bool joinEnabled: true
    property bool copied: false
    signal joinRequested()
    signal copyRequested()

    implicitHeight: compact ? 68 : 78
    radius: 9
    color: colors.panel
    border.color: join.hovered || join.visualFocus ? colors.accent : colors.outline

    component Badge: Label {
        color: card.colors.muted
        font.pixelSize: 10
        leftPadding: 5
        rightPadding: 5
        topPadding: 1
        bottomPadding: 1
        background: Rectangle { radius: 4; color: "transparent"; border.color: card.colors.outline }
    }

    RowLayout {
        anchors.fill: parent
        anchors.rightMargin: card.compact ? 4 : 10
        spacing: 0

        Button {
            id: join
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumWidth: 0
            padding: card.compact ? 10 : 12
            hoverEnabled: true
            enabled: card.joinEnabled
            Accessible.name: qsTr("Join %1").arg(card.room.name)
            background: Rectangle {
                radius: 9
                color: "transparent"
                border.width: join.visualFocus ? 2 : 0
                border.color: card.colors.focusRing
            }
            onClicked: card.joinRequested()

            contentItem: RowLayout {
                spacing: card.compact ? 10 : 12
                Rectangle {
                    Layout.preferredWidth: 36
                    Layout.preferredHeight: 36
                    radius: 10
                    color: card.colors.raised
                    WebIcon { anchors.centerIn: parent; name: "chat"; width: 21; height: width; ink: card.colors.accent }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: 5
                    Label {
                        Layout.fillWidth: true
                        text: card.room.name
                        textFormat: Text.PlainText
                        wrapMode: Text.WrapAnywhere
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        color: card.colors.foreground
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                    }
                    Flow {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        visible: card.room.locked || card.room.persistent
                        spacing: 6
                        Badge { visible: card.room.locked; text: qsTr("Password") }
                        Badge { visible: card.room.persistent; text: qsTr("Persistent") }
                    }
                }
                RowLayout {
                    spacing: 5
                    WebIcon { name: "users"; implicitWidth: 15; implicitHeight: 15; ink: card.colors.muted }
                    Label {
                        text: card.room.members
                        color: card.colors.muted
                        font.pixelSize: 14
                        Accessible.name: qsTr("Participants: %1").arg(text)
                    }
                }
            }
        }

        Button {
            id: copy
            visible: !!card.room.slug
            Layout.preferredWidth: 30
            Layout.preferredHeight: 32
            hoverEnabled: true
            Accessible.name: card.copied ? qsTr("Link copied") : qsTr("Copy link")
            ToolTip.text: Accessible.name
            ToolTip.visible: hovered || visualFocus
            onClicked: card.copyRequested()
            contentItem: Item {
                WebIcon { anchors.centerIn: parent; name: card.copied ? "check" : "link"; ink: card.colors.muted }
            }
            background: Rectangle {
                radius: 6
                color: copy.hovered || copy.down ? card.colors.raised : "transparent"
                border.width: copy.visualFocus ? 2 : 0
                border.color: card.colors.focusRing
            }
        }
    }
}
