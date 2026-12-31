pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import VideoVibeClient

ColumnLayout {
    id: panel
    required property LobbyDirectory directory
    readonly property var colors: directory.appearance
    property var draft: Object.assign({}, directory.cues)
    property bool failed: false
    spacing: 4

    function edit(name, value) {
        const updated = Object.assign({}, draft)
        updated[name] = value
        draft = updated
    }
    function save() { directory.setCues(draft) }
    onVisibleChanged: if (!visible) directory.stopCuePreview()

    component Toggle: CheckBox {
        id: toggle
        required property string key
        indicator: Rectangle {
            width: 32
            height: 18
            radius: 9
            anchors.verticalCenter: parent.verticalCenter
            color: toggle.checked ? panel.colors.accent : panel.colors.raised
            border.color: toggle.visualFocus ? panel.colors.focusRing : toggle.checked ? panel.colors.accent : panel.colors.outline
            Rectangle {
                width: 12
                height: width
                radius: 6
                x: toggle.checked ? 17 : 3
                y: 3
                color: toggle.checked ? panel.colors.accentText : panel.colors.muted
            }
        }
        checked: panel.draft[key]
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        implicitHeight: Math.max(38, implicitContentHeight + 8)
        onToggled: panel.edit(key, checked)
        contentItem: Label {
            leftPadding: toggle.indicator.width + 10
            font.pixelSize: 14
            text: toggle.text
            color: panel.colors.foreground
            verticalAlignment: Text.AlignVCenter
            wrapMode: Text.Wrap
        }
    }
    Toggle { text: qsTr("Enable sounds"); key: "enabled" }
    RowLayout {
        Label { text: qsTr("Volume"); color: panel.colors.foreground }
        Slider {
            Layout.fillWidth: true
            Layout.minimumWidth: 20
            from: 0
            to: 100
            stepSize: 1
            value: panel.draft.volume
            Accessible.name: qsTr("Volume")
            onMoved: panel.edit("volume", Math.round(value))
        }
        Label { text: panel.draft.volume + "%"; color: panel.colors.muted }
    }
    GridLayout {
        Layout.fillWidth: true
        columns: panel.width >= 500 ? 2 : 1
        columnSpacing: 20
        rowSpacing: 5
        uniformCellWidths: true
        Repeater {
            model: [
                ["join", qsTr("Participant joined")], ["leave", qsTr("Participant left")],
                ["micOn", qsTr("Microphone on")], ["micOff", qsTr("Microphone off")],
                ["listenOn", qsTr("Sound on")], ["listenOff", qsTr("Sound off")],
                ["board", qsTr("Board joined")], ["boardLeave", qsTr("Board left")],
                ["screen", qsTr("Screen share started")], ["screenStop", qsTr("Screen share stopped")],
                ["chat", qsTr("New unread message")], ["waiting", qsTr("Request to join")]
            ]
            delegate: RowLayout {
                id: row
                required property var modelData
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Toggle { text: row.modelData[1]; key: row.modelData[0] }
                WebButton {
                    colors: panel.colors
                    text: qsTr("Play")
                    textSize: 13
                    horizontalInset: 12
                    tooltip: qsTr("Preview %1").arg(row.modelData[1])
                    Accessible.name: tooltip
                    buttonHeight: 40
                    enabled: !panel.directory.screenAudio && panel.draft.volume > 0 && panel.directory.masterVolume > 0
                    onClicked: panel.failed = !panel.directory.previewCue(row.modelData[0],
                        Math.round(panel.draft.volume * panel.directory.masterVolume), panel.directory.audioOutputDevice)
                }
            }
        }
    }
    Label {
        Layout.fillWidth: true
        visible: panel.failed || panel.directory.screenAudio
        text: panel.directory.screenAudio ? qsTr("Paused while sharing system audio") : qsTr("Check your output device")
        color: panel.colors.muted
        wrapMode: Text.Wrap
    }
}
