pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import VideoVibeClient

RowLayout {
    id: pulse
    required property LobbyDirectory directory
    required property bool pending
    property string text: ""
    property color ink: directory.appearance.foreground
    property bool revealed: false
    spacing: 10
    visible: pending && revealed
    Accessible.role: Accessible.StaticText
    Accessible.name: text
    onPendingChanged: if (!pending) revealed = false
    Timer { running: pulse.pending && !pulse.revealed; interval: 200; onTriggered: pulse.revealed = true }
    Row {
        Layout.alignment: Qt.AlignVCenter
        height: 22
        spacing: 3
        Repeater {
            model: 5
            delegate: Rectangle {
                id: bar
                required property int index
                anchors.verticalCenter: parent.verticalCenter
                width: 3
                height: 20 - 6 * Math.abs(2 - index)
                radius: 1.5
                color: pulse.directory.appearance.accent
                transform: Scale { id: shape; origin.y: bar.height / 2 }
                SequentialAnimation {
                    running: pulse.visible && !pulse.directory.reduceMotion && Qt.application.state === Qt.ApplicationActive
                    PauseAnimation { duration: bar.index * 100 }
                    SequentialAnimation {
                        loops: Animation.Infinite
                        NumberAnimation { target: shape; property: "yScale"; from: 1; to: 0.4; duration: 450; easing.type: Easing.InOutSine }
                        NumberAnimation { target: shape; property: "yScale"; from: 0.4; to: 1; duration: 450; easing.type: Easing.InOutSine }
                    }
                }
            }
        }
    }
    Label {
        visible: pulse.text.length > 0
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        text: pulse.text
        elide: Text.ElideRight
        textFormat: Text.PlainText
        color: pulse.ink
    }
}
