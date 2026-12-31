pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import VideoVibeClient

Rectangle {
    id: tile
    required property var participant
    required property var colors
    property LobbyDirectory directory
    property string kind: "user"
    property var boardInfo: null
    property bool focusedTile: false
    property bool compact: false
    property bool viewerAvailable: false
    property bool manualSwapAvailable: false
    property bool inlineVideo: !board && (screen ? !!participant.screen : !!participant.camera)
    property bool controlsAwake: false
    property bool compactVolume: false
    readonly property list<Item> screenControls: [screenVisibility, viewer, compactVolumeLoader,
                                                  compactVolumeLoader.item?.levelPanel ?? null]
    property bool volumePopoverOpen: false
    readonly property bool screen: kind === "screen"
    readonly property bool board: kind === "board"
    readonly property bool screenHidden: screen && !participant.local && !!(directory?.screenHidden?.[participantId])
    readonly property bool canSaveScreenTraffic: screen && !participant.local && !!directory && directory.canSetScreenViewing(participantId)
    readonly property real videoAspect: surface.aspectRatio
    readonly property bool voiceSurface: !board && !!directory && directory.colorPalette !== "classic" && !screen && !surface.ready
    readonly property string participantId: participant.local ? "self" : (participant.id || "")
    readonly property string name: participant.name || ""
    readonly property string caption: board ? name
        : (screen ? qsTr("%1 · screen").arg(name) : name) + (participant.local ? " (" + qsTr("you") + ")" : "")
    readonly property real tileExtent: Math.min(width, height)
    readonly property bool showSpeech: visible && !!Window.window && Window.window.visibility !== Window.Minimized
                                       && Application.state !== Qt.ApplicationHidden
                                       && Application.state !== Qt.ApplicationSuspended
    readonly property real level: !board && showSpeech ? (directory?.speechLevels?.[participantId + ":" + kind] ?? 0) : 0
    readonly property bool speaking: level > 0.002
    readonly property bool speakingBorderEnabled: !directory || directory.speakingBorder
    readonly property real resonance: Math.max(0, Math.min(1, (level - 0.002) / 0.098))
    readonly property real voiceBlend: resonance * resonance * (3 - 2 * resonance)
    readonly property color voicePrimary: colors.voice1 ?? colors.accent
    readonly property color voiceSecondary: colors.voice2 ?? colors.accent
    readonly property color voiceTertiary: colors.voice3 ?? colors.accent
    readonly property var voiceColors: [voicePrimary, voiceSecondary, voiceTertiary]
    readonly property bool showScreenDot: !board && !screen && !!directory && (participant.local ? directory.sharing : !!participant.screen)
    readonly property bool screenDotHidden: participant.local ? !!(directory?.selfScreenHidden) : !!(directory?.screenHidden?.[participantId])
    readonly property bool overlayShown: tile.compact || tile.controlsAwake || tile.activeFocus || tile.volumePopoverOpen || tile.screenHidden
    signal tileActivated()
    signal viewerRequested()
    signal boardFocusRequested()
    signal hideRequested()
    signal moveTileRequested(int delta)

    function toggleScreenVisibility() {
        if (compactVolume) hideRequested()
        else if (participant.local) directory.selfScreenHidden = !directory.selfScreenHidden
        else directory.setScreenWatching(participantId, screenDotHidden)
    }

    function wakeControls() {
        controlsAwake = true
        if (screen) overlayIdleTimer.restart()
    }

    Timer {
        id: overlayIdleTimer
        interval: 2400
        onTriggered: {
            if (!tile.volumePopoverOpen && !tile.activeFocus) tile.controlsAwake = false
        }
    }

    onVolumePopoverOpenChanged: {
        if (volumePopoverOpen) {
            overlayIdleTimer.stop()
            controlsAwake = true
        } else if (screen) {
            overlayIdleTimer.restart()
        }
    }
    onActiveFocusChanged: if (activeFocus) wakeControls()

    color: board ? "#f4f4f2" : (surface.ready || screen ? "black" : colors.raised)
    border.color: activeFocus ? colors.focusRing : colors.outline
    border.width: activeFocus ? 2 : 1
    radius: 12
    clip: true
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: board ? qsTr("%1 · board (%2)").arg(name).arg(boardInfo?.viewerCount ?? 1) : caption
    function spotlight() {
        if (board) boardFocusRequested()
        else tileActivated()
    }
    Accessible.onPressAction: spotlight()
    Keys.onReturnPressed: spotlight()
    Keys.onSpacePressed: spotlight()

    HoverHandler {
        id: hover
        cursorShape: Qt.PointingHandCursor
        onHoveredChanged: if (hovered) tile.wakeControls()
        onPointChanged: if (hovered) tile.wakeControls()
    }
    TapHandler { enabled: !tile.board && !tile.compactVolume; onTapped: tile.tileActivated() }

    Loader {
        objectName: "speechBackground"
        anchors.fill: parent
        anchors.margins: 1
        active: tile.showSpeech && tile.voiceSurface && (tile.speaking || opacity > 0)
        opacity: tile.voiceSurface ? tile.voiceBlend : 0
        Behavior on opacity {
            enabled: tile.showSpeech
            NumberAnimation { duration: tile.speaking ? 380 : 640; easing.type: Easing.OutQuad }
        }
        sourceComponent: Item {
            id: wash
            Canvas {
                id: colorsCanvas
                width: 192
                height: 192
                transform: Scale {
                    xScale: wash.width / colorsCanvas.width
                    yScale: wash.height / colorsCanvas.height
                }
                readonly property real radiusX: (tile.radius - 1) * width / Math.max(1, wash.width)
                readonly property real radiusY: (tile.radius - 1) * height / Math.max(1, wash.height)
                readonly property var tones: tile.voiceColors
                onRadiusXChanged: requestPaint()
                onRadiusYChanged: requestPaint()
                onTonesChanged: requestPaint()
                onPaint: {
                    const context = getContext("2d")
                    context.clearRect(0, 0, width, height)
                    context.save()
                    context.beginPath()
                    context.roundedRect(0, 0, width, height, radiusX, radiusY)
                    context.clip()
                    // The same three elliptical gradients as the voice surface on the web.
                    const paintGlow = (cx, cy, rx, ry, shade, peak, middle, stop, edge) => {
                        context.save()
                        context.translate(cx * width, cy * height)
                        context.scale(rx * width, ry * height)
                        const glow = context.createRadialGradient(0, 0, 0, 0, 0, 1)
                        const red = Math.round(shade.r * 255)
                        const green = Math.round(shade.g * 255)
                        const blue = Math.round(shade.b * 255)
                        const withOpacity = alpha => "rgba(" + red + "," + green + "," + blue + "," + alpha + ")"
                        glow.addColorStop(0, withOpacity(peak))
                        glow.addColorStop(stop, withOpacity(middle))
                        glow.addColorStop(edge, withOpacity(0))
                        context.fillStyle = glow
                        context.fillRect(-1, -1, 2, 2)
                        context.restore()
                    }
                    paintGlow(0.59, 0.21, 0.58, 0.46, tones[2], 0.34, 0.18, 0.38, 0.87)
                    paintGlow(0.69, 0.63, 0.48, 0.73, tones[1], 0.53, 0.16, 0.43, 0.91)
                    paintGlow(0.33, 0.44, 0.66, 0.53, tones[0], 0.60, 0.21, 0.36, 0.89)
                    context.restore()
                }
            }
        }
    }

    Loader {
        objectName: "speechHalo"
        anchors.centerIn: parent
        width: tile.tileExtent * (avatar.hasImage ? 0.52 : 0.46)
        height: width
        active: tile.showSpeech && !tile.screen && !surface.ready && (tile.speaking || opacity > 0)
        opacity: tile.speaking ? (0.55 + 0.45 * tile.resonance) * (tile.voiceSurface ? 1 - 0.6 * tile.voiceBlend : 1) : 0
        scale: 1 + 0.35 * tile.resonance
        Behavior on opacity {
            enabled: tile.showSpeech
            NumberAnimation { duration: tile.speaking ? 140 : 640; easing.type: Easing.OutQuad }
        }
        Behavior on scale {
            enabled: tile.showSpeech
            NumberAnimation { duration: tile.speaking ? 120 : 300; easing.type: Easing.OutQuad }
        }
        sourceComponent: Item {
            Repeater {
                model: [
                    { opacity: 0.26, angle: 0, direction: 1, duration: 7000, breath: 1600 },
                    { opacity: 0.17, angle: 45, direction: -1, duration: 11000, breath: 2300 },
                    { opacity: 0.11, angle: 90, direction: 1, duration: 15000, breath: 3050 }
                ]
                Rectangle {
                    id: halo
                    required property int index
                    required property var modelData
                    anchors.centerIn: parent
                    width: parent.width
                    height: width * (avatar.hasImage ? 1 : 0.86)
                    radius: width * (avatar.hasImage ? 0.18 : 0.44)
                    color: Qt.alpha(tile.voiceSurface ? tile.voiceColors[index] : tile.colors.accent, modelData.opacity)
                    RotationAnimator on rotation {
                        running: tile.speaking && !avatar.hasImage
                        loops: Animation.Infinite
                        from: halo.modelData.angle
                        to: from + 360 * halo.modelData.direction
                        duration: halo.modelData.duration
                    }
                    SequentialAnimation on scale {
                        running: tile.speaking && avatar.hasImage
                        loops: Animation.Infinite
                        NumberAnimation { from: 1; to: 1.06; duration: halo.modelData.breath; easing.type: Easing.InOutSine }
                        NumberAnimation { from: 1.06; to: 1; duration: halo.modelData.breath; easing.type: Easing.InOutSine }
                    }
                }
            }
        }
    }

    VideoSurface {
        id: surface
        anchors.fill: parent
        anchors.margins: 1
        visible: tile.inlineVideo && !tile.screenHidden
        directory: tile.directory
        participant: tile.participantId
        screen: tile.screen
        mirror: !!tile.participant.local && !tile.screen && Qt.platform.os !== "android"
        Accessible.role: Accessible.Graphic
        Accessible.ignored: !ready
        Accessible.name: qsTr("Live video: %1").arg(tile.caption)
    }
    AvatarImage {
        id: avatar
        objectName: "callTileAvatar"
        anchors.centerIn: parent
        width: tile.tileExtent * 0.44
        height: width
        visible: !tile.board && !surface.ready && !tile.screen
        source: visible ? (tile.participant.local ? (tile.directory?.profileAvatar ?? "") : (tile.participant.avatar ?? "")) : ""
        displayName: tile.name
        ink: tile.voiceSurface ? tile.colors.foreground : tile.colors.muted
        photoBackdrop: tile.colors.raised
        letterSize: Math.min(80, Math.max(16, tile.tileExtent * 0.22))
        Accessible.name: qsTr("Profile picture: %1").arg(tile.name)
    }
    Loader {
        id: boardPreviewLoader
        objectName: "activeBoardPreview"
        anchors.fill: parent
        anchors.margins: 1
        active: tile.board && tile.showSpeech
        visible: active
        sourceComponent: Item {
            id: boardPreview
            readonly property bool protectedBoard: !!tile.boardInfo?.hasPassword
            readonly property var names: tile.boardInfo?.viewerNames ?? []
            readonly property var ids: tile.boardInfo?.viewerIds ?? []
            property string selected: ""
            readonly property int current: Math.max(0, ids.indexOf(selected))
            readonly property string name: names[current] ?? ""
            readonly property bool tiny: width < 188 || height < 98
            BoardCanvas {
                id: picture
                objectName: "boardPreviewCanvas"
                anchors.fill: parent
                clip: true
                enabled: false
                fillColor: "#f4f4f2"
                previewWorkspace: boardPreview.protectedBoard ? null : tile.directory?.workspace ?? null
                previewId: tile.boardInfo?.id ?? ""
                previewPeer: boardPreview.ids[boardPreview.current] ?? ""
                visible: !boardPreview.protectedBoard && previewState === "ready"
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: tile.boardFocusRequested()
            }
            Column {
                anchors.centerIn: parent
                visible: !picture.visible && !boardPreview.tiny
                spacing: 6
                BusyIndicator {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 26
                    height: width
                    visible: picture.previewState === "loading"
                    running: visible
                    Accessible.name: qsTr("Loading board…")
                }
                Label {
                    visible: picture.previewState === "failed"
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: qsTr("Preview unavailable")
                    font.pixelSize: 12
                    color: "#475569"
                }
            }
            WebButton {
                id: openBoardButton
                objectName: "openBoardTileButton"
                anchors.right: parent.right
                anchors.rightMargin: boardPreview.height < 88 ? 50 : 8
                anchors.bottom: parent.bottom
                anchors.bottomMargin: boardPreview.tiny ? 6 : 32
                colors: tile.colors
                ink: "white"
                text: boardPreview.protectedBoard ? qsTr("Open locked board") : qsTr("Open board")
                glyph: boardPreview.protectedBoard ? "lock" : "board"
                iconOnly: boardPreview.tiny || parent.width < 230
                glyphSize: 15
                buttonHeight: tile.compact ? 38 : 30
                textSize: 12
                horizontalInset: 10
                background: Rectangle { radius: 8; color: openBoardButton.hovered ? "#203c98" : "#3455bc" }
                onClicked: tile.tileActivated()
            }
            WebButton {
                id: viewerPill
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.margins: 8
                visible: !boardPreview.protectedBoard && !boardPreview.tiny && !!boardPreview.name
                colors: tile.colors
                ink: "white"
                text: boardPreview.name
                textSize: 12
                buttonHeight: tile.compact ? 36 : 28
                horizontalInset: 9
                glyphSize: 14
                glyph: boardPreview.ids.length > 1 ? "users" : "eye"
                width: Math.min(implicitWidth, Math.max(0, parent.width - focusBoardButton.width - 26))
                tooltip: boardPreview.ids.length > 1 ? qsTr("Board participants") : qsTr("Following %1").arg(boardPreview.name)
                background: Rectangle { radius: 8; color: viewerPill.hovered ? "#ec1f2937" : "#ce1f2937" }
                onClicked: if (boardPreview.ids.length > 1) viewersMenu.popup()
                Menu {
                    id: viewersMenu
                    y: viewerPill.height + 4
                    title: qsTr("Board participants")
                    Instantiator {
                        model: boardPreview.ids
                        delegate: MenuItem {
                            required property string modelData
                            required property int index
                            text: boardPreview.names[index] ?? ""
                            checkable: true
                            checked: boardPreview.current === index
                            onTriggered: boardPreview.selected = modelData
                        }
                        onObjectAdded: (index, item) => viewersMenu.insertItem(index, item)
                        onObjectRemoved: (index, item) => viewersMenu.removeItem(item)
                    }
                }
            }
            WebButton {
                id: focusBoardButton
                objectName: "focusBoardTileButton"
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 8
                opacity: tile.compact || hover.hovered || tile.activeFocus || activeFocus || tile.focusedTile ? 1 : 0.72
                colors: tile.colors
                text: tile.focusedTile ? qsTr("Exit spotlight") : qsTr("Spotlight board")
                glyph: tile.focusedTile ? "collapse" : "fullscreen"
                buttonHeight: tile.compact ? 36 : 30
                glyphSize: 16
                iconOnly: true
                ink: "white"
                background: Rectangle { radius: 7; color: focusBoardButton.hovered ? "#cc1f2937" : "#991f2937" }
                onClicked: tile.boardFocusRequested()
            }
        }
    }
    Column {
        anchors.centerIn: parent
        spacing: 6
        visible: tile.screen && !surface.ready
        WebIcon {
            anchors.horizontalCenter: parent.horizontalCenter
            name: "screen"
            width: Math.min(56, Math.max(24, Math.min(tile.width, tile.height) * 0.18))
            height: width
            ink: tile.colors.muted
        }
        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: tile.screenHidden
            text: tile.canSaveScreenTraffic ? qsTr("Hidden") : qsTr("Hidden (local)")
            color: tile.colors.muted
            font.pixelSize: 12
        }
    }
    Rectangle {
        objectName: "speechRing"
        anchors.fill: parent
        visible: surface.ready && tile.speaking && tile.speakingBorderEnabled
        radius: tile.radius
        color: "transparent"
        border.color: tile.colors.accent
        border.width: Math.round(1 + 3 * tile.resonance)
    }
    Item {
        objectName: "speechStatus"
        anchors.fill: parent
        visible: tile.speaking
        Accessible.ignored: !visible
        Accessible.role: Accessible.Indicator
        Accessible.name: tile.screen ? qsTr("Screen audio: %1").arg(tile.name) : qsTr("Speaking: %1").arg(tile.name)
    }
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 1
        height: 28
        anchors.rightMargin: tile.board && (tile.width < 190 || tile.height < 100) ? 50 : 1
        bottomLeftRadius: 11
        bottomRightRadius: 11
        gradient: Gradient {
            GradientStop { position: 0; color: tile.board ? "#d9f4f4f2" : (tile.voiceSurface ? tile.colors.voiceCaption : "transparent") }
            GradientStop { position: 1; color: tile.board ? "#f2e5e7eb" : (tile.voiceSurface ? tile.colors.voiceCaption : "#99000000") }
        }
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 9
            anchors.rightMargin: 9
            spacing: 5
            Label {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: tile.caption
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: tile.board ? "#1f2937" : (tile.voiceSurface ? tile.colors.foreground : "white")
                font.pixelSize: 13
            }
            WebIcon { visible: !tile.board && !tile.screen && !!tile.participant.deafened; name: "volumeOff"; implicitWidth: 16; implicitHeight: 16; ink: tile.colors.foreground }
            WebIcon { visible: !tile.board && !tile.screen && !tile.participant.microphone; name: "micOff"; implicitWidth: 16; implicitHeight: 16; ink: tile.colors.foreground }
            Rectangle {
                visible: !tile.board && !tile.screen && !!tile.participant.away
                implicitWidth: 9
                implicitHeight: 9
                radius: 5
                color: tile.colors.warning
                Accessible.name: qsTr("Away")
            }
            // participant-screen-dot toggle to hide/restore self:screen or remote screen shares.
            Loader {
                active: tile.showScreenDot
                visible: active
                sourceComponent: Button {
                    id: screenDot
                    objectName: "participantScreenDot"
                    implicitWidth: 22
                    implicitHeight: 22
                    padding: 0
                    hoverEnabled: true
                    text: tile.screenDotHidden ? qsTr("Show screen") : qsTr("Hide screen")
                    Accessible.name: text
                    ToolTip.text: text
                    ToolTip.delay: 450
                    ToolTip.visible: hovered || visualFocus
                    onClicked: tile.toggleScreenVisibility()
                    background: Rectangle {
                        radius: 11
                        color: screenDot.hovered ? tile.colors.accent : (tile.screenDotHidden ? "#66000000" : "#b3141e32")
                        border.width: 1
                        border.color: tile.screenDotHidden ? "#66ffffff" : tile.colors.accent
                    }
                    contentItem: WebIcon {
                        anchors.centerIn: parent
                        name: tile.screenDotHidden ? "eyeOff" : "screen"
                        width: 13
                        height: 13
                        ink: "white"
                    }
                }
            }
        }
    }

    // Remote user inline mic volume bar on hover/focus (lazy Loader keeps 0 GPU nodes when idle).
    Loader {
        id: micVolumeLoader
        objectName: "tileMicVolumeLoader"
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.leftMargin: 8
        anchors.bottomMargin: 36
        active: !tile.board && !tile.screen && !tile.participant.local && !!tile.directory
                && (hover.hovered || tile.activeFocus || tile.compact)
        visible: active
        sourceComponent: Rectangle {
            width: Math.min(168, tile.width - 16)
            height: 28
            radius: 7
            color: "#80000000"
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 5
                anchors.rightMargin: 5
                spacing: 4
                Button {
                    id: micVolMute
                    implicitWidth: 20
                    implicitHeight: 20
                    padding: 0
                    Accessible.name: qsTr("Mute participant")
                    readonly property real currentVol: tile.directory?.participantVolumes[tile.participant.id]?.microphone ?? 1
                    onClicked: tile.directory.setParticipantVolume(tile.participant.id, false, currentVol > 0 ? 0 : 1)
                    background: Rectangle { radius: 4; color: micVolMute.hovered ? "#33ffffff" : "transparent" }
                    contentItem: WebIcon {
                        anchors.centerIn: parent
                        name: micVolMute.currentVol <= 0 ? "volumeOff" : "volume"
                        width: 14
                        height: 14
                        ink: "white"
                    }
                }
                Slider {
                    id: micVolume
                    Layout.fillWidth: true
                    Layout.minimumWidth: 24
                    from: 0
                    to: 2
                    stepSize: 0.01
                    value: tile.directory?.participantVolumes[tile.participant.id]?.microphone ?? 1
                    palette.highlight: tile.colors.accent
                    Accessible.name: qsTr("Microphone volume: %1").arg(tile.name)
                    onMoved: tile.directory.setParticipantVolume(tile.participant.id, false, value)
                }
                Label {
                    visible: parent.width >= 120
                    text: Math.round(micVolume.value * 100) + "%"
                    font.pixelSize: 10
                    color: "white"
                }
            }
        }
    }

    // Manual placement swap buttons (lazy Loader).
    Loader {
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.margins: 8
        active: tile.manualSwapAvailable && !tile.board && (hover.hovered || tile.activeFocus || tile.compact)
        visible: active
        sourceComponent: Row {
            spacing: 4
            WebButton {
                colors: tile.colors
                text: qsTr("Move tile earlier")
                glyph: "chevronLeft"
                buttonHeight: 28
                glyphSize: 14
                iconOnly: true
                ink: "white"
                background: Rectangle { radius: 6; color: hovered ? "#cc1f2937" : "#801f2937" }
                onClicked: tile.moveTileRequested(-1)
            }
            WebButton {
                colors: tile.colors
                text: qsTr("Move tile later")
                glyph: "chevron"
                buttonHeight: 28
                glyphSize: 14
                iconOnly: true
                ink: "white"
                background: Rectangle { radius: 6; color: hovered ? "#cc1f2937" : "#801f2937" }
                onClicked: tile.moveTileRequested(1)
            }
        }
    }

    // The Windows expand glyph opens the same video feed full screen. The
    // existing detached viewer is still available from its own window button.
    Loader {
        id: expanded
        objectName: "expandedVideoLoader"
        active: false
        readonly property bool canShow: tile.viewerAvailable && tile.inlineVideo && tile.visible && !tile.screenHidden
            && !!tile.Window.window?.visible && tile.Window.window.visibility !== Window.Minimized
        onCanShowChanged: if (!canShow) active = false
        sourceComponent: Window {
            id: full
            objectName: "expandedVideoWindow"
            transientParent: tile.Window.window
            title: tile.caption
            color: "black"
            flags: Qt.Window | Qt.FramelessWindowHint
            Component.onCompleted: {
                const display = tile.Window.window?.screen
                if (display) full.screen = display
                showFullScreen()
                requestActivate()
            }
            function dismiss() {
                hide()
                expanded.active = false
                viewer.forceActiveFocus(Qt.OtherFocusReason)
                tile.wakeControls()
            }
            onClosing: event => { event.accepted = false; dismiss() }
            Shortcut { sequence: "Escape"; autoRepeat: false; onActivated: full.dismiss() }
            VideoSurface {
                anchors.fill: parent
                directory: tile.directory
                participant: tile.participantId
                screen: tile.screen
                mirror: !!tile.participant.local && !tile.screen
                Accessible.role: Accessible.Graphic
                Accessible.name: tile.caption
            }
            TapHandler { onDoubleTapped: full.dismiss() }
            HoverHandler { onPointChanged: idle.restart() }
            Timer { id: idle; running: true; interval: 2200 }
            Row {
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.margins: 16
                spacing: 6
                opacity: idle.running || detached.hovered || restore.hovered || conceal.hovered
                         || detached.visualFocus || restore.visualFocus || conceal.visualFocus ? 1 : 0
                Behavior on opacity {
                    enabled: !tile.directory?.reduceMotion
                    NumberAnimation { duration: 100; easing.type: Easing.OutCubic }
                }
                WebButton {
                    id: conceal
                    objectName: "hideExpandedScreen"
                    visible: tile.screen && !!tile.directory
                    colors: tile.colors
                    iconOnly: true
                    glyph: "eyeOff"
                    ink: "white"
                    text: tile.participant.local ? qsTr("Hide screen share") : qsTr("Hide screen")
                    background: Rectangle { radius: 8; color: conceal.hovered ? "#cc435377" : "#b3222c40" }
                    onClicked: {
                        full.dismiss()
                        tile.toggleScreenVisibility()
                    }
                }
                WebButton {
                    id: detached
                    objectName: "openDetachedVideo"
                    colors: tile.colors
                    iconOnly: true
                    glyph: "external"
                    ink: "white"
                    text: tile.screen ? qsTr("Open shared-screen window") : qsTr("View camera: %1").arg(tile.name)
                    background: Rectangle { radius: 8; color: detached.hovered ? "#cc435377" : "#b3222c40" }
                    onClicked: { full.dismiss(); tile.viewerRequested() }
                }
                WebButton {
                    id: restore
                    objectName: "restoreVideoTile"
                    colors: tile.colors
                    iconOnly: true
                    glyph: "collapse"
                    ink: "white"
                    text: qsTr("Exit full screen (Esc)")
                    background: Rectangle { radius: 8; color: restore.hovered ? "#cc435377" : "#b3222c40" }
                    onClicked: full.dismiss()
                }
            }
        }
    }

    WebButton {
        id: viewer
        objectName: "expandVideoButton"
        anchors.right: tile.compactVolume && tile.height < 132 ? screenVisibility.left : parent.right
        anchors.top: tile.screen ? undefined : parent.top
        anchors.bottom: tile.screen ? parent.bottom : undefined
        anchors.margins: 8
        anchors.bottomMargin: 36
        visible: tile.viewerAvailable && !tile.screenHidden
        opacity: tile.screen ? (tile.overlayShown ? 1 : 0) : (tile.compact || hover.hovered || tile.activeFocus || activeFocus ? 1 : 0)
        Behavior on opacity { NumberAnimation { duration: 140 } }
        colors: tile.colors
        text: Qt.platform.os === "windows" ? qsTr("Full screen")
            : tile.screen ? qsTr("Open shared-screen window") : qsTr("View camera: %1").arg(tile.name)
        glyph: "fullscreen"
        buttonHeight: tile.compact ? 38 : 32
        glyphSize: 18
        iconOnly: true
        ink: "white"
        background: Rectangle { radius: 7; color: viewer.hovered ? "#b3000000" : "#70000000" }
        onClicked: {
            if (Qt.platform.os === "windows" && expanded.canShow) expanded.active = true
            else tile.viewerRequested()
        }
    }

    WebButton {
        id: screenVisibility
        objectName: tile.compactVolume ? "boardScreenClose" : "screenVisibility"
        anchors.right: viewer.visible && !tile.compactVolume ? viewer.left : parent.right
        anchors.top: tile.compactVolume ? parent.top : undefined
        anchors.bottom: tile.compactVolume ? undefined : parent.bottom
        anchors.margins: tile.compactVolume ? 12 : 8
        anchors.bottomMargin: 36
        visible: tile.screen && !!tile.directory
        opacity: tile.compactVolume || tile.overlayShown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 140 } }
        colors: tile.colors
        text: tile.participant.local ? qsTr("Hide screen share")
            : (tile.screenHidden ? qsTr("Show screen") : qsTr("Hide screen"))
        glyph: tile.compactVolume ? "close" : tile.screenHidden ? "screen" : "eyeOff"
        buttonHeight: tile.compact ? 38 : 32
        glyphSize: 16
        iconOnly: true
        ink: "white"
        background: Rectangle { radius: 7; color: screenVisibility.hovered ? "#b3000000" : "#70000000" }
        onClicked: tile.toggleScreenVisibility()
    }

    // Standard screen volume slider (lobby tile) OR compact volume button + popover (board floating window).
    Loader {
        id: screenVolumeLoader
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.leftMargin: 8
        anchors.bottomMargin: 36
        active: tile.screen && !tile.participant.local && surface.ready && !!tile.directory && !tile.compactVolume
        visible: active && tile.overlayShown
        opacity: tile.overlayShown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 140 } }
        sourceComponent: Rectangle {
            width: Math.min(180, tile.width * 0.42)
            height: 32
            radius: 7
            color: "#6b000000"
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 6
                anchors.rightMargin: 6
                spacing: 5
                WebIcon { name: "volume"; implicitWidth: 15; implicitHeight: 15; ink: "white" }
                Slider {
                    id: screenVolume
                    Layout.fillWidth: true
                    Layout.minimumWidth: 12
                    from: 0
                    to: 2
                    value: tile.directory?.participantVolumes[tile.participant.id]?.screen ?? 1
                    stepSize: 0.01
                    palette.highlight: tile.colors.accent
                    Accessible.name: qsTr("Screen volume: %1").arg(tile.name)
                    onMoved: {
                        tile.wakeControls()
                        tile.directory.setParticipantVolume(tile.participant.id, true, value)
                    }
                }
                Label {
                    visible: parent.width >= 120
                    text: Math.round(screenVolume.value * 100) + "%"
                    font.pixelSize: 10
                    color: "white"
                }
            }
        }
    }

    Loader {
        id: compactVolumeLoader
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.leftMargin: 8
        anchors.bottomMargin: 36
        active: tile.screen && !tile.participant.local && surface.ready && !!tile.directory && tile.compactVolume
        visible: active && (tile.overlayShown || tile.volumePopoverOpen)
        opacity: tile.overlayShown || tile.volumePopoverOpen ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 140 } }
        sourceComponent: Item {
            readonly property alias levelPanel: volumePanel
            width: volButton.width
            height: volButton.height
            WebButton {
                id: volButton
                colors: tile.colors
                readonly property real curVol: tile.directory?.participantVolumes[tile.participant.id]?.screen ?? 1
                text: qsTr("Screen volume: %1").arg(tile.name)
                glyph: curVol <= 0 ? "volumeOff" : "volume"
                buttonHeight: tile.compact ? 38 : 32
                glyphSize: 16
                iconOnly: true
                ink: "white"
                background: Rectangle { radius: 7; color: volButton.hovered || tile.volumePopoverOpen ? "#b3293a50" : "#a6141b26" }
                onClicked: tile.volumePopoverOpen = !tile.volumePopoverOpen
            }
            Rectangle {
                id: volumePanel
                visible: tile.volumePopoverOpen
                x: 0
                y: -44
                width: Math.min(200, Math.max(120, tile.width - 16))
                height: 36
                radius: 7
                color: "#d1293a50"
                border.width: 1
                border.color: "#33f5f9ff"
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    spacing: 6
                    Slider {
                        id: popVol
                        Layout.fillWidth: true
                        from: 0
                        to: 2
                        stepSize: 0.01
                        value: tile.directory?.participantVolumes[tile.participant.id]?.screen ?? 1
                        palette.highlight: tile.colors.accent
                        Accessible.name: qsTr("Screen volume: %1").arg(tile.name)
                        onMoved: {
                            tile.wakeControls()
                            tile.directory.setParticipantVolume(tile.participant.id, true, value)
                        }
                    }
                    Label {
                        text: Math.round(popVol.value * 100) + "%"
                        font.pixelSize: 11
                        color: "white"
                    }
                }
            }
        }
    }
}
