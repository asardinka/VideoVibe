pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import QtQuick.Effects
import VideoVibeClient

Item {
    id: boards
    required property LobbyDirectory directory
    readonly property var workspace: directory.workspace
    readonly property var participants: directory.participants
    required property var colors
    property bool compact: false
    property size windowViewport: Qt.size(0, 0)
    property rect safeInsets: Qt.rect(0, 0, 0, 0)
    property bool chatting: false
    property bool stageControlsFolded: false
    property bool peopleOpen: false
    readonly property var viewers: workspace.boardViewers
    readonly property string followedName: viewers.find(peer => peer.id === (editorLoader.item?.canvasItem?.following ?? ""))?.name ?? ""
    property bool checkpointsOpen: false
    property bool paletteEditorOpen: false
    property string paletteDraftHex: "#1f2937"
    readonly property var lobbyOnlyPeers: {
        const onBoardIds = {}
        for (const v of viewers) onBoardIds[v.id] = true
        return participants.filter(p => !onBoardIds[p.id])
    }
    property bool ownPreview: false
    function watching(id: string): bool {
        return id === "self" ? ownPreview : !directory.screenHidden[id]
    }
    property var screenIds: []
    readonly property var screenSources: (directory.sharing
        ? [{ id: "self", name: directory.nickname, local: true, screen: true }] : [])
        .concat(participants.filter(peer => peer.screen))
    readonly property var screenPeers: {
        const peers = {}
        for (const peer of screenSources) peers[peer.id] = peer
        return peers
    }
    readonly property var currentBoard: workspace.boards.find(board => board.id === workspace.boardId) ?? ({})
    onScreenSourcesChanged: {
        const ids = screenSources.map(peer => peer.id)
        if (ids.length === screenIds.length && ids.every((id, index) => id === screenIds[index])) return
        if (!ids.includes("self")) ownPreview = false
        screenIds = ids
    }
    signal settingsRequested()
    readonly property color ink: colors.foreground
    readonly property color muted: colors.muted
    readonly property color border: colors.outline
    property string managementId
    property string exportStatus
    readonly property bool openedBoard: workspace.boardId.length > 0
    readonly property bool dialogOpen: create.visible || settings.visible || deleteBoard.visible || boardPassword.visible
    onOpenedBoardChanged: {
        if (!openedBoard) {
            chatting = false
            ownPreview = false
            peopleOpen = false
            checkpointsOpen = false
            paletteEditorOpen = false
        }
    }
    function back() {
        if (settings.visible) settings.close()
        else if (create.visible) create.close()
        else if (openedBoard) {
            chatting = false
            if (editorLoader.item && editorLoader.item.canvasItem) editorLoader.item.canvasItem.cancel()
            workspace.closeBoard()
        }
    }

    function dismissOverlay() {
        if (InputMethod.visible) InputMethod.hide()
        else if (undoConfirmation.visible) undoConfirmation.close()
        else if (deleteBoard.visible) deleteBoard.close()
        else if (boardPassword.visible) boardPassword.close()
        else if (settings.visible || create.visible) back()
        else if (paletteEditorOpen) paletteEditorOpen = false
        else if (peopleOpen) peopleOpen = false
        else if (checkpointsOpen) checkpointsOpen = false
        else if (chatting) chatting = false
        else if (editorLoader.item?.canvasItem?.following) editorLoader.item.canvasItem.follow("")
        else back()
    }

    function manage(board) {
        managementId = board.id
        changedName.text = board.name
        changedPermissions.checked = board.allowEdit
        settings.open()
    }

    function showScreen(id: string, open: bool) {
        if (id === "self") ownPreview = open
        else directory.setScreenWatching(id, open)
    }

    function useCheckpoint(number: int, shared: bool, remove: bool) {
        const canvas = editorLoader.item?.canvasItem
        if (!canvas) return
        canvas.useCheckpoint(number, shared, remove)
        canvas.forceActiveFocus()
    }

    Connections {
        target: boards.workspace
        // A newly received edit changes the command's target. Ask again for the new head.
        function onBoardChanged() {
            if (undoConfirmation.visible) undoConfirmation.close()
        }
        function onRoomChanged() {
            if (!boards.workspace.active) create.close()
            if (boards.workspace.canManageRoom) return
            const allowed = id => boards.workspace.boards.some(board => board.id === id && board.canManage)
            if ((settings.visible || deleteBoard.visible) && !allowed(boards.managementId)) {
                deleteBoard.close()
                settings.close()
            }
            if (boardPassword.visible && !allowed(boards.workspace.boardId)) boardPassword.close()
        }
    }

    // The overlay is in window coordinates even when the sidebar is scaled.
    // Share its remaining space with the editor when a soft keyboard opens.
    readonly property size overlaySize: windowViewport.width > 0 ? windowViewport
        : Qt.size(Overlay.overlay?.width ?? 0, Overlay.overlay?.height ?? 0)
    readonly property real overlayWidth: Math.max(0, overlaySize.width - safeInsets.x - safeInsets.width)
    readonly property real overlayHeight: Math.max(0, Math.min(overlaySize.height - safeInsets.height,
        InputMethod.visible && InputMethod.keyboardRectangle.y > 0
            ? InputMethod.keyboardRectangle.y : overlaySize.height) - safeInsets.y)

    component BoardDialog: Dialog {
        parent: Overlay.overlay
        x: boards.safeInsets.x + (boards.overlayWidth - width) / 2
        y: boards.safeInsets.y + (boards.overlayHeight - height) / 2
        width: Math.min(420, Math.max(0, boards.overlayWidth - 24))
        height: Math.min(implicitHeight, Math.max(0, boards.overlayHeight - 12))
        modal: true
        onAboutToHide: if (boards.compact) InputMethod.hide()
    }

    component FormScroll: ScrollView {
        id: formScroll
        default property alias fields: column.data
        clip: true
        contentWidth: availableWidth
        contentHeight: column.implicitHeight
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
        ColumnLayout {
            id: column
            width: formScroll.availableWidth
        }
    }

    BoardDialog {
        id: undoConfirmation
        title: qsTr("Undo shared edit")
        standardButtons: Dialog.Cancel
        contentItem: ColumnLayout {
            Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: qsTr("Undo the last change for everyone? It may belong to another participant.")
            }
            Button {
                objectName: "confirmSharedUndo"
                text: qsTr("Undo")
                enabled: boards.workspace.canUndoShared
                onClicked: {
                    undoConfirmation.close()
                    boards.workspace.undoShared()
                }
            }
        }
    }

    BoardDialog {
        id: create
        title: qsTr("New board")
        standardButtons: Dialog.Cancel
        onOpened: { name.clear(); newPassword.clear(); collaborative.checked = true; name.forceActiveFocus() }
        contentItem: FormScroll {
            objectName: "newBoardForm"
            TextField {
                id: name
                objectName: "newBoardName"
                Layout.fillWidth: true
                maximumLength: 60
                placeholderText: qsTr("Board name")
                Accessible.name: placeholderText
                onAccepted: createButton.clicked()
            }
            TextField {
                id: newPassword
                Layout.fillWidth: true
                placeholderText: qsTr("Board password (optional)")
                Accessible.name: placeholderText
                echoMode: TextInput.Password
            }
            CheckBox { id: collaborative; text: qsTr("Allow others to edit"); checked: true }
            Button {
                id: createButton
                objectName: "createBoardButton"
                text: qsTr("Create board")
                highlighted: true
                enabled: name.text.trim().length > 0
                onClicked: {
                    if (!enabled) return
                    boards.workspace.createBoard(name.text, newPassword.text, collaborative.checked)
                    create.close()
                }
            }
        }
        onClosed: newPassword.clear()
    }

    BoardDialog {
        id: settings
        title: qsTr("Board settings")
        standardButtons: Dialog.Cancel
        onClosed: changedPassword.clear()
        contentItem: FormScroll {
            objectName: "boardSettingsForm"
            TextField { id: changedName; Layout.fillWidth: true; maximumLength: 60; placeholderText: qsTr("Board name") }
            CheckBox { id: changedPermissions; text: qsTr("Allow others to edit") }
            Button {
                text: qsTr("Save board settings")
                enabled: changedName.text.trim().length > 0
                onClicked: {
                    boards.workspace.renameBoard(boards.managementId, changedName.text, changedPermissions.checked)
                    settings.close()
                }
            }
            TextField {
                id: changedPassword
                Layout.fillWidth: true
                placeholderText: qsTr("New board password")
                echoMode: TextInput.Password
            }
            Button {
                text: qsTr("Set password")
                enabled: changedPassword.text.trim().length > 0
                onClicked: { boards.workspace.setBoardPassword(boards.managementId, changedPassword.text); settings.close() }
            }
            Button {
                text: qsTr("Remove password")
                onClicked: { boards.workspace.setBoardPassword(boards.managementId, ""); settings.close() }
            }
            Button { text: qsTr("Delete board…"); onClicked: deleteBoard.open() }
        }
    }

    Dialog {
        id: deleteBoard
        title: qsTr("Delete board?")
        anchors.centerIn: Overlay.overlay
        modal: true
        standardButtons: Dialog.Yes | Dialog.No
        onAccepted: { boards.workspace.deleteBoard(boards.managementId); settings.close() }
    }

    BoardDialog {
        id: boardPassword
        title: boards.currentBoard.hasPassword ? qsTr("Change board password") : qsTr("Set board password")
        standardButtons: Dialog.Cancel | Dialog.Save
        onOpened: {
            newStagePassword.clear()
            newStagePassword.forceActiveFocus()
        }
        onAccepted: boards.workspace.setBoardPassword(boards.workspace.boardId, newStagePassword.text)
        onClosed: newStagePassword.clear()
        contentItem: TextField {
            id: newStagePassword
            maximumLength: 64
            placeholderText: qsTr("Leave empty to remove the password")
            echoMode: TextInput.Password
            onAccepted: boardPassword.accept()
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: 3
        anchors.leftMargin: 8
        anchors.rightMargin: 8
        anchors.bottomMargin: 10
        spacing: 7

        WebButton {
            id: newBoard
            objectName: "newBoardButton"
            colors: boards.colors
            Layout.fillWidth: true
            buttonHeight: boards.width < 370 && Qt.platform.os === "android" ? 44 : 39
            text: qsTr("New board")
            glyph: "plus"
            enabled: boards.workspace.boards.length < boards.workspace.maxBoards
            background: Rectangle {
                radius: 10
                color: Qt.tint(boards.colors.panel, Qt.alpha(boards.colors.accent, newBoard.hovered ? 0.27 : 0.17))
                border.width: newBoard.visualFocus ? 2 : 0
                border.color: boards.colors.focusRing
            }
            onClicked: create.open()
        }

        Label {
            Layout.fillWidth: true
            color: boards.colors.danger
            visible: text.length > 0 && !boards.openedBoard
            text: boards.workspace.boardError
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
        }

        ListView {
            id: boardList
            objectName: "roomBoardList"
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 7
            model: boards.workspace.boards
            ScrollBar.vertical: ScrollBar {}
            Column {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 22
                spacing: 5
                visible: boardList.count === 0
                WebIcon { anchors.horizontalCenter: parent.horizontalCenter; name: "grid"; implicitWidth: 24; implicitHeight: 24; ink: boards.muted }
                Label { text: qsTr("No boards in this room."); color: boards.muted; font.pixelSize: 12 }
            }
            delegate: Control {
                id: boardRow
                required property var modelData
                readonly property bool broadcast: visible && !boards.openedBoard && !modelData.hasPassword
                    && boards.workspace.activeBoards.some(active => active.id === modelData.id)
                width: boardList.width
                padding: 6
                background: Rectangle { radius: 12; color: Qt.alpha(boards.ink, 0.05) }
                contentItem: RowLayout {
                    spacing: 4
                    Button {
                        id: openBoard
                        objectName: "openBoard:" + boardRow.modelData.id
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        implicitHeight: 44
                        padding: 3
                        Accessible.name: qsTr("Open board %1").arg(boardRow.modelData.name)
                        Accessible.description: boardRow.modelData.hasPassword && !boardRow.modelData.canManage ? qsTr("Password required") : ""
                        onClicked: boards.workspace.openBoard(boardRow.modelData.id, "")
                        background: Rectangle {
                            radius: 9
                            color: openBoard.hovered ? Qt.alpha(boards.ink, 0.05) : "transparent"
                            border.width: openBoard.visualFocus ? 2 : 0
                            border.color: boards.colors.focusRing
                        }
                        contentItem: RowLayout {
                            spacing: 8
                            Rectangle {
                                implicitWidth: boardRow.broadcast ? 48 : 30
                                implicitHeight: 30
                                radius: 6
                                color: Qt.alpha(boards.colors.accent, 0.16)
                                WebIcon { anchors.centerIn: parent; name: "pencil"; width: 17; height: 17; ink: boards.colors.accent }
                                Loader {
                                    anchors.fill: parent
                                    active: boardRow.broadcast
                                    sourceComponent: BoardCanvas {
                                        objectName: "boardThumbnail:" + boardRow.modelData.id
                                        previewWorkspace: boards.workspace
                                        previewId: boardRow.modelData.id
                                        visible: previewState === "ready"
                                        clip: true
                                        enabled: false
                                    }
                                }
                            }
                            Label {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                text: boardRow.modelData.name
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                font.weight: Font.DemiBold
                            }
                            WebIcon { name: "lock"; visible: !!boardRow.modelData.hasPassword; implicitWidth: 15; implicitHeight: 15; ink: boards.muted }
                            WebIcon { name: "eye"; visible: !boardRow.modelData.allowEdit; implicitWidth: 15; implicitHeight: 15; ink: boards.muted }
                            WebIcon { name: "chevron"; implicitWidth: 14; implicitHeight: 14; ink: boards.muted }
                        }
                    }
                    WebButton {
                        visible: boardRow.modelData.canManage
                        colors: boards.colors
                        text: qsTr("Settings")
                        glyph: "settings"
                        plain: true
                        iconOnly: true
                        onClicked: boards.manage(boardRow.modelData)
                    }
                }
            }
        }
    }

    Loader {
        id: editorLoader
        active: boards.openedBoard
        sourceComponent: Popup {
            id: editor
            readonly property alias canvasItem: boardCanvas
            parent: Overlay.overlay
            modal: true
            focus: true
            visible: boards.openedBoard
            padding: 0
            x: boards.safeInsets.x
            y: boards.safeInsets.y
            width: boards.overlayWidth
            height: boards.overlayHeight
            closePolicy: Popup.NoAutoClose
            background: Rectangle { color: boards.colors.backdrop }

            FileDialog {
                id: imagePicker
                title: qsTr("Choose an image")
                nameFilters: [qsTr("Images (*.png *.jpg *.jpeg *.webp *.bmp *.gif)")]
                onAccepted: boards.workspace.addBoardImage(selectedFile, boardCanvas.center)
            }
            FileDialog {
                id: exportPicker
                title: qsTr("Save board as PDF")
                fileMode: FileDialog.SaveFile
                defaultSuffix: "pdf"
                nameFilters: [qsTr("PDF (*.pdf)")]
                onAccepted: boardCanvas.savePdf(selectedFile)
            }
            ColorDialog {
                id: customColor
                onAccepted: {
                    dock.changeSwatch(selectedColor)
                    boards.paletteEditorOpen = false
                }
            }

            onOpened: {
                InputMethod.hide()
                boards.stageControlsFolded = boards.compact
                if (boards.workspace.boardReady) boardCanvas.forceActiveFocus()
            }
            onClosed: {
                boards.chatting = false
                boards.ownPreview = false
                boards.peopleOpen = false
                boards.checkpointsOpen = false
                boards.paletteEditorOpen = false
            }

            contentItem: Item {
              FocusScope {
                id: scene
                NumberAnimation {
                    target: scene
                    property: "opacity"
                    from: 0.78; to: 1; duration: 115; easing.type: Easing.OutCubic
                    Component.onCompleted: if (!boards.directory.reduceMotion) start()
                }
                readonly property real uiScale: boards.directory.interfaceScale || 1
                property int windowOrder: 20
                width: parent.width / uiScale
                height: parent.height / uiScale
                scale: uiScale
                transformOrigin: Item.TopLeft
                focus: true
                Keys.onEscapePressed: boards.dismissOverlay()
                Shortcut {
                    sequence: "Back"
                    context: Qt.ApplicationShortcut
                    autoRepeat: false
                    enabled: boards.compact && editor.visible
                    onActivated: boards.dismissOverlay()
                }
                readonly property var paperColors: ({
                    foreground: "#1f2937", muted: "#536477", backdrop: "#f4f4f2",
                    panel: "#fcfdff", raised: "#eef2f8", outline: "#cbd4df", buttonHover: "#e4e9f4",
                    line: "#cbd4df",
                    accent: "#3954b4", accentHover: "#29439f", accentText: "white", focusRing: "#3954b4", danger: "#d1373c"
                })

                Rectangle { anchors.fill: parent; color: "#f4f4f2" }

                component BoardBarButton: WebButton {
                    id: barButton
                    property bool active: false
                    colors: scene.paperColors
                    iconOnly: true
                    plain: true
                    buttonHeight: boards.compact ? 32 : 36
                    glyphSize: 20
                    focusPolicy: Qt.TabFocus
                    ink: barButton.destructive ? "#b91c1c" : scene.paperColors.foreground
                    background: Rectangle {
                        radius: 9
                        scale: barButton.pressScale
                        color: barButton.down ? "#382563eb" : barButton.active ? "#242563eb"
                             : barButton.hovered ? "#10000000" : "transparent"
                        Behavior on color { ColorAnimation { duration: 110 } }
                        border.width: barButton.visualFocus ? 2 : barButton.active ? 1 : 0
                        border.color: "#2563eb"
                    }
                }

                BoardCanvas {
                    id: boardCanvas
                    objectName: "roomBoardCanvas"
                    property var boardHotkeys: Qt.platform.os === "android" ? ({}) : boards.directory.hardHotkeys
                    Accessible.role: Accessible.Graphic
                    Accessible.name: qsTr("Board canvas, %1 items").arg(boards.workspace.boardElementCount)
                    anchors.fill: parent
                    visible: boards.workspace.boardReady
                    clip: true
                    fillColor: scene.paperColors.backdrop
                    workspace: boards.workspace
                    grid: boards.directory.boardGrid
                    pointersVisible: boards.directory.boardPointersVisible
                    reduceMotion: boards.directory.reduceMotion
                    focus: true
                    onVisibleChanged: {
                        if (visible && editor.visible) Qt.callLater(forceActiveFocus)
                    }
                    onExportResult: success => {
                        boards.exportStatus = success ? qsTr("PDF saved") : qsTr("Could not save PDF")
                        exportNotice.restart()
                    }

                    onCommand: (name, number, shared) => {
                        switch (name) {
                        case "chat": boards.chatting = !boards.chatting; break
                        case "tools": dock.folded = !dock.folded; break
                        case "people": viewerToggle.clicked(); break
                        case "checkpoints": checkpointToggle.clicked(); break
                        case "checkpoint": boards.useCheckpoint(number, shared, false); break
                        case "clearCheckpoint": boards.useCheckpoint(number, shared, true); break
                        case "save": exportPicker.open(); break
                        case "undoShared": boards.workspace.undoShared(); break
                        default: dock.selectTool(name); break
                        }
                    }
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.AllButtons
                    property int shortcutButton: Qt.NoButton
                    property string shortcutAction: ""
                    hoverEnabled: true
                    onPressed: event => {
                        if (pinch.active) return
                        boards.peopleOpen = false
                        boards.checkpointsOpen = false
                        boardCanvas.forceActiveFocus()
                        if (event.source === Qt.MouseEventNotSynthesized && Qt.platform.os !== "android") {
                            shortcutAction = boardCanvas.mouseShortcut(event.button, event.modifiers, true)
                            if (shortcutAction) {
                                shortcutButton = event.button
                                if (shortcutAction !== "boardPan") return
                            } else if (event.button > Qt.MiddleButton) {
                                event.accepted = false
                                return
                            }
                        }
                        boardCanvas.begin(Qt.point(event.x, event.y), event.button !== Qt.LeftButton || shortcutAction === "boardPan")
                    }
                    onPositionChanged: event => {
                        if (pinch.active) return
                        const position = Qt.point(event.x, event.y)
                        if (pressed && (!shortcutAction || shortcutAction === "boardPan")) boardCanvas.drag(position)
                        else boardCanvas.hover(position, true)
                    }
                    function releaseShortcut() {
                        if (shortcutButton !== Qt.NoButton) boardCanvas.mouseShortcut(shortcutButton, 0, false)
                        shortcutButton = Qt.NoButton
                        shortcutAction = ""
                    }
                    onReleased: event => {
                        if (!pinch.active && (!shortcutAction || shortcutAction === "boardPan"))
                            boardCanvas.end(Qt.point(event.x, event.y))
                        releaseShortcut()
                    }
                    onCanceled: {
                        boardCanvas.cancel()
                        releaseShortcut()
                    }
                    onExited: boardCanvas.hover(Qt.point(0, 0), false)
                    onWheel: event => {
                        if (pinch.active || pressed) return
                        const steps = event.angleDelta.y / 120 || event.pixelDelta.y / 100
                        if (steps) boardCanvas.zoomAt(Math.pow(1.15, Math.max(-4, Math.min(4, steps))),
                                                     Qt.point(event.x, event.y))
                    }
                }
                PinchHandler {
                    id: pinch
                    target: null
                    property real previous: 1
                    property point previousCenter
                    onActiveChanged: {
                        if (active) {
                            boardCanvas.cancel()
                            previousCenter = centroid.position
                        }
                        previous = 1
                    }
                    onUpdated: {
                        if (!active || activeScale <= 0) return
                        boardCanvas.pinchAt(activeScale / previous, previousCenter, centroid.position)
                        previousCenter = centroid.position
                        previous = activeScale
                    }
                }
            }

            // Checkpoints are screen-sized labels on the editable view only.
            // Their coordinates remain in document space even when following.
            Item {
                anchors.fill: boardCanvas
                clip: true
                visible: boardCanvas.visible
                Repeater {
                    model: boards.workspace.checkpointPins
                    delegate: Rectangle {
                        id: pin
                        required property var modelData
                        objectName: "checkpointPin:" + (modelData.shared ? "shared:" : "mine:") + modelData.digit
                        readonly property real anchorX: (modelData.at.x - boardCanvas.worldArea.x) * boardCanvas.zoom
                        readonly property real anchorY: (modelData.at.y - boardCanvas.worldArea.y) * boardCanvas.zoom
                        readonly property real baseY: Math.round(anchorY - radius)
                        readonly property bool underCallBar: boards.compact && x < stageBar.x + stageBar.width
                            && baseY < stageBar.y + stageBar.height && baseY + height > stageBar.y
                        // A vertical toolbar naturally sits at the top-left
                        // checkpoint origin. Keep the digit beside its edge.
                        readonly property real baseX: Math.round(anchorX - radius)
                        readonly property bool behindDock: dock.visible && dock.vertical
                            && baseX + width > dock.x && baseX < dock.x + dock.width
                            && baseY + height > dock.y && baseY < dock.y + dock.height
                        readonly property real clearX: !behindDock ? baseX
                            : dock.x + dock.width + width + 4 <= parent.width
                                ? dock.x + dock.width + 4 : dock.x - width - 4
                        x: clearX + modelData.slot % 5 * (width + 2)
                        y: (underCallBar ? stageBar.y + stageBar.height + 4 : baseY)
                           + Math.floor(modelData.slot / 5) * (height + 2)
                        width: boards.compact ? 21 : 19
                        height: width
                        radius: width / 2
                        visible: anchorX >= -radius && anchorY >= -radius &&
                                 anchorX <= parent.width + radius && anchorY <= parent.height + radius
                        color: modelData.shared ? "#dbb45309" : "#da2563eb"
                        border.color: "#eeffffff"
                        Accessible.role: Accessible.StaticText
                        Accessible.name: (modelData.shared ? qsTr("Shared") : qsTr("Mine")) + " " + modelData.digit
                        Label {
                            anchors.centerIn: parent
                            text: String(pin.modelData.digit)
                            color: "white"
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                        }
                    }
                }
            }

            WaitPulse {
                anchors.centerIn: parent
                directory: boards.directory
                pending: boards.workspace.boardLoading
                ink: scene.paperColors.foreground
                text: qsTr("Loading board…")
            }
            Rectangle {
                id: accessCard
                objectName: "boardAccessCard"
                visible: !boards.workspace.boardReady && !boards.workspace.boardLoading
                readonly property bool locked: boards.workspace.boardNeedsPassword
                property bool submitted: false
                readonly property bool wrong: locked && submitted && password.text.length === 0
                readonly property int inset: width < 280 ? 14 : 22
                anchors.centerIn: parent
                width: Math.min(352, parent.width - 24)
                height: Math.min(parent.height - 24, accessForm.implicitHeight + 2 * inset)
                radius: 18
                color: "#ffffff"
                border.color: "#dce2ed"
                onVisibleChanged: {
                    password.clear()
                    if (visible && locked) password.forceActiveFocus()
                    if (boards.workspace.boardReady) submitted = false
                }
                onLockedChanged: if (locked && visible) password.forceActiveFocus()
                ScrollView {
                    id: accessScroll
                    anchors.fill: parent
                    anchors.margins: accessCard.inset
                    contentWidth: availableWidth
                    contentHeight: accessForm.implicitHeight
                    clip: true
                    ColumnLayout {
                        id: accessForm
                        width: accessScroll.availableWidth
                        spacing: 12
                        RowLayout {
                            spacing: 10
                            Rectangle {
                                implicitWidth: 38
                                implicitHeight: 38
                                radius: 12
                                color: "#edf1ff"
                                WebIcon {
                                    anchors.centerIn: parent
                                    name: accessCard.locked ? "lock" : "board"
                                    width: 20; height: 20
                                    ink: scene.paperColors.accent
                                }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2
                                Label {
                                    Layout.fillWidth: true
                                    text: accessCard.locked ? qsTr("Board password") : qsTr("Open board")
                                    font.pixelSize: 16
                                    font.weight: Font.DemiBold
                                    color: scene.paperColors.foreground
                                    wrapMode: Text.Wrap
                                }
                                Label {
                                    Layout.fillWidth: true
                                    text: boards.currentBoard.name ?? ""
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    font.pixelSize: 12
                                    color: scene.paperColors.muted
                                }
                            }
                        }
                        TextField {
                            id: password
                            objectName: "boardPasswordInput"
                            visible: accessCard.locked
                            Layout.fillWidth: true
                            implicitHeight: 44
                            leftPadding: 12
                            rightPadding: 44
                            font.pixelSize: 15
                            color: scene.paperColors.foreground
                            placeholderTextColor: "#65758c"
                            placeholderText: qsTr("Password")
                            Accessible.name: qsTr("Board password")
                            EnterKey.type: Qt.EnterKeyGo
                            inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                            echoMode: reveal.down ? TextInput.Normal : TextInput.Password
                            background: Rectangle {
                                radius: 10
                                color: "#f8faff"
                                border.width: password.activeFocus ? 2 : 1
                                border.color: accessCard.wrong ? scene.paperColors.danger
                                    : password.activeFocus ? scene.paperColors.accent : scene.paperColors.outline
                            }
                            WebButton {
                                id: reveal
                                objectName: "showBoardPassword"
                                anchors.right: parent.right
                                anchors.rightMargin: 3
                                anchors.verticalCenter: parent.verticalCenter
                                colors: scene.paperColors
                                visible: password.text.length > 0
                                iconOnly: true
                                plain: true
                                glyph: down ? "eyeOff" : "eye"
                                text: qsTr("Hold to show password")
                                buttonHeight: 38
                                focusPolicy: Qt.TabFocus
                            }
                            onAccepted: if (unlock.enabled) unlock.clicked()
                        }
                        Label {
                            objectName: "boardAccessError"
                            Layout.fillWidth: true
                            visible: text.length > 0
                            text: accessCard.locked ? (accessCard.wrong ? qsTr("Incorrect password. Try again.") : "")
                                 : boards.workspace.boardError
                            textFormat: Text.PlainText
                            color: scene.paperColors.danger
                            font.pixelSize: 13
                            wrapMode: Text.Wrap
                        }
                        WebButton {
                            id: unlock
                            objectName: "unlockBoardButton"
                            colors: scene.paperColors
                            Layout.fillWidth: true
                            buttonHeight: 42
                            enabled: !boards.workspace.boardLoading && (!accessCard.locked || password.text.trim().length > 0)
                            text: accessCard.locked ? qsTr("Open board") : qsTr("Retry")
                            highlighted: true
                            onClicked: {
                                const code = password.text
                                accessCard.submitted = accessCard.locked
                                password.clear()
                                boards.workspace.openBoard(boards.workspace.boardId, code)
                            }
                        }
                    }
                }
            }

            BoardDock {
                id: dock
                objectName: "boardToolDock"
                visible: boards.workspace.boardReady && boards.workspace.boardEditable
                compact: boards.compact
                canvas: boardCanvas
                workspace: boards.workspace
                colors: boards.colors
                pens: boards.directory.boardPenPalette
                markers: boards.directory.boardMarkerPalette
                penColor: boards.directory.boardPenColor
                markerColor: boards.directory.boardMarkerColor
                penWidth: boards.directory.boardPenWidth
                markerWidth: boards.directory.boardMarkerWidth
                vertical: boards.directory.boardDockVertical
                onStylePersisted: boards.directory.saveBoardStyle(
                    dock.pens, dock.markers,
                    dock.penColor.toString(), dock.markerColor.toString(),
                    dock.penWidth, dock.markerWidth,
                    dock.vertical, boardCanvas.grid, boardCanvas.pointersVisible)
                onSaveRequested: exportPicker.open()
                onImageRequested: imagePicker.open()
                onSharedUndoRequested: undoConfirmation.open()
                onColorRequested: color => {
                    boards.paletteDraftHex = color.toString().slice(0, 7)
                    boards.paletteEditorOpen = true
                }
            }
            Loader {
                id: paletteEditorLoader
                active: boards.paletteEditorOpen
                sourceComponent: Dialog {
                    id: paletteDialog
                    objectName: "boardPaletteEditor"
                    title: qsTr("Edit color")
                    anchors.centerIn: Overlay.overlay
                    modal: true
                    visible: boards.paletteEditorOpen
                    width: Math.min(360, Overlay.overlay.width - 24)
                    standardButtons: Dialog.NoButton
                    onClosed: boards.paletteEditorOpen = false
                    readonly property bool validHex: boards.directory.isValidHexColor(hexField.text)
                    readonly property var presets: [
                        "#1f2937", "#dc2626", "#ea580c", "#eab308", "#16a34a", "#0d9488",
                        "#2563eb", "#7c3aed", "#db2777", "#facc15", "#38bdf8", "#f472b6"
                    ]
                    contentItem: ColumnLayout {
                        spacing: 10
                        RowLayout {
                            spacing: 10
                            Rectangle {
                                width: 42
                                height: 42
                                radius: 8
                                color: paletteDialog.validHex ? hexField.text : dock.canvas.penColor
                                border.width: 1
                                border.color: "#cbd4df"
                            }
                            TextField {
                                id: hexField
                                objectName: "paletteHexInput"
                                Layout.fillWidth: true
                                text: boards.paletteDraftHex
                                maximumLength: 7
                                placeholderText: "#rrggbb"
                                Accessible.name: qsTr("Color hex")
                                onAccepted: if (paletteDialog.validHex) savePaletteColor.clicked()
                            }
                            WebButton {
                                colors: scene.paperColors
                                text: qsTr("Picker")
                                onClicked: {
                                    customColor.selectedColor = paletteDialog.validHex ? hexField.text : dock.canvas.penColor
                                    customColor.open()
                                }
                            }
                        }
                        GridLayout {
                            columns: 6
                            columnSpacing: 6
                            rowSpacing: 6
                            Layout.alignment: Qt.AlignHCenter
                            Repeater {
                                model: paletteDialog.presets
                                delegate: Button {
                                    required property string modelData
                                    implicitWidth: 32
                                    implicitHeight: 32
                                    padding: 0
                                    onClicked: hexField.text = modelData
                                    contentItem: Item {}
                                    background: Rectangle {
                                        radius: 6
                                        color: parent.modelData
                                        border.width: hexField.text.toLowerCase() === parent.modelData ? 2 : 1
                                        border.color: border.width === 2 ? "#2563eb" : "#44000000"
                                    }
                                }
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            Item { Layout.fillWidth: true }
                            WebButton {
                                colors: scene.paperColors
                                text: qsTr("Cancel")
                                onClicked: boards.paletteEditorOpen = false
                            }
                            WebButton {
                                id: savePaletteColor
                                objectName: "savePaletteColorButton"
                                colors: scene.paperColors
                                highlighted: true
                                enabled: paletteDialog.validHex
                                text: qsTr("Save")
                                onClicked: {
                                    dock.changeSwatch(hexField.text.trim().toLowerCase())
                                    boards.paletteEditorOpen = false
                                }
                            }
                        }
                    }
                }
            }
            WebButton {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 12
                anchors.bottomMargin: 42
                visible: boards.workspace.boardReady && !boards.workspace.boardEditable
                colors: scene.paperColors
                text: qsTr("Grid")
                glyph: "grid"
                iconOnly: true
                highlighted: boardCanvas.grid
                onClicked: boardCanvas.grid = !boardCanvas.grid
            }
            Label {
                objectName: "boardZoomValue"
                // Keep the bottom corner free when the movable toolbar covers it.
                readonly property bool inDock: dock.visible
                    && dock.x + dock.width + 8 > scene.width - 12 - width
                    && dock.y + dock.height + 8 > scene.height - 12 - height
                readonly property bool aboveDock: inDock && dock.y - 8 - height > viewerBar.y + viewerBar.height
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.rightMargin: inDock && !aboveDock ? scene.width - dock.x + 8 : 12
                anchors.bottomMargin: aboveDock ? scene.height - dock.y + 8 : 12
                visible: boards.workspace.boardReady && x >= 4
                text: Math.round(boardCanvas.zoom * 100) + "%"
                color: Qt.alpha(scene.paperColors.foreground, 0.38)
                font.pixelSize: 11
            }
            Label {
                anchors.top: viewerBar.bottom
                anchors.right: parent.right
                anchors.margins: 12
                visible: boards.exportStatus.length > 0
                text: boards.exportStatus
                color: scene.paperColors.muted
                Timer { id: exportNotice; interval: 3000; onTriggered: boards.exportStatus = "" }
            }

            Row {
                id: viewerBar
                z: 12
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.topMargin: boards.compact && (!boards.stageControlsFolded || stageBar.x + stageBar.width + 6 > viewerBar.x)
                    ? stageBar.y + stageBar.height + 6 : 8
                spacing: 5
                visible: boards.workspace.boardReady
                component BoardPill: WebButton {
                    horizontalInset: 10
                    glyphSize: 16
                    ink: highlighted ? scene.paperColors.accent : scene.paperColors.foreground
                    background: Rectangle {
                        radius: height / 2
                        color: parent.highlighted || parent.down ? "#e5ebff" : parent.hovered ? "#f1f5fb" : "white"
                        border.color: parent.visualFocus ? scene.paperColors.accent : "#dce2ed"
                    }
                }
                BoardPill {
                    objectName: "stopBoardFollow"
                    visible: !!boardCanvas.following
                    colors: scene.paperColors
                    highlighted: true
                    buttonHeight: boards.compact ? 40 : 32
                    iconOnly: scene.width < 410
                    width: Math.min(implicitWidth, Math.max(36, scene.width - viewerToggle.width - 174))
                    horizontalInset: 10
                    glyph: "close"
                    text: qsTr("Following %1").arg(boards.followedName)
                    Accessible.name: qsTr("Stop following %1").arg(boards.followedName)
                    ToolTip.text: Accessible.name
                    ToolTip.visible: hovered || visualFocus
                    onClicked: {
                        boardCanvas.follow("")
                        boards.peopleOpen = false
                        boardCanvas.forceActiveFocus()
                    }
                }
                BoardPill {
                    id: handToggle
                    objectName: "boardTool:pan"
                    property string savedTool: "pen"
                    visible: boards.workspace.boardEditable
                    colors: scene.paperColors
                    highlighted: boardCanvas.tool === "pan"
                    buttonHeight: boards.compact ? 40 : 32
                    glyph: "hand"
                    iconOnly: true
                    text: qsTr("Pan")
                    Accessible.checkable: true
                    Accessible.checked: highlighted
                    onClicked: {
                        if (highlighted) dock.selectTool(savedTool)
                        else {
                            savedTool = boardCanvas.tool
                            dock.selectTool("pan")
                            boardCanvas.follow("")
                        }
                        boardCanvas.forceActiveFocus()
                    }
                }
                BoardPill {
                    id: checkpointToggle
                    objectName: "boardCheckpointsButton"
                    colors: scene.paperColors
                    highlighted: boards.checkpointsOpen
                    buttonHeight: boards.compact ? 40 : 32
                    horizontalInset: 10
                    glyph: "check"
                    text: String(boards.workspace.checkpointPins.length)
                    Accessible.name: qsTr("Checkpoints") + " " + text
                    ToolTip.text: qsTr("Checkpoints")
                    ToolTip.visible: hovered || visualFocus
                    onClicked: {
                        boards.checkpointsOpen = !boards.checkpointsOpen
                        if (boards.checkpointsOpen) boards.peopleOpen = false
                        boardCanvas.forceActiveFocus()
                    }
                }
                BoardPill {
                    id: viewerToggle
                    objectName: "boardPeople"
                    colors: scene.paperColors
                    highlighted: boards.peopleOpen
                    buttonHeight: boards.compact ? 40 : 32
                    horizontalInset: 9
                    glyph: "users"
                    text: String(boards.viewers.length + 1)
                    Accessible.name: qsTr("Board participants")
                    ToolTip.text: qsTr("Board participants")
                    ToolTip.visible: hovered || visualFocus
                    onClicked: {
                        boards.peopleOpen = !boards.peopleOpen
                        if (boards.peopleOpen) boards.checkpointsOpen = false
                        boardCanvas.forceActiveFocus()
                    }
                }
            }
            Loader {
                id: checkpointsPanelLoader
                z: 12
                active: viewerBar.visible && boards.checkpointsOpen
                anchors.right: viewerBar.right
                anchors.top: viewerBar.bottom
                anchors.topMargin: 6
                sourceComponent: Rectangle {
                    objectName: "boardCheckpointsPanel"
                    width: Math.max(0, Math.min(boards.compact ? 252 : 326, scene.width - 20))
                    height: Math.min(cpLayout.implicitHeight + 20, Math.max(0, scene.height - viewerBar.y - viewerBar.height - 14))
                    color: scene.paperColors.panel
                    radius: 14
                    border.color: scene.paperColors.outline
                    MouseArea { anchors.fill: parent }
                    ScrollView {
                        id: cpScroll
                        anchors.fill: parent
                        anchors.margins: 10
                        contentWidth: availableWidth
                        contentHeight: cpLayout.implicitHeight
                        clip: true
                        ColumnLayout {
                            id: cpLayout
                            width: cpScroll.availableWidth
                            spacing: 8
                            Repeater {
                                model: [{ shared: true, title: qsTr("Shared") }, { shared: false, title: qsTr("Mine") }]
                                delegate: ColumnLayout {
                                    id: cpGroup
                                    required property var modelData
                                    Layout.fillWidth: true
                                    spacing: 4
                                    Label { text: cpGroup.modelData.title; color: scene.paperColors.muted; font.pixelSize: 12; font.weight: Font.DemiBold }
                                    GridLayout {
                                        Layout.fillWidth: true
                                        columns: boards.compact || cpLayout.width < 292 ? 5 : 10
                                        columnSpacing: 4
                                        rowSpacing: 4
                                        Repeater {
                                            model: [1, 2, 3, 4, 5, 6, 7, 8, 9, 0]
                                            delegate: Button {
                                                id: cpBtn
                                                required property int modelData
                                                objectName: "boardCheckpoint:" + (cpGroup.modelData.shared ? "shared:" : "mine:") + modelData
                                                readonly property string markId: (cpGroup.modelData.shared ? "shared:" : "mine:") + modelData
                                                readonly property bool isSet: boards.workspace.checkpointMarks[markId] !== undefined
                                                readonly property bool mayClear: boards.workspace.checkpointMarks[markId] === true
                                                enabled: !cpGroup.modelData.shared || isSet || boards.workspace.boardEditable
                                                opacity: enabled ? 1 : 0.45
                                                property bool held: false
                                                Layout.fillWidth: true
                                                Layout.minimumWidth: 0
                                                implicitWidth: boards.compact ? 40 : 26
                                                implicitHeight: boards.compact ? 40 : 26
                                                padding: 0
                                                text: String(modelData)
                                                ToolTip.text: !isSet ? qsTr("Save checkpoint %1").arg(modelData)
                                                    : !mayClear ? qsTr("Go to %1").arg(modelData)
                                                    : (boards.compact ? qsTr("Go to %1 (hold to remove)") : qsTr("Go to %1 (right-click to remove)")).arg(modelData)
                                                Accessible.name: cpGroup.modelData.title + " · " + ToolTip.text
                                                ToolTip.visible: hovered || visualFocus
                                                onPressed: { held = false; pressTimer.restart() }
                                                onReleased: pressTimer.stop()
                                                onCanceled: pressTimer.stop()
                                                onClicked: if (!held) boards.useCheckpoint(modelData, cpGroup.modelData.shared, false)
                                                Timer {
                                                    id: pressTimer
                                                    interval: 450
                                                    onTriggered: {
                                                        if (!cpBtn.pressed || !cpBtn.down) return
                                                        cpBtn.held = true
                                                        if (cpBtn.mayClear) boards.useCheckpoint(cpBtn.modelData, cpGroup.modelData.shared, true)
                                                    }
                                                }
                                                TapHandler {
                                                    acceptedButtons: Qt.RightButton
                                                    onTapped: if (cpBtn.mayClear) boards.useCheckpoint(cpBtn.modelData, cpGroup.modelData.shared, true)
                                                }
                                                contentItem: Label {
                                                    anchors.centerIn: parent
                                                    text: cpBtn.text
                                                    horizontalAlignment: Text.AlignHCenter
                                                    verticalAlignment: Text.AlignVCenter
                                                    font.pixelSize: 11
                                                    font.bold: cpBtn.isSet
                                                    color: cpBtn.isSet ? "white" : scene.paperColors.muted
                                                }
                                                background: Rectangle {
                                                    radius: 6
                                                    color: cpBtn.isSet ? (cpGroup.modelData.shared ? "#b45309" : "#2563eb") : (cpBtn.hovered ? "#e4e9f4" : "transparent")
                                                    border.width: 1
                                                    border.color: cpBtn.isSet ? color : scene.paperColors.outline
                                                }
                                            }
                                        }
                                    }
                                }
                        }
                        }
                    }
                }
            }
            Rectangle {
                id: viewerPanel
                z: 12
                visible: viewerBar.visible && boards.peopleOpen
                anchors.right: viewerBar.right
                anchors.top: viewerBar.bottom
                anchors.topMargin: 6
                width: Math.max(0, Math.min(boards.compact ? 248 : 232, scene.width - 20))
                height: Math.min(Math.max(0, scene.height - y - 10), viewerPanelCol.implicitHeight + 16)
                color: scene.paperColors.panel
                radius: 14
                border.color: scene.paperColors.outline
                clip: true
                MouseArea { anchors.fill: parent }
                ScrollView {
                    id: viewerScroll
                    anchors.fill: parent
                    anchors.margins: 8
                    contentWidth: availableWidth
                    contentHeight: viewerPanelCol.implicitHeight
                    clip: true
                    ColumnLayout {
                    id: viewerPanelCol
                    width: viewerScroll.availableWidth
                    spacing: 3
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Label {
                            Layout.fillWidth: true
                            text: qsTr("On board (%1)").arg(boards.viewers.length + 1)
                            color: scene.paperColors.foreground
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        WebButton {
                            colors: scene.paperColors
                            buttonHeight: boards.compact ? 38 : 28
                            glyphSize: 15
                            iconOnly: true
                            plain: true
                            text: boardCanvas.pointersVisible ? qsTr("Hide pointers") : qsTr("Show pointers")
                            glyph: boardCanvas.pointersVisible ? "eye" : "eyeOff"
                            onClicked: {
                                boardCanvas.pointersVisible = !boardCanvas.pointersVisible
                                boards.directory.saveBoardStyle(
                                    dock.pens, dock.markers,
                                    dock.penColor.toString(), dock.markerColor.toString(),
                                    dock.penWidth, dock.markerWidth,
                                    dock.vertical, boardCanvas.grid, boardCanvas.pointersVisible)
                            }
                        }
                        WebButton {
                            visible: boards.workspace.boardEditable && boards.participants.length > 1
                            colors: scene.paperColors
                            buttonHeight: boards.compact ? 38 : 28
                            glyphSize: 15
                            iconOnly: true
                            plain: true
                            text: qsTr("Gather everyone here")
                            glyph: "gather"
                            onClicked: {
                                for (const p of boards.participants) {
                                    if (!p.away) boards.workspace.summon(p.id, boardCanvas.worldArea)
                                }
                            }
                        }
                    }
                    Label {
                        Layout.fillWidth: true
                        visible: boards.viewers.length === 0
                        text: qsTr("Nobody else is on this board yet.")
                        color: scene.paperColors.muted
                        wrapMode: Text.Wrap
                    }
                    Repeater {
                        model: boards.viewers
                        delegate: RowLayout {
                            id: viewerRow
                            required property var modelData
                            readonly property bool selected: boardCanvas.following === modelData.id
                            readonly property bool pointerHidden: boardCanvas.hiddenPointerPeers.indexOf(modelData.id) >= 0
                            Layout.fillWidth: true
                            spacing: 2
                            Button {
                                id: followButton
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                implicitHeight: boards.compact ? 40 : 32
                                padding: 4
                                hoverEnabled: true
                                background: Rectangle {
                                    radius: 7
                                    color: viewerRow.selected ? "#e9eeff"
                                            : followButton.hovered ? scene.paperColors.raised : "transparent"
                                    border.width: followButton.visualFocus ? 1 : 0
                                    border.color: scene.paperColors.accent
                                }
                                text: viewerRow.modelData.name
                                Accessible.name: viewerRow.selected ? qsTr("Stop following %1").arg(viewerRow.modelData.name)
                                                                   : qsTr("Follow %1").arg(viewerRow.modelData.name)
                                ToolTip.text: Accessible.name
                                ToolTip.visible: hovered || visualFocus
                                contentItem: RowLayout {
                                    spacing: 6
                                    AvatarImage {
                                        Layout.preferredWidth: 24
                                        Layout.preferredHeight: 24
                                        source: boards.participants.find(p => p.id === viewerRow.modelData.id)?.avatar ?? ""
                                        displayName: viewerRow.modelData.name
                                        backdrop: scene.paperColors.raised
                                        ink: scene.paperColors.accent
                                    }
                                    Label {
                                        Layout.fillWidth: true
                                        text: viewerRow.modelData.name
                                        textFormat: Text.PlainText
                                        elide: Text.ElideRight
                                        color: viewerRow.selected ? scene.paperColors.accent : scene.paperColors.foreground
                                        font.pixelSize: 12
                                    }
                                }
                                onClicked: {
                                    boardCanvas.follow(viewerRow.selected ? "" : viewerRow.modelData.id)
                                    boards.peopleOpen = false
                                    boardCanvas.forceActiveFocus()
                                }
                            }
                            WebButton {
                                colors: scene.paperColors
                                visible: boardCanvas.pointersVisible
                                buttonHeight: boards.compact ? 38 : 28
                                glyphSize: 15
                                plain: true
                                glyph: viewerRow.pointerHidden ? "eyeOff" : "eye"
                                iconOnly: true
                                text: viewerRow.pointerHidden ? qsTr("Show pointer") : qsTr("Hide pointer")
                                onClicked: boardCanvas.setPointerHidden(viewerRow.modelData.id, !viewerRow.pointerHidden)
                            }
                            WebButton {
                                visible: boards.workspace.boardEditable
                                colors: scene.paperColors
                                buttonHeight: boards.compact ? 38 : 28
                                glyphSize: 15
                                plain: true
                                glyph: "gather"
                                iconOnly: true
                                text: qsTr("Invite to view")
                                onClicked: boards.workspace.summon(viewerRow.modelData.id, boardCanvas.worldArea)
                            }
                        }
                    }
                    Label {
                        visible: boards.lobbyOnlyPeers.length > 0
                        Layout.fillWidth: true
                        Layout.topMargin: 4
                        text: qsTr("In lobby (%1)").arg(boards.lobbyOnlyPeers.length)
                        color: scene.paperColors.muted
                        font.pixelSize: 11
                    }
                    Repeater {
                        model: boards.lobbyOnlyPeers
                        delegate: RowLayout {
                            id: lobbyRow
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 4
                            Label {
                                Layout.fillWidth: true
                                text: lobbyRow.modelData.name
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                color: scene.paperColors.foreground
                                font.pixelSize: 12
                            }
                            WebButton {
                                visible: boards.workspace.boardEditable && !lobbyRow.modelData.away
                                colors: scene.paperColors
                                buttonHeight: boards.compact ? 38 : 28
                                glyphSize: 14
                                plain: true
                                glyph: "gather"
                                iconOnly: true
                                text: qsTr("Invite to view")
                                onClicked: boards.workspace.summon(lobbyRow.modelData.id, boardCanvas.worldArea)
                            }
                        }
                    }
                    }
                }
            }

            Control {
                id: stageBar
                readonly property bool shortBar: scene.width < (boards.compact ? 540 : 664)
                anchors.left: parent.left
                anchors.leftMargin: boards.compact ? 8 : 16
                y: boards.compact ? 8 : parent.height - height - 16
                width: Math.min(implicitWidth, parent.width - (boards.compact ? 16 : 32))
                padding: boards.stageControlsFolded ? 2 : 6
                leftPadding: boards.compact ? padding : padding + 4
                rightPadding: leftPadding
                background: Rectangle {
                    width: stageBar.width
                    height: stageBar.height
                    visible: !boards.stageControlsFolded || boards.directory.sharing
                    radius: 10
                    color: "white"
                    border.color: "#1f000000"
                    layer.enabled: GraphicsInfo.api !== GraphicsInfo.Software
                    layer.effect: MultiEffect {
                        shadowEnabled: true
                        shadowColor: "#24000000"
                        shadowBlur: 0.4
                        shadowVerticalOffset: 4
                    }
                }
                contentItem: GridLayout {
                    columnSpacing: boards.compact ? 3 : 8
                    rowSpacing: 3
                    columns: stageBar.shortBar ? Math.max(2, Math.floor(
                        (scene.width - (boards.compact ? 28 : 52) + columnSpacing)
                        / ((boards.compact ? 32 : 36) + columnSpacing))) : -1
                    BoardBarButton {
                        objectName: "boardCallTools"
                        glyphSize: 16
                        glyph: boards.stageControlsFolded ? "more" : "collapse"
                        text: boards.stageControlsFolded ? qsTr("Tools") : qsTr("Collapse tools")
                        onClicked: boards.stageControlsFolded = !boards.stageControlsFolded
                    }
                    BoardBarButton {
                        visible: !boards.stageControlsFolded
                        active: boards.directory.microphone
                        glyph: boards.directory.microphone ? "mic" : "micOff"
                        text: boards.directory.microphone ? qsTr("Mute microphone") : qsTr("Turn on microphone")
                        tooltip: boards.directory.hotkeyToggleMic.length
                            ? text + " (" + boards.directory.hotkeyToggleMic + ")" : text
                        onClicked: boards.directory.toggleMicrophone()
                    }
                    BoardBarButton {
                        visible: !boards.stageControlsFolded
                        active: !boards.directory.deafened
                        glyph: boards.directory.deafened ? "volumeOff" : "volume"
                        text: boards.directory.deafened ? qsTr("Unmute speakers") : qsTr("Mute speakers")
                        tooltip: boards.directory.hotkeyToggleAudio.length
                            ? text + " (" + boards.directory.hotkeyToggleAudio + ")" : text
                        onClicked: boards.directory.toggleSpeakers()
                    }
                    BoardBarButton {
                        objectName: "boardShareScreen"
                        visible: boards.directory.canShareScreen && (!boards.stageControlsFolded || boards.directory.sharing)
                        enabled: boards.directory.callState === LobbyDirectory.InCall
                        active: boards.directory.sharing
                        glyph: active ? "screen" : "screenOff"
                        text: active ? qsTr("Stop sharing") : qsTr("Share screen")
                        tooltip: boards.directory.hotkeyToggleScreen.length
                            ? text + " (" + boards.directory.hotkeyToggleScreen + ")" : text
                        Accessible.checkable: true
                        Accessible.checked: active
                        onClicked: boards.directory.triggerScreenShareToggle()
                    }
                    BoardBarButton {
                        objectName: "boardShareAudio"
                        visible: !boards.stageControlsFolded && boards.directory.sharing
                        active: boards.directory.screenAudio
                        text: active ? qsTr("Stop sharing audio") : qsTr("Share system audio")
                        glyph: active ? "screenAudio" : "screenAudioOff"
                        Accessible.checkable: true
                        Accessible.checked: active
                        onClicked: boards.directory.toggleScreenAudio()
                    }
                    BoardBarButton {
                        objectName: "boardChatButton"
                        visible: !boards.stageControlsFolded
                        glyph: "chat"
                        text: qsTr("Chat")
                        Accessible.name: qsTr("Chat on board")
                        active: boards.chatting
                        onClicked: boards.chatting = !boards.chatting
                        Label {
                            anchors.top: parent.top
                            anchors.right: parent.right
                            visible: boards.workspace.unread > 0 && !boards.chatting
                            text: Math.min(99, boards.workspace.unread)
                            color: scene.paperColors.accentText
                            font.pixelSize: 9
                            font.bold: true
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            width: 14
                            height: 14
                            background: Rectangle { radius: 7; color: scene.paperColors.accent }
                        }
                    }
                    BoardBarButton {
                        visible: !boards.stageControlsFolded
                        glyph: "settings"
                        text: qsTr("Settings")
                        onClicked: boards.settingsRequested()
                    }
                    Rectangle {
                        visible: !boards.stageControlsFolded && !stageBar.shortBar
                        Layout.fillHeight: true
                        Layout.topMargin: 2
                        Layout.bottomMargin: 2
                        implicitWidth: 1
                        color: "#1f000000"
                    }
                    TextField {
                        id: stageName
                        visible: !boards.stageControlsFolded && !stageBar.shortBar && !!boards.currentBoard.canManage
                        Layout.minimumWidth: boards.compact ? 50 : 100
                        Layout.preferredWidth: Math.min(Math.max(100, contentWidth + 18), scene.width * (boards.compact ? 0.26 : 0.4))
                        color: scene.paperColors.foreground
                        selectionColor: scene.paperColors.accent
                        selectedTextColor: "white"
                        text: boards.workspace.boardName
                        maximumLength: 60
                        padding: boards.compact ? 4 : 7
                        font.pixelSize: boards.compact ? 13 : 15
                        font.weight: Font.DemiBold
                        selectByMouse: true
                        Accessible.name: qsTr("Board name")
                        background: Rectangle {
                            radius: 6
                            color: stageName.activeFocus ? "#f0f3f8" : "transparent"
                            border.width: stageName.activeFocus ? 1 : 0
                            border.color: scene.paperColors.line
                        }
                        Keys.onEscapePressed: {
                            text = boards.workspace.boardName
                            boardCanvas.forceActiveFocus()
                        }
                        onAccepted: boardCanvas.forceActiveFocus()
                        onEditingFinished: {
                            const next = text.trim()
                            if (next.length && next !== boards.workspace.boardName) {
                                boards.workspace.renameBoard(boards.workspace.boardId, next, !!boards.currentBoard.allowEdit)
                            } else text = boards.workspace.boardName
                        }
                        Connections {
                            target: boards.workspace
                            function onBoardChanged() { if (!stageName.activeFocus) stageName.text = boards.workspace.boardName }
                        }
                    }
                    Label {
                        visible: !boards.stageControlsFolded && !stageBar.shortBar && !boards.currentBoard.canManage
                        Layout.minimumWidth: 0
                        Layout.maximumWidth: boards.compact ? Math.round(scene.width * 0.30) : Math.round(scene.width * 0.42)
                        text: boards.workspace.boardName
                        textFormat: Text.PlainText
                        color: scene.paperColors.foreground
                        font.pixelSize: boards.compact ? 13 : 15
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    BoardBarButton {
                        objectName: "boardSettingsButton"
                        visible: !boards.stageControlsFolded && stageBar.shortBar && !!boards.currentBoard.canManage
                        glyph: "pencil"
                        text: qsTr("Board settings")
                        onClicked: boards.manage(boards.currentBoard)
                    }
                    BoardBarButton {
                        visible: !boards.stageControlsFolded && !stageBar.shortBar && !!boards.currentBoard.canManage
                        active: !boards.currentBoard.allowEdit
                        glyph: "eye"
                        text: qsTr("Allow others to edit")
                        onClicked: boards.workspace.renameBoard(boards.workspace.boardId, boards.workspace.boardName, !boards.currentBoard.allowEdit)
                    }
                    BoardBarButton {
                        visible: !boards.stageControlsFolded && !stageBar.shortBar && !!boards.currentBoard.canManage
                        active: !!boards.currentBoard.hasPassword
                        glyph: "lock"
                        text: boards.currentBoard.hasPassword ? qsTr("Change board password") : qsTr("Set board password")
                        onClicked: boardPassword.open()
                    }
                    BoardBarButton {
                        visible: !boards.stageControlsFolded && !stageBar.shortBar && !!boards.currentBoard.canManage
                        glyph: "trash"
                        destructive: true
                        text: qsTr("Delete board…")
                        onClicked: {
                            boards.managementId = boards.workspace.boardId
                            deleteBoard.open()
                        }
                    }
                    BoardBarButton {
                        objectName: "closeBoardButton"
                        glyph: "close"
                        text: qsTr("Back")
                        onClicked: boards.back()
                    }
                }
            }

            BoardFloatFrame {
                id: floatingChat
                objectName: "boardFloatingChat"
                z: 8
                minimumSize: Qt.size(260, 220)
                initialRect: Qt.rect(16, boards.compact ? 60 : 16, 340, 420)
                topLimit: boards.compact ? Math.max(60, stageBar.y + stageBar.height + 4) : 8
                dragSurface: chatBar
                visible: boards.openedBoard && boards.chatting
                onActivated: z = ++scene.windowOrder
                content: [
                    MultiEffect {
                        anchors.fill: parent
                        source: chatPaper
                        shadowEnabled: true
                        shadowColor: "#33000000"
                        shadowBlur: 0.6
                        shadowVerticalOffset: 8
                    },
                    Rectangle {
                        id: chatPaper
                        anchors.fill: parent
                        visible: false
                        radius: 18
                        color: boards.colors.panel
                    },
                    Item {
                        id: chatBar
                        objectName: "boardChatDragHandle"
                        Accessible.role: Accessible.Pane
                        Accessible.name: qsTr("Move chat window")
                        anchors.left: parent.left
                        anchors.right: chatClose.left
                        height: 34
                        Row {
                            anchors.left: parent.left
                            anchors.leftMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8
                            WebIcon { name: "chat"; width: 14; height: 14; ink: boards.colors.accent }
                            Label { text: qsTr("Chat"); color: boards.colors.foreground; font.pixelSize: 13; font.weight: Font.DemiBold }
                        }
                    },
                    WebButton {
                        id: chatClose
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.topMargin: 5
                        anchors.rightMargin: 8
                        text: qsTr("Close")
                        colors: boards.colors
                        glyph: "close"
                        glyphSize: 13
                        buttonHeight: 24
                        iconOnly: true
                        plain: true
                        onClicked: { boards.chatting = false; boardCanvas.forceActiveFocus() }
                    },
                    Loader {
                        anchors.top: chatBar.bottom
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        active: false
                        onVisibleChanged: if (visible) active = true
                        onLoaded: item.visible = true
                        sourceComponent: RoomChat {
                            visible: false
                            workspace: boards.workspace
                            colors: boards.colors
                            overlayScale: boards.directory.interfaceScale
                            safeInsets: boards.safeInsets
                            textSize: boards.directory.chatFontSize
                            compact: boards.compact
                        }
                    }
                ]
            }

            Flow {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 12
                anchors.bottomMargin: 82
                width: Math.max(0, parent.width - 24)
                layoutDirection: Qt.RightToLeft
                spacing: 8
                z: 10
                Repeater {
                    id: screenIndicators
                    model: boards.screenIds
                    delegate: Row {
                        id: entry
                        required property string modelData
                        required property int index
                        readonly property alias indicator: publication
                        spacing: 4
                        Button {
                            id: publication
                            readonly property string modelData: entry.modelData
                            objectName: "boardScreenIndicator"
                            text: boards.screenPeers[modelData]?.name ?? ""
                            readonly property bool watching: boards.watching(modelData)
                            readonly property string delivery: boards.directory.screenViewing[modelData]?.status ?? ""
                            readonly property bool failed: delivery === "error"
                            Accessible.name: watching ? qsTr("Hide screen share: %1").arg(text) : qsTr("Watch screen share: %1").arg(text)
                            ToolTip.visible: hovered || down
                            ToolTip.text: !watching && delivery === "local" ? qsTr("Only hidden locally. Traffic may continue.") : Accessible.name
                            implicitWidth: Math.min(160, label.implicitWidth + 41)
                            implicitHeight: 34
                            padding: 8
                            onClicked: {
                                const open = !watching
                                boards.showScreen(modelData, open)
                                if (!open) return
                                const window = screenFrames.itemAt(index)
                                if (window) {
                                    window.z = ++scene.windowOrder
                                    window.forceActiveFocus()
                                }
                            }
                            readonly property int index: entry.index
                            background: Rectangle {
                                radius: 18
                                color: publication.hovered ? boards.colors.accent : "#b3141e32"
                                border.color: publication.watching ? boards.colors.accent : "#66ffffff"
                            }
                            contentItem: RowLayout {
                                spacing: 6
                                WebIcon { name: publication.watching ? "screen" : "screenOff"
                                    implicitWidth: 17; implicitHeight: 17
                                    ink: (!publication.watching && publication.delivery === "local") ? "#ffce79" : publication.hovered ? boards.colors.accentText : "white" }
                                Label {
                                    id: label
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    text: publication.text
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    color: publication.hovered ? boards.colors.accentText : "white"
                                    font.pixelSize: 13
                                }
                            }
                        }
                        WebButton {
                            objectName: "boardScreenRetry"
                            visible: publication.failed
                            colors: boards.colors
                            buttonHeight: 34
                            iconOnly: true
                            glyph: "refresh"
                            text: qsTr("Retry screen subscription: %1").arg(publication.text)
                            onClicked: boards.showScreen(entry.modelData, publication.watching)
                        }
                    }
                }
            }

            Repeater {
                id: screenFrames
                model: boards.screenIds
                delegate: BoardFloatFrame {
                    id: screenFrame
                    required property string modelData
                    required property int index
                    objectName: "boardScreenWindow"
                    z: 12
                    activeFocusOnTab: true
                    aspectRatio: playback.item?.videoAspect || 16 / 9
                    controls: playback.item?.screenControls ?? []
                    initialRect: Qt.rect(24 + index * 28, 48 + index * 28, 360, 202)
                    minimumSize: Qt.size(160, 90)
                    topLimit: boards.compact ? Math.max(48, stageBar.y + stageBar.height + 4) : 8
                    visible: boards.openedBoard && boards.watching(modelData)
                    onActivated: z = ++scene.windowOrder
                    content: [
                        Loader {
                            id: playback
                            anchors.fill: parent
                            active: screenFrame.visible
                            sourceComponent: CallTile {
                                directory: boards.directory
                                colors: boards.colors
                                participant: boards.screenPeers[screenFrame.modelData] ?? ({})
                                kind: "screen"
                                compact: boards.compact
                                compactVolume: true
                                inlineVideo: true
                                viewerAvailable: true
                                onViewerRequested: boards.directory.showScreen(participant.id)
                                onHideRequested: {
                                    boards.showScreen(screenFrame.modelData, false)
                                    screenIndicators.itemAt(screenFrame.index)?.indicator.forceActiveFocus()
                                }
                            }
                        }
                    ]
                }
            }
          }
        }
        }
    }
}
