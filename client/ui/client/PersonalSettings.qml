pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import VideoVibeClient

Dialog {
    id: settings
    required property LobbyDirectory directory
    property bool compact: parent && (parent.width / scale <= 640 || parent.height / scale <= 500)
    property bool showServerAction: false
    property bool android: Qt.platform.os === "android"
    property string androidBuildLabel: ""
    property bool callNotificationsBlocked: false
    readonly property var colors: directory.appearance
    readonly property bool inCall: directory.callState === LobbyDirectory.InCall
    property int section: 0
    // Keep edits across tabs, but do not build either list just to adjust text.
    property bool visitedHotkeys: false
    property bool visitedCues: false
    property bool commitAppearance: false
    property string savedName
    Connections {
        target: settings.directory
        function onNicknameChanged() {
            if (!settings.visible) return
            if (profileName.text === settings.savedName) profileName.text = settings.directory.nickname
            settings.savedName = settings.directory.nickname
        }
    }
    onSectionChanged: {
        if (!android && section === 6) visitedHotkeys = true
        if (section === sections.length - 1) visitedCues = true
    }
    readonly property var sections: [
        { title: qsTr("Profile"), glyph: "users" },
        { title: qsTr("Interface"), glyph: "grid" },
        { title: qsTr("Chat"), glyph: "chat" },
        { title: qsTr("Microphone"), glyph: "mic" },
        { title: qsTr("Sound"), glyph: "volume" },
        { title: qsTr("Streaming"), glyph: "screen" }
    ].concat(android ? [] : [{ title: qsTr("Hotkeys"), glyph: "keyboard", shortLabel: qsTr("Keys") }]).concat([{ title: qsTr("Notification sounds"), shortLabel: qsTr("Alerts"), glyph: "bell" }])
    signal changeServerRequested()
    signal shareRequested()

    title: qsTr("Settings")
    modal: true
    focus: true
    parent: Overlay.overlay
    anchors.centerIn: parent
    // A scale change must not reflow the outgoing dialog. Snapshot on open.
    width: parent ? Math.min(840, Math.max(0, parent.width / scale - (compact ? 12 : 32))) : 0
    height: parent ? Math.min(640, Math.max(0, parent.height / scale - (compact ? 12 : 32))) : 0
    padding: 1

    onAboutToShow: {
        scale = directory.interfaceScale
        section = 0
        visitedHotkeys = false
        visitedCues = false
        commitAppearance = false
        directory.hotkeysSuspended = true
        savedName = directory.nickname
        profileName.text = savedName
        directory.beginProfileEdit()
        appearance.reset()
    }
    onClosed: {
        directory.hotkeysSuspended = false
        directory.cancelProfileEdit()
        if (commitAppearance) {
            commitAppearance = false
            appearance.apply()
        }
    }
    function save() {
        if (directory.avatarBusy) return
        if (hotkeyPanel.item && !hotkeyPanel.item.save()) {
            section = 6
            return
        }
        directory.applyProfileEdit(profileName.text)
        if (cuePanel.item) cuePanel.item.save()
        commitAppearance = true
        close()
    }

    FileDialog {
        id: avatarPicker
        title: qsTr("Choose a profile picture")
        nameFilters: [qsTr("Image files (*.png *.jpg *.jpeg *.webp *.gif *.bmp)")]
        onAccepted: if (settings.visible) settings.directory.chooseAvatar(selectedFile)
    }

    background: Rectangle {
        radius: settings.compact ? 17 : 24
        color: settings.colors.panel
        border.color: Qt.alpha(settings.colors.foreground, 0.12)
    }
    Overlay.modal: Rectangle { color: "#99000000" }

    header: Control {
        leftPadding: settings.compact ? 12 : 24
        rightPadding: leftPadding
        topPadding: settings.compact ? 9 : 18
        bottomPadding: topPadding + 1
        background: Item {
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Qt.alpha(settings.colors.foreground, 0.09) }
        }
        contentItem: RowLayout {
            spacing: settings.compact ? 9 : 14
            Rectangle {
                implicitWidth: settings.compact ? 31 : 42
                implicitHeight: implicitWidth
                radius: settings.compact ? 9 : 14
                color: Qt.tint(settings.colors.panel, Qt.alpha(settings.colors.accent, 0.16))
                WebIcon { anchors.centerIn: parent; name: "settings"; width: settings.compact ? 18 : 24; height: width; ink: settings.colors.accent }
            }
            Label {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: settings.title
                elide: Text.ElideRight
                color: settings.colors.foreground
                font.pixelSize: 20
                font.weight: Font.Bold
            }
            WebButton {
                objectName: "closeSettingsButton"
                colors: settings.colors
                text: qsTr("Close")
                glyph: "close"
                iconOnly: true
                round: true
                plain: true
                buttonHeight: settings.compact ? 44 : 38
                glyphSize: 18
                onClicked: settings.close()
            }
        }
    }

    contentItem: GridLayout {
        columns: settings.compact ? 1 : 2
        rowSpacing: 0
        columnSpacing: 0

        Control {
            Layout.preferredWidth: settings.compact ? -1 : 218
            Layout.fillWidth: settings.compact
            Layout.fillHeight: !settings.compact
            leftPadding: settings.compact ? 7 : 12
            rightPadding: leftPadding
            topPadding: settings.compact ? 5 : 18
            bottomPadding: topPadding
            background: Rectangle { color: Qt.tint(settings.colors.panel, Qt.alpha(settings.colors.backdrop, 0.52)) }
            contentItem: GridLayout {
                columns: settings.compact ? (settings.width > 585 ? settings.sections.length : 4) : 1
                rowSpacing: settings.compact ? 3 : 4
                columnSpacing: 3
                Repeater {
                    model: settings.sections
                    delegate: Button {
                        id: sectionButton
                        required property int index
                        required property var modelData
                        objectName: "settingSection:" + modelData.glyph
                        readonly property bool selected: settings.section === index
                        Layout.columnSpan: settings.compact && settings.width <= 585 && index === 6 && settings.sections.length === 7 ? 2 : 1
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.minimumWidth: 0
                        implicitHeight: 44
                        padding: settings.compact ? 2 : 12
                        text: modelData.title
                        hoverEnabled: true
                        ToolTip.text: text
                        ToolTip.delay: 450
                        ToolTip.visible: sectionCaption.truncated && (hovered || visualFocus)
                        Accessible.role: Accessible.PageTab
                        Accessible.name: text
                        Accessible.selected: selected
                        onClicked: {
                            settings.section = index
                            contentScroll.contentItem.contentY = 0
                        }
                        background: Rectangle {
                            radius: 12
                            color: sectionButton.down ? Qt.tint(settings.colors.panel, Qt.alpha(settings.colors.accent, 0.26))
                                   : sectionButton.selected ? Qt.tint(settings.colors.panel, Qt.alpha(settings.colors.accent, 0.17))
                                   : sectionButton.hovered ? settings.colors.raised : "transparent"
                            Behavior on color { ColorAnimation { duration: 110 } }
                            border.width: sectionButton.visualFocus ? 2 : 0
                            border.color: settings.colors.focusRing
                        }
                        contentItem: Item {
                            scale: sectionButton.down ? 0.96 : 1
                            Behavior on scale { NumberAnimation { duration: 85; easing.type: Easing.OutCubic } }
                            GridLayout {
                                width: parent.width
                                anchors.verticalCenter: parent.verticalCenter
                                columns: settings.compact ? 1 : 2
                                rowSpacing: 2
                                columnSpacing: settings.compact ? 3 : 10
                                WebIcon {
                                    Layout.alignment: Qt.AlignHCenter
                                    name: sectionButton.modelData.glyph
                                    ink: sectionButton.selected ? settings.colors.accent : settings.colors.muted
                                    implicitWidth: settings.compact ? 16 : 18
                                    implicitHeight: implicitWidth
                                }
                                Label {
                                    id: sectionCaption
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    text: settings.compact && sectionButton.modelData.shortLabel ? sectionButton.modelData.shortLabel : sectionButton.text
                                    color: sectionButton.selected ? settings.colors.foreground : settings.colors.muted
                                    font.pixelSize: settings.compact ? 11 : 14
                                    font.weight: Font.DemiBold
                                    horizontalAlignment: settings.compact ? Text.AlignHCenter : Text.AlignLeft
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }
                }
                Item { visible: !settings.compact; Layout.fillHeight: true; Layout.preferredHeight: 0 }
            }
        }

        ScrollView {
            id: contentScroll
            PaneFade {
                objectName: "settingsTransition"
                target: contentScroll
                selection: settings.section
                reduceMotion: settings.directory.reduceMotion
            }
            Layout.fillWidth: true
            Layout.fillHeight: true
            padding: settings.compact ? 10 : 30
            topPadding: settings.compact ? 12 : 22
            rightPadding: settings.compact ? padding : padding + 14
            contentWidth: availableWidth
            clip: true
            ColumnLayout {
                width: contentScroll.availableWidth
                spacing: settings.compact ? 9 : 16
                Label {
                    text: settings.sections[settings.section].title
                    color: settings.colors.foreground
                    font.pixelSize: settings.compact ? 18 : 25
                    font.weight: Font.Bold
                }
                Control {
                    Layout.fillWidth: true
                    visible: settings.section === 0
                    padding: settings.compact ? 10 : 15
                    topPadding: settings.compact ? 10 : 18
                    bottomPadding: topPadding
                    background: Rectangle {
                        radius: settings.compact ? 12 : 16
                        color: Qt.tint(settings.colors.panel, Qt.alpha(settings.colors.raised, 0.70))
                    }
                    contentItem: ColumnLayout {
                        spacing: 10
                        GridLayout {
                            Layout.fillWidth: true
                            columns: width < 188 ? 1 : 2
                            columnSpacing: 12
                            rowSpacing: 8
                            AvatarImage {
                                objectName: "profileAvatarPreview"
                                Layout.preferredWidth: 64
                                Layout.preferredHeight: 64
                                Layout.alignment: Qt.AlignVCenter
                                source: settings.directory.draftAvatar ?? ""
                                displayName: profileName.text
                                corner: 20
                                letterSize: 27
                                backdrop: settings.colors.raised
                                outline: settings.colors.outline
                                ink: settings.colors.muted
                                Accessible.name: qsTr("Profile picture")
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                spacing: 6
                                Label {
                                    Layout.fillWidth: true
                                    text: qsTr("Profile picture")
                                    font.weight: Font.Bold
                                    color: settings.colors.foreground
                                    wrapMode: Text.Wrap
                                }
                                Flow {
                                    id: photoActions
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    spacing: 6
                                    WebButton {
                                        objectName: "uploadProfileAvatarButton"
                                        colors: settings.colors
                                        buttonHeight: settings.compact ? 44 : 36
                                        horizontalInset: settings.compact ? 7 : 11
                                        glyph: photoActions.width >= 180 ? "camera" : ""
                                        width: Math.min(implicitWidth, photoActions.width)
                                        text: settings.directory.avatarBusy ? qsTr("Uploading…") : qsTr("Upload a photo")
                                        enabled: !settings.directory.avatarBusy && settings.directory.state === LobbyDirectory.Ready
                                        onClicked: avatarPicker.open()
                                    }
                                    WebButton {
                                        objectName: "removeProfileAvatarButton"
                                        colors: settings.colors
                                        buttonHeight: settings.compact ? 44 : 36
                                        glyph: "trash"
                                        plain: true
                                        ink: settings.colors.danger
                                        horizontalInset: 11
                                        width: Math.min(implicitWidth, photoActions.width)
                                        text: qsTr("Remove")
                                        visible: String(settings.directory.draftAvatar ?? "").length > 0
                                        enabled: !settings.directory.avatarBusy
                                        onClicked: settings.directory.clearAvatarDraft()
                                    }
                                }
                            }
                        }
                        Label {
                            objectName: "avatarError"
                            Layout.fillWidth: true
                            visible: text.length > 0
                            text: settings.directory.avatarError ?? ""
                            textFormat: Text.PlainText
                            color: settings.colors.danger
                            font.pixelSize: 12
                            wrapMode: Text.Wrap
                        }
                        Rectangle { Layout.fillWidth: true; Layout.topMargin: 3; implicitHeight: 1; color: Qt.alpha(settings.colors.foreground, 0.08) }
                        Label { text: qsTr("Name"); color: settings.colors.foreground; font.pixelSize: 14; font.weight: Font.DemiBold }
                        TextField {
                            id: profileName
                            objectName: "profileName"
                            Layout.fillWidth: true
                            implicitHeight: 40
                            leftPadding: 12
                            rightPadding: 12
                            placeholderText: qsTr("Your name")
                            placeholderTextColor: settings.colors.muted
                            Accessible.name: placeholderText
                            maximumLength: 40
                            selectByMouse: true
                            color: settings.colors.foreground
                            background: Rectangle {
                                radius: 10
                                color: settings.colors.backdrop
                                border.width: profileName.activeFocus ? 2 : 0
                                border.color: settings.colors.focusRing
                            }
                            onAccepted: settings.save()
                        }
                        Label {
                            visible: Qt.application.version.length > 0
                            text: "VideoVibe " + Qt.application.version
                            color: settings.colors.muted
                            font.pixelSize: 12
                        }
                        Label {
                            objectName: "androidBuildLabel"
                            Layout.fillWidth: true
                            visible: settings.android && text.length > 0
                            text: settings.androidBuildLabel
                            textFormat: Text.PlainText
                            color: settings.colors.muted
                            font.pixelSize: 12
                            wrapMode: Text.Wrap
                        }
                    }
                }
                Control {
                    Layout.fillWidth: true
                    visible: settings.section === 1 || settings.section === 2
                    padding: settings.compact ? 10 : 15
                    background: Rectangle { radius: settings.compact ? 12 : 16; color: Qt.tint(settings.colors.panel, Qt.alpha(settings.colors.raised, 0.70)) }
                    contentItem: AppearanceSettings {
                        id: appearance
                        directory: settings.directory
                        section: settings.section === 2 ? "chat" : "interface"
                    }
                }
                WebButton {
                    visible: settings.showServerAction && settings.section === 1
                    colors: settings.colors
                    text: qsTr("Change server")
                    glyph: "globe"
                    onClicked: settings.changeServerRequested()
                }
                Loader {
                    Layout.fillWidth: true
                    active: settings.visible && settings.section >= 3 && settings.section <= 5
                    visible: active
                    sourceComponent: DeviceSettings {
                        directory: settings.directory
                        section: settings.section
                        android: settings.android
                        callNotificationsBlocked: settings.callNotificationsBlocked
                        onShareRequested: settings.shareRequested()
                        onCuesRequested: {
                            settings.section = settings.sections.length - 1
                            contentScroll.contentItem.contentY = 0
                        }
                    }
                }
                Loader {
                    Layout.fillWidth: true
                    id: cuePanel
                    objectName: "settingsCueLoader"
                    active: settings.visible && settings.visitedCues
                    visible: active && settings.section === settings.sections.length - 1
                    sourceComponent: CueSettings { directory: settings.directory }
                }
                Loader {
                    Layout.fillWidth: true
                    id: hotkeyPanel
                    objectName: "settingsHotkeyLoader"
                    active: settings.visible && !settings.android && settings.visitedHotkeys
                    visible: active && settings.section === 6
                    sourceComponent: HotkeySettings { directory: settings.directory }
                }
            }
        }
    }

    footer: Control {
        id: actions
        z: 2
        leftPadding: settings.compact ? 10 : 24
        rightPadding: leftPadding
        topPadding: settings.compact ? 9 : 13
        bottomPadding: topPadding - 1
        background: Item {
            Rectangle { width: parent.width; height: 1; color: Qt.alpha(settings.colors.foreground, 0.09) }
        }
        contentItem: RowLayout {
            spacing: 10
            Item { Layout.fillWidth: true }
            WebButton {
                colors: settings.colors
                Layout.minimumWidth: 0
                Layout.preferredWidth: Math.min(settings.compact ? 112 : 138, (actions.availableWidth - 10) / 2)
                buttonHeight: 44
                horizontalInset: settings.compact ? 6 : 12
                text: qsTr("Cancel")
                onClicked: settings.close()
            }
            WebButton {
                objectName: "saveSettingsButton"
                colors: settings.colors
                Layout.minimumWidth: 0
                Layout.preferredWidth: Math.min(settings.compact ? 112 : 138, (actions.availableWidth - 10) / 2)
                buttonHeight: 44
                horizontalInset: settings.compact ? 6 : 12
                glyph: settings.compact ? "" : "check"
                text: qsTr("Save")
                highlighted: true
                enabled: !settings.directory.avatarBusy
                onClicked: settings.save()
            }
        }
    }
}
