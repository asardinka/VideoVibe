pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import VideoVibeClient

GridLayout {
    id: tabs
    required property LobbyDirectory directory
    signal selected()
    columns: width < 325 ? 1 : 2
    rowSpacing: 6
    columnSpacing: 6
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    enabled: !directory.sharing

    component Source: WebButton {
        required property bool application
        objectName: application ? "selectApplicationSource" : "selectDisplaySource"
        colors: tabs.directory.appearance
        buttonHeight: 38
        glyph: tabs.width > 376 || tabs.columns === 1 ? (application ? "dockLeft" : "screen") : ""
        plain: true
        ink: highlighted ? colors.accent : colors.muted
        background: Rectangle {
            radius: 10
            color: parent.highlighted ? Qt.alpha(parent.colors.accent, 0.13)
                 : parent.hovered ? parent.colors.buttonHover : parent.colors.raised
            border.width: parent.visualFocus ? 2 : 1
            border.color: parent.highlighted || parent.visualFocus ? parent.colors.accent : "transparent"
        }
        textSize: 13
        horizontalInset: 8
        highlighted: tabs.directory.shareApplication === application
        Accessible.checkable: true
        Accessible.checked: highlighted
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredWidth: 1
        onClicked: {
            if (highlighted) return
            tabs.directory.shareApplication = application
            tabs.selected()
        }
    }

    Source { application: false; text: qsTr("Entire screen") }
    Source { application: true; text: qsTr("Application window") }
}
