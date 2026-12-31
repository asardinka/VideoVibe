pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import VideoVibeClient

ColumnLayout {
    id: panel
    required property LobbyDirectory directory
    required property int section
    signal shareRequested()
    signal cuesRequested()
    readonly property var colors: directory.appearance
    readonly property bool inCall: directory.callState === LobbyDirectory.InCall
    readonly property bool input: section === 3
    readonly property bool output: section === 4
    property bool android: Qt.platform.os === "android"
    property bool callNotificationsBlocked: false
    readonly property string device: input ? directory.audioInputDevice : directory.audioOutputDevice
    readonly property string check: directory.microphoneCheckState
    readonly property int index: devices.findIndex(item => item.id === device)
    readonly property bool missing: index < 0 || devices[index]?.available === false
    readonly property string title: input ? qsTr("Input device") : qsTr("Output device")
    property var devices: []
    property bool testFailed: false
    spacing: 12

    function refresh() {
        if (!visible || section === 5 || picker.popup.visible) return
        const next = input ? directory.audioInputDevices() : directory.audioOutputDevices()
        if (JSON.stringify(devices) !== JSON.stringify(next)) devices = next
    }
    function select(id: string) {
        directory.setAudioDevices(input ? id : directory.audioInputDevice, input ? directory.audioOutputDevice : id)
        testFailed = false
        refresh()
    }
    function resetChecks() {
        directory.stopMicrophoneCheck()
        directory.stopCuePreview()
        testFailed = false
    }
    onSectionChanged: {
        if (directory) resetChecks()
        Qt.callLater(refresh)
    }
    Component.onCompleted: refresh()
    Component.onDestruction: if (directory) resetChecks()
    Timer {
        interval: 2000
        repeat: true
        running: panel.visible && panel.section !== 5 && Qt.application.state === Qt.ApplicationActive
        onTriggered: panel.refresh()
    }

    component Card: Control {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        padding: panel.width < 380 ? 11 : 16
        background: Rectangle {
            radius: 15
            color: Qt.tint(panel.colors.panel, Qt.alpha(panel.colors.raised, 0.70))
        }
    }
    component Caption: Label {
        font.pixelSize: 13
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        color: panel.colors.muted
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
    }
    component Choice: ComboBox {
        id: field
        leftPadding: 13
        rightPadding: 36
        background: Rectangle {
            radius: 10
            color: panel.colors.backdrop
            border.width: field.visualFocus ? 2 : 1
            border.color: field.visualFocus ? panel.colors.focusRing : field.hovered ? panel.colors.accent : panel.colors.outline
        }
        indicator: WebIcon {
            width: 16
            height: 16
            name: "chevron"
            rotation: field.down ? -90 : 90
            ink: panel.colors.muted
            x: field.width - width - 12
            anchors.verticalCenter: parent.verticalCenter
        }
        contentItem: Label {
            text: field.displayText
            font.pixelSize: 14
            textFormat: Text.PlainText
            verticalAlignment: Text.AlignVCenter
            color: panel.colors.foreground
            elide: Text.ElideRight
        }
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        implicitHeight: 43
        palette.button: panel.colors.backdrop
        palette.buttonText: panel.colors.foreground
        palette.highlight: panel.colors.accent
        palette.highlightedText: panel.colors.accentText
        textRole: "name"
        valueRole: "id"
    }
    component Action: WebButton {
        colors: panel.colors
        buttonHeight: 42
        horizontalInset: 12
        Layout.fillWidth: true
        Layout.minimumWidth: 0
    }

    Card {
        visible: panel.input || panel.output
        contentItem: ColumnLayout {
            spacing: 9
            RowLayout {
                Layout.fillWidth: true
                WebIcon {
                    name: panel.input ? "mic" : "volume"
                    ink: panel.colors.accent
                    implicitWidth: 20
                    implicitHeight: 20
                }
                Caption {
                    text: panel.title
                    font.weight: Font.DemiBold
                    color: panel.colors.foreground
                }
                WebButton {
                    colors: panel.colors
                    text: qsTr("Refresh")
                    plain: true
                    horizontalInset: 8
                    onClicked: panel.refresh()
                }
            }
            Choice {
                id: picker
                objectName: panel.input ? "inputDeviceChoice" : "outputDeviceChoice"
                model: panel.devices
                currentIndex: panel.index
                enabled: !panel.android || panel.output
                displayText: panel.missing ? qsTr("Device unavailable") : currentText
                Accessible.name: panel.title
                onActivated: panel.select(String(currentValue ?? ""))
            }
            Caption {
                visible: !panel.missing && picker.contentItem.truncated === true
                text: picker.currentText
            }
            Caption {
                visible: panel.missing || (panel.android && panel.input)
                text: panel.missing ? qsTr("Reconnect this device or select another one.")
                    : qsTr("Android pairs the microphone with the call output. Change it in Sound.")
            }
            Caption {
                visible: panel.android && panel.output && panel.devices.length > 0 && !!panel.devices[0].activeName
                text: qsTr("Current route · %1").arg(panel.devices[0]?.activeName || "")
            }
            Action {
                visible: panel.device.length > 0
                text: qsTr("Use system default")
                onClicked: panel.select("")
            }
            Action {
                visible: panel.inCall
                highlighted: panel.input ? panel.directory.microphone : !panel.directory.deafened
                enabled: !panel.input || panel.directory.microphone || !panel.missing
                text: panel.input
                    ? (panel.directory.microphone ? qsTr("Mute microphone") : qsTr("Turn on microphone"))
                    : (panel.directory.deafened ? qsTr("Unmute speakers") : qsTr("Mute speakers"))
                glyph: panel.input
                    ? (panel.directory.microphone ? "mic" : "micOff")
                    : (panel.directory.deafened ? "volumeOff" : "volume")
                onClicked: panel.input ? panel.directory.toggleMicrophone() : panel.directory.toggleSpeakers()
            }
        }
    }
    Card {
        visible: panel.input
        contentItem: ColumnLayout {
            spacing: 9
            Caption { visible: micModeChoice.visible; text: qsTr("Microphone processing") }
            Choice {
                id: micModeChoice
                visible: !panel.android && Qt.platform.os === "windows"
                objectName: "micModeChoice"
                model: [
                    { name: qsTr("Automatic level control"), id: "auto" },
                    { name: qsTr("Off (raw signal)"), id: "off" }
                ]
                currentIndex: panel.directory.micMode === "off" ? 1 : 0
                Accessible.name: qsTr("Microphone processing")
                onActivated: panel.directory.setMicMode(String(currentValue ?? "auto"))
            }
            Caption {
                text: panel.directory.screenAudio || panel.directory.microphone
                    ? qsTr("Mute your microphone and stop sharing audio before the local test.")
                    : panel.check === "failed" ? qsTr("Check microphone access and audio devices.")
                    : panel.check === "ready" ? qsTr("Listen once. The sample is deleted after 30 seconds.")
                    : qsTr("Record two seconds locally. Nobody in the call will hear the sample.")
            }
            ProgressBar {
                objectName: "micLevelMeter"
                visible: panel.check === "recording" || panel.check === "ready"
                Layout.fillWidth: true
                from: 0
                to: 100
                value: panel.directory.microphoneCheckLevel
                palette.highlight: panel.colors.accent
                Accessible.name: qsTr("Microphone level")
            }
            Action {
                objectName: "testMicrophoneButton"
                text: panel.check === "recording" ? qsTr("Stop recording")
                    : panel.check === "playing" ? qsTr("Stop playback")
                    : panel.check === "ready" ? qsTr("Listen once") : qsTr("Test microphone")
                glyph: panel.check === "ready" ? "volume" : "mic"
                highlighted: panel.check === "ready" || panel.check === "recording"
                enabled: !panel.missing && !panel.directory.microphone && !panel.directory.screenAudio && panel.check !== "permission"
                onClicked: {
                    if (panel.check === "ready") panel.directory.playMicrophoneCheck()
                    else if (panel.check === "recording" || panel.check === "playing") panel.directory.stopMicrophoneCheck()
                    else panel.directory.startMicrophoneCheck()
                }
            }
            Action {
                visible: panel.check === "ready"
                text: qsTr("Delete sample")
                onClicked: panel.directory.stopMicrophoneCheck()
            }
        }
    }
    Card {
        visible: panel.output
        contentItem: ColumnLayout {
            spacing: 9
            Caption { text: qsTr("Master volume · %1%").arg(Math.round(masterVolumeSlider.value * 100)) }
            Slider {
                id: masterVolumeSlider
                objectName: "masterVolumeSlider"
                Layout.fillWidth: true
                from: 0
                to: 1
                stepSize: 0.01
                value: panel.directory.masterVolume
                palette.highlight: panel.colors.accent
                Accessible.name: qsTr("Master volume")
                onMoved: panel.directory.setMasterVolume(value)
            }
            Action {
                objectName: "testOutputButton"
                text: qsTr("Test output")
                glyph: "volume"
                enabled: !panel.missing && !panel.directory.screenAudio
                onClicked: panel.testFailed = !panel.directory.previewCue("join", 60, panel.directory.audioOutputDevice)
            }
            Caption {
                visible: panel.testFailed || panel.directory.screenAudio
                text: panel.directory.screenAudio ? qsTr("Paused while sharing system audio") : qsTr("Check your output device")
            }
            CheckBox {
                objectName: "speakingBorderToggle"
                Layout.fillWidth: true
                text: qsTr("Show speaking border")
                checked: panel.directory.speakingBorder
                onToggled: panel.directory.setSpeakingBorder(checked)
            }
            Action {
                text: qsTr("Notification sounds")
                glyph: "volume"
                onClicked: panel.cuesRequested()
            }
            Action {
                objectName: "callNotificationSettings"
                visible: panel.android
                text: qsTr("Call notifications")
                glyph: "bell"
                onClicked: panel.directory.openCallNotifications()
            }
            Caption {
                objectName: "callNotificationsOff"
                visible: panel.android && panel.callNotificationsBlocked
                text: qsTr("Call notifications") + " · " + qsTranslate("PersonalSettings", "Off")
                color: panel.colors.warning
            }
        }
    }
    Card {
        visible: panel.section === 5
        contentItem: ColumnLayout {
            spacing: 10
            ShareSourceTabs {
                visible: panel.directory.applicationSourceAvailable
                directory: panel.directory
            }
            Caption {
                color: panel.colors.foreground
                font.weight: Font.DemiBold
                text: panel.directory.sharing ? panel.directory.activeScreenName
                    : panel.directory.shareApplication ? qsTr("Application quality") : qsTr("Screen quality")
            }
            Choice {
                objectName: "screenQualityChoice"
                model: [
                    { name: qsTr("Standard · 1080p, up to 60 fps"), id: "basic" },
                    { name: qsTr("Slides · 1080p, up to 15 fps"), id: "economy" },
                    { name: qsTr("Maximum · 2160p, up to 60 fps"), id: "max" }
                ]
                enabled: !panel.directory.sharing
                currentIndex: panel.directory.shareQuality === "max" ? 2 : panel.directory.shareQuality === "economy" ? 1 : 0
                Accessible.name: panel.directory.shareApplication ? qsTr("Application quality") : qsTr("Screen quality")
                onActivated: panel.directory.shareQuality = String(currentValue)
            }
            Caption {
                text: !panel.inCall ? qsTr("Start sharing during a call.")
                    : panel.android && panel.directory.shareApplication ? qsTr("Select one app in the Android dialog. Check the source before sharing.")
                    : panel.android ? qsTr("Confirm screen sharing in the Android dialog.")
                    : qsTr("System audio can include sounds from other windows.")
            }
            Action {
                visible: panel.inCall && panel.directory.canShareScreen
                text: panel.directory.sharing ? qsTr("Stop sharing")
                    : panel.directory.shareApplication ? qsTr("Choose an application") : qsTr("Share screen")
                glyph: panel.directory.sharing ? "screen" : "screenOff"
                highlighted: !panel.directory.sharing
                onClicked: {
                    if (panel.directory.sharing) panel.directory.stopSharing()
                    else panel.shareRequested()
                }
            }
            Action {
                visible: panel.inCall && panel.directory.sharing
                text: panel.directory.screenAudio ? qsTr("Stop sharing audio") : qsTr("Share system audio")
                glyph: panel.directory.screenAudio ? "screenAudio" : "screenAudioOff"
                highlighted: panel.directory.screenAudio
                onClicked: panel.directory.toggleScreenAudio()
            }
        }
    }
}
