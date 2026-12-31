pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import QtQuick.Window

Item {
    id: chat
    required property var workspace
    required property var colors
    required property int textSize
    required property bool compact
    property real overlayScale: 1
    property rect safeInsets: Qt.rect(0, 0, 0, 0)
    readonly property color ink: colors.foreground
    // Keep these two ratios in sync with chat-surface.css. A primary
    // swatch on a tinted message can be too dim to use as link text.
    readonly property color linkInk: Qt.tint(colors.accent, Qt.alpha(ink, 0.35))
    readonly property color muted: Qt.tint(colors.muted, Qt.alpha(ink, 0.28))
    readonly property color border: colors.outline
    readonly property var quickReactions: ["👍", "❤️", "😂", "🔥", "👀"]
    property var editing
    property var replying
    property string storedDraft
    property string selectedId: ""
    property string reactingId: ""
    function showReactions(id) {
        reactingId = reactingId === id ? "" : id
    }
    readonly property var selectedMessage: selectedId ? workspace.messages.find(m => m.id === selectedId) : null
    readonly property bool editingMissing: !!editing && !workspace.messages.some(message => message.id === editing.id)

    function formatSelection(mark) {
        let start = composer.selectionStart
        let end = composer.selectionEnd
        const source = composer.text
        if (mark === ">") {
            if (end > start && source[end - 1] === "\n") --end
            const left = source.slice(0, start).lastIndexOf("\n") + 1
            const lines = source.slice(left, end).split("\n")
            const remove = lines.every(line => line.startsWith("> "))
            const result = lines.map(line => remove ? line.slice(2) : "> " + line).join("\n")
            composer.remove(left, end)
            composer.insert(left, result)
            composer.forceActiveFocus()
            composer.select(Math.max(left, start + (remove ? -2 : 2)), left + result.length)
            return
        }
        while (start < end && /\s/.test(source[start])) start++
        while (end > start && /\s/.test(source[end - 1])) end--
        const value = source.slice(start, end)
        if (mark === "_" && ((start && !/\s/.test(source[start - 1]))
            || (end < source.length && !/\s/.test(source[end])))
            && !(source[start - 1] === "_" && source[end] === "_")) mark = "*"
        let prefix = mark
        let suffix = mark === "[" ? "](https://)" : mark
        if (mark === "`") {
            for (const run of value.match(/\x60+/g) || []) {
                if (run.length >= prefix.length) prefix = "`".repeat(run.length + 1)
            }
            suffix = prefix
            if (value.startsWith("`") || value.endsWith("`")) { prefix += " "; suffix = " " + suffix }
        }
        const unmark = mark !== "[" && start >= prefix.length
            && source.slice(start - prefix.length, start) === prefix && source.slice(end, end + suffix.length) === suffix
        const content = mark === "[" ? value.replace(/[\[\]\\]/g, "\\$&") : value
        const left = unmark ? start - prefix.length : start
        composer.remove(left, unmark ? end + suffix.length : end)
        composer.insert(left, unmark ? value : prefix + content + suffix)
        const from = unmark ? left : left + prefix.length
        composer.forceActiveFocus()
        if (mark === "[" && value.length)
            composer.select(from + content.length + 2, from + content.length + 10)
        else composer.select(from, from + content.length)
    }

    function hasPreview(file) {
        return String(file.preview ?? "").length > 0
    }

    function dismissActions() {
        messageMenu.close()
        deleteMessage.close()
        deleteMessage.targetId = ""
        selectedId = ""
        reactingId = ""
    }

    onVisibleChanged: {
        if (!workspace) return
        workspace.setChatReading(visible)
        if (visible) messages?.followLatest()
        else {
            viewer.close()
            dismissActions()
            if (composer?.activeFocus) composer.focus = false
        }
    }
    Connections {
        target: chat.workspace
        function onRoomChanged() {
            if (chat.workspace.active) return
            viewer.close()
            composer.clear()
            chat.replying = undefined
            chat.editing = undefined
            chat.storedDraft = ""
            chat.dismissActions()
        }
        function onChatChanged() {
            if (chat.reactingId && !chat.workspace.messages.some(m => m.id === chat.reactingId))
                chat.reactingId = ""
            if (chat.selectedId && !chat.workspace.messages.some(m => m.id === chat.selectedId))
                chat.dismissActions()
            if (deleteMessage.visible && !chat.workspace.messages.some(m => m.id === deleteMessage.targetId && m.canDelete))
                deleteMessage.close()
            if (!viewer.visible) return
            const present = viewer.messageId === undefined
                ? chat.workspace.attachments.some(file => file.url === viewer.imageFile?.url)
                : chat.workspace.messages.some(message => message.id === viewer.messageId)
            if (!present) viewer.close()
        }
    }

    function finishEdit() {
        composer.text = storedDraft
        storedDraft = ""
        editing = undefined
    }

    function publish() {
        if (editingMissing || workspace.uploadPercent >= 0) return
        if (editing) {
            if (workspace.editChat(editing.id, composer.text)) finishEdit()
        } else if (workspace.sendChat(composer.text, replying ? replying.id : "")) {
            composer.clear()
            replying = undefined
            messages.followLatest()
        }
    }

    function openFile(file) {
        const scope = workspace.attachmentSaveScope?.(file.url)
        if (!scope) {
            workspace.openAttachment(file.url)
            return
        }
        destination.scope = scope
        destination.source = file.url
        destination.title = qsTr("Save attachment") + " · " + file.name
        destination.open()
    }

    FileDialog {
        id: destination
        objectName: "attachmentDestination"
        property string source
        property string scope
        fileMode: FileDialog.SaveFile
        onAccepted: if (chat.workspace.active) chat.workspace.saveAttachment(source, scope, selectedFile)
    }

    FileDialog {
        id: files
        title: qsTr("Select attachments")
        fileMode: FileDialog.OpenFiles
        onAccepted: if (chat.workspace.active) chat.workspace.addAttachments(selectedFiles)
    }

    component PreviewButton: Button {
        id: tile
        required property var file
        property bool single: false
        property size maxSourceSize: single ? Qt.size(800, 700) : Qt.size(420, 420)
        objectName: "chatImagePreview"
        text: file.name
        Accessible.name: text
        Accessible.description: qsTr("Open attachment")
        padding: 3
        hoverEnabled: true
        contentItem: Item {
            clip: true
            Image {
                id: thumbnail
                anchors.fill: parent
                source: tile.file.preview ?? ""
                asynchronous: true
                autoTransform: true
                cache: false
                sourceSize: tile.maxSourceSize
                fillMode: tile.single ? Image.PreserveAspectFit : Image.PreserveAspectCrop
                scale: tile.down ? 0.97 : 1
                Behavior on scale { NumberAnimation { duration: 85 } }
            }
            BusyIndicator {
                anchors.centerIn: parent
                width: 28
                height: 28
                running: thumbnail.status === Image.Loading
            }
            Label {
                visible: thumbnail.status === Image.Error
                width: parent.width
                anchors.centerIn: parent
                text: tile.text
                textFormat: Text.PlainText
                color: chat.muted
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideMiddle
            }
        }
        background: Rectangle {
            radius: 9
            color: chat.colors.raised
            border.width: tile.visualFocus || tile.hovered || tile.down ? 2 : 0
            border.color: chat.colors.focusRing
        }
    }

    Popup {
        id: viewer
        objectName: "chatImageViewer"
        parent: Overlay.overlay
        anchors.centerIn: parent
        scale: chat.overlayScale
        width: parent ? parent.width / scale : 0
        height: parent ? parent.height / scale : 0
        padding: 8
        modal: true
        focus: true
        closePolicy: Popup.CloseOnEscape
        background: Rectangle { color: "#ee080b10" }
        property var messageId
        property var images: []
        property int current: 0
        readonly property var imageFile: images[current]

        function show(id, files, index) {
            messageId = id
            images = files
            current = index
            open()
        }
        function step(direction) {
            if (images.length > 1) current = (current + direction + images.length) % images.length
        }
        onClosed: {
            images = []
            messageId = undefined
        }

        component ViewerButton: WebButton {
            id: control
            colors: chat.colors
            iconOnly: true
            round: true
            buttonHeight: 44
            ink: "white"
            background: Rectangle {
                radius: height / 2
                scale: control.pressScale
                color: control.hovered || control.down ? "#48ffffff" : "#26ffffff"
                border.width: control.visualFocus ? 2 : 0
                border.color: "white"
                Behavior on color { ColorAnimation { duration: 110 } }
            }
        }
        contentItem: ColumnLayout {
            focus: true
            Keys.onLeftPressed: viewer.step(-1)
            Keys.onRightPressed: viewer.step(1)
            Keys.onBackPressed: viewer.close()
            Keys.onShortcutOverride: event => {
                if ([Qt.Key_Back, Qt.Key_Left, Qt.Key_Right, Qt.Key_Escape].includes(event.key)) event.accepted = true
            }
            RowLayout {
                Layout.fillWidth: true
                Label {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    Layout.leftMargin: 8
                    text: viewer.imageFile?.name ?? ""
                    textFormat: Text.PlainText
                    elide: Text.ElideMiddle
                    color: "white"
                }
                ViewerButton {
                    glyph: "external"
                    text: qsTr("Open attachment")
                    onClicked: if (viewer.imageFile) chat.openFile(viewer.imageFile)
                }
                ViewerButton {
                    glyph: "close"
                    text: qsTr("Close")
                    onClicked: viewer.close()
                }
            }
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Image {
                    id: fullImage
                    objectName: "chatFullImage"
                    anchors.fill: parent
                    source: viewer.imageFile?.preview ?? ""
                    asynchronous: true
                    autoTransform: true
                    sourceSize: {
                        const dpr = Screen.devicePixelRatio || 1
                        const w = Math.min(2560, Math.max(512, Math.ceil(parent.width * dpr)))
                        const h = Math.min(2560, Math.max(512, Math.ceil(parent.height * dpr)))
                        return Qt.size(w, h)
                    }
                    cache: false
                    fillMode: Image.PreserveAspectFit
                    Accessible.name: viewer.imageFile?.name ?? ""
                }
                BusyIndicator { anchors.centerIn: parent; running: fullImage.status === Image.Loading }
                Label {
                    anchors.centerIn: parent
                    visible: fullImage.status === Image.Error
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    color: "white"
                    text: qsTr("Could not load the image.")
                }
                MouseArea {
                    anchors.fill: parent
                    property point start
                    onPressed: event => start = Qt.point(event.x, event.y)
                    onReleased: event => {
                        const dx = event.x - start.x
                        const dy = event.y - start.y
                        if (Math.abs(dx) > Math.max(50, Math.abs(dy) * 1.5)) viewer.step(dx < 0 ? 1 : -1)
                        else if (Math.abs(dx) + Math.abs(dy) < 10
                                 && (Math.abs(event.x - width / 2) > fullImage.paintedWidth / 2
                                     || Math.abs(event.y - height / 2) > fullImage.paintedHeight / 2))
                            viewer.close()
                    }
                }
            }
            RowLayout {
                visible: viewer.images.length > 1
                Layout.alignment: Qt.AlignHCenter
                spacing: 16
                ViewerButton {
                    glyph: "chevronLeft"
                    text: qsTr("Previous image")
                    onClicked: viewer.step(-1)
                }
                Label {
                    color: "white"
                    text: (viewer.current + 1) + " / " + viewer.images.length
                    font.weight: Font.DemiBold
                }
                ViewerButton {
                    glyph: "chevron"
                    text: qsTr("Next image")
                    onClicked: viewer.step(1)
                }
            }
        }
    }

    // Unknown reactions from older clients remain plain text.
    component ReactionButton: Button {
        id: reaction
        required property string emoji
        property int count: 0
        property string people: ""
        readonly property bool quick: count === 0
        text: quick ? emoji : emoji + " " + count
        Accessible.name: qsTr("React") + " " + text
        Accessible.checkable: true
        Accessible.checked: highlighted
        Accessible.description: people
        activeFocusOnTab: true
        hoverEnabled: true
        padding: 0
        implicitHeight: chat.compact ? 44 : 28
        implicitWidth: quick ? implicitHeight : Math.max(implicitHeight, glyph.implicitWidth + total.implicitWidth + 15)
        ToolTip.visible: !quick && people.length > 0 && (hovered || visualFocus)
        ToolTip.text: people.replace(/&/g, "&amp;").replace(/</g, "&lt;")
        ToolTip.delay: 450
        contentItem: Item {
            Row {
                anchors.centerIn: parent
                spacing: 4
                Text {
                    id: glyph
                    objectName: "chatReactionGlyph"
                    anchors.verticalCenter: parent.verticalCenter
                    text: reaction.emoji
                    textFormat: Text.PlainText
                    font.family: Qt.platform.os === "windows" && chat.quickReactions.includes(text)
                                 ? "Segoe UI Emoji" : reaction.font.family
                    font.pixelSize: chat.quickReactions.includes(text) ? (chat.compact ? 18 : 15) : 13
                    opacity: reaction.quick && !reaction.hovered && !reaction.activeFocus && !reaction.down ? 0.7 : 1
                    color: chat.ink
                    width: Math.min(implicitWidth, Math.max(0, reaction.width - total.implicitWidth - (reaction.quick ? 0 : 8)))
                    elide: Text.ElideRight
                }
                Text {
                    id: total
                    anchors.verticalCenter: parent.verticalCenter
                    text: reaction.quick ? "" : reaction.count
                    visible: !reaction.quick
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    color: reaction.highlighted ? chat.linkInk : chat.ink
                }
            }
        }
        background: Rectangle {
            radius: height / 2
            color: reaction.highlighted ? Qt.alpha(chat.colors.accent, 0.18)
                 : reaction.down || reaction.hovered ? chat.colors.buttonHover
                 : reaction.quick ? "transparent" : Qt.alpha(chat.ink, 0.07)
            border.width: reaction.visualFocus ? 2 : reaction.highlighted ? 1 : 0
            border.color: chat.linkInk
        }
    }

    component MessageAction: Button {
        id: action
        required property string glyph
        property color ink: chat.ink
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        implicitHeight: chat.compact ? 44 : 34
        hoverEnabled: true
        activeFocusOnTab: true
        Accessible.name: text
        onActiveFocusChanged: if (activeFocus) messageMenu.reveal(this)
        horizontalPadding: 10
        verticalPadding: 0
        contentItem: RowLayout {
            spacing: 10
            WebIcon { name: action.glyph; ink: action.ink; implicitWidth: 16; implicitHeight: 16 }
            Label {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: action.text
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: action.ink
                font.pixelSize: 14
            }
        }
        background: Rectangle {
            radius: 8
            color: action.hovered || action.down ? chat.colors.buttonHover : "transparent"
            border.width: action.visualFocus ? 2 : 0
            border.color: chat.linkInk
        }
    }

    Popup {
        id: messageMenu
        objectName: "chatActionMenu"
        parent: Overlay.overlay
        property rect trigger
        readonly property real leftEdge: chat.safeInsets.x + 6
        readonly property real topEdge: chat.safeInsets.y + 6
        readonly property real rightEdge: (parent?.width ?? 0) - chat.safeInsets.width - 6
        readonly property real bottomEdge: Math.min((parent?.height ?? 0) - chat.safeInsets.height,
            InputMethod.visible && InputMethod.keyboardRectangle.y > 0
            ? InputMethod.keyboardRectangle.y : (parent?.height ?? 0)) - 6
        scale: Math.max(0.1, Math.min(chat.overlayScale, (rightEdge - leftEdge) / width))
        transformOrigin: Popup.TopLeft
        width: chat.compact ? 244 : 220
        height: Math.max(0, Math.min(menuList.implicitHeight + 2 * padding, (bottomEdge - topEdge) / scale))
        x: Math.max(leftEdge, Math.min(rightEdge - width * scale,
            chat.selectedMessage?.mine ? trigger.x + trigger.width - width * scale : trigger.x))
        y: Math.max(topEdge, Math.min(bottomEdge - height * scale,
            trigger.y + trigger.height + 5 + height * scale <= bottomEdge
                ? trigger.y + trigger.height + 5 : trigger.y - height * scale - 5))
        padding: 8
        modal: true
        dim: false
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        function show(messageId, button) {
            chat.selectedId = messageId
            if (!chat.selectedMessage) return
            trigger = button.mapToItem(parent, 0, 0, button.width, button.height)
            scroll.contentY = 0
            open()
        }
        function reveal(button) {
            const top = button.mapToItem(menuList, 0, 0).y
            if (top < scroll.contentY) scroll.contentY = top
            else if (top + button.height > scroll.contentY + scroll.height)
                scroll.contentY = top + button.height - scroll.height
        }
        function actions() {
            return [replyAction, copyAction, editAction, deleteAction].filter(button => button.visible)
        }
        onOpened: actions()[0]?.forceActiveFocus(Qt.TabFocusReason)
        onClosed: chat.selectedId = ""
        background: Rectangle {
            radius: 15
            color: chat.colors.panel
            border.color: chat.border
        }
        contentItem: Flickable {
            id: scroll
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            contentHeight: menuList.implicitHeight
            contentWidth: width
            ScrollBar.vertical: ScrollBar {}
            ColumnLayout {
                id: menuList
                width: scroll.width
                spacing: 2
                MessageAction {
                    id: replyAction
                    objectName: "chatReply"
                    glyph: "reply"
                    text: qsTr("Reply")
                    visible: !chat.editing
                    onClicked: {
                        chat.replying = chat.selectedMessage
                        messageMenu.close()
                        composer.forceActiveFocus()
                    }
                }
                MessageAction {
                    id: copyAction
                    objectName: "chatCopy"
                    glyph: "copy"
                    text: qsTr("Copy text")
                    visible: !!chat.selectedMessage?.text
                    onClicked: {
                        if (chat.selectedMessage) chat.workspace.copyText(chat.selectedMessage.text)
                        messageMenu.close()
                    }
                }
                MessageAction {
                    id: editAction
                    objectName: "chatEdit"
                    glyph: "edit"
                    text: qsTr("Edit")
                    visible: !chat.editing && !!chat.selectedMessage?.mine && !!chat.selectedMessage.text
                    onClicked: {
                        if (!chat.selectedMessage) return
                        chat.storedDraft = composer.text
                        chat.editing = chat.selectedMessage
                        composer.text = chat.editing.text
                        messageMenu.close()
                        composer.forceActiveFocus()
                    }
                }
                MessageAction {
                    id: deleteAction
                    objectName: "chatDelete"
                    glyph: "trash"
                    text: qsTr("Delete")
                    ink: Qt.tint(chat.colors.danger, Qt.alpha(chat.ink, 0.35))
                    visible: !!chat.selectedMessage?.canDelete
                    onClicked: {
                        if (!chat.selectedMessage?.canDelete) return
                        deleteMessage.targetId = chat.selectedId
                        messageMenu.close()
                        deleteMessage.open()
                    }
                }
                Keys.onBackPressed: messageMenu.close()
                Keys.onShortcutOverride: event => {
                    if ([Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down, Qt.Key_Escape, Qt.Key_Back].includes(event.key))
                        event.accepted = true
                }
                Keys.onPressed: event => {
                    const focused = chat.Window.activeFocusItem
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        const button = focused as Button
                        if (button) button.click()
                    } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
                        const items = messageMenu.actions()
                        if (!items.length) return
                        const current = Math.max(0, items.indexOf(focused))
                        const next = items[(current + (event.key === Qt.Key_Up ? -1 : 1) + items.length) % items.length]
                        next.forceActiveFocus(Qt.TabFocusReason)
                    } else return
                    event.accepted = true
                }
            }
        }
    }

    Dialog {
        id: deleteMessage
        property string targetId
        title: qsTr("Delete message?")
        anchors.centerIn: Overlay.overlay
        scale: chat.overlayScale
        modal: true
        standardButtons: Dialog.Yes | Dialog.No
        onAccepted: if (targetId && chat.workspace.messages.some(m => m.id === targetId && m.canDelete))
            chat.workspace.deleteChat(targetId)
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        ListView {
            id: messages
            objectName: "roomChatMessages"
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 16
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            topMargin: 12
            footer: Item { height: 12 }
            spacing: 16
            // A new QVariantList arrives on each chat notification, including
            // the server echo and reactions. Keep existing rows at their offsets.
            model: KeyedRows {
                id: chatRows
                entries: chat.workspace.messages
                keyField: "id"
                // At the 100-message cap both count and height can stay equal.
                onByKeyChanged: if (messages.following) Qt.callLater(messages.alignLatest)
            }
            currentIndex: -1
            property bool following: true
            function followLatest() {
                cancelFlick()
                following = true
                Qt.callLater(alignLatest)
            }
            function alignLatest() {
                if (!visible || !following || !count || moving || scrollBar.pressed) return
                forceLayout()
                positionViewAtEnd()
            }
            onContentHeightChanged: if (following) Qt.callLater(alignLatest)
            onHeightChanged: if (following) Qt.callLater(alignLatest)
            onMovementStarted: {
                following = false
                chat.reactingId = ""
            }
            onMovementEnded: following = atYEnd
            ScrollBar.vertical: ScrollBar {
                id: scrollBar
                onPressedChanged: messages.following = !pressed && messages.atYEnd
            }

            Label {
                visible: messages.count === 0
                anchors.horizontalCenter: parent.horizontalCenter
                y: 36
                font.pixelSize: chat.textSize
                color: chat.muted
                text: qsTr("No messages yet")
            }

            delegate: Item {
                id: card
                required property string rowKey
                readonly property var modelData: chatRows.byKey[rowKey]
                    ?? ({id: rowKey, text: "", parts: [], files: [], reactionGroups: [], ts: 0})
                // A reaction or another message must not rebuild this rich text
                // and close a spoiler. An edit invalidates every part.
                readonly property string sourceText: modelData.text ?? ""
                property var renderedParts: []
                onSourceTextChanged: renderedParts = modelData.parts
                readonly property real textWidth: Math.max(54, textMeasure.advanceWidth + 26)
                width: messages.width
                height: body.implicitHeight
                HoverHandler {
                    id: overMessage
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                }
                readonly property bool expanded: chat.reactingId === rowKey
                    || overMessage.hovered || reactToggle.visualFocus || quickRow.activeFocus
                    || more.visualFocus

                TextMetrics {
                    id: textMeasure
                    text: card.sourceText
                    font.pixelSize: chat.textSize
                }

                ColumnLayout {
                    id: body
                    anchors.top: parent.top
                    anchors.left: card.modelData.mine ? undefined : parent.left
                    anchors.right: card.modelData.mine ? parent.right : undefined
                    anchors.margins: 12
                    anchors.topMargin: 0
                    // The button to reveal a spoiler can be wider than its text.
                    // Only the bubble shrinks, all rows share the same edge.
                    width: Math.max(0, card.width - 24) * (chat.compact && card.width < 340 ? 1 : 0.9)
                    spacing: 3
                    RowLayout {
                        Layout.fillWidth: true
                        Label {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            text: card.modelData.name || ""
                            textFormat: Text.PlainText
                            color: chat.ink
                            font.weight: Font.DemiBold
                            font.pixelSize: Math.max(12, chat.textSize * 0.82)
                            horizontalAlignment: card.modelData.mine ? Text.AlignRight : Text.AlignLeft
                            elide: Text.ElideRight
                        }
                    }
                    Label {
                        Layout.fillWidth: true
                        visible: !!card.modelData.replyName
                        text: visible ? qsTr("Reply to %1 · %2").arg(card.modelData.replyName).arg(card.modelData.replyText) : ""
                        textFormat: Text.PlainText
                        color: chat.muted
                        elide: Text.ElideRight
                        font.pixelSize: 12
                    }
                    Repeater {
                        model: card.renderedParts
                        delegate: ColumnLayout {
                            id: part
                            required property var modelData
                            property bool reveal: false
                            readonly property string markup: modelData.code ? ""
                                : chat.workspace.chatMarkup(modelData.text, reveal, chat.linkInk)
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            Layout.alignment: card.modelData.mine ? Qt.AlignRight : Qt.AlignLeft
                            spacing: 2
                            onModelDataChanged: reveal = false
                            TextArea {
                                id: bubble
                                objectName: "chatMessagePart"
                                TapHandler {
                                    acceptedDevices: PointerDevice.TouchScreen | PointerDevice.Stylus
                                    onTapped: point => {
                                        if (!bubble.linkAt(point.position.x, point.position.y)
                                                && !bubble.selectedText)
                                            chat.showReactions(card.rowKey)
                                    }
                                }
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                Layout.maximumWidth: card.textWidth
                                Layout.alignment: card.modelData.mine ? Qt.AlignRight : Qt.AlignLeft
                                text: part.markup || part.modelData.text
                                Accessible.name: getText(0, length)
                                textFormat: part.markup ? TextEdit.RichText : TextEdit.PlainText
                                onLinkActivated: link => chat.workspace.openChatLink(link)
                                readOnly: true
                                selectByMouse: true
                                wrapMode: TextEdit.Wrap
                                color: chat.ink
                                palette.link: chat.linkInk
                                palette.linkVisited: chat.linkInk
                                selectionColor: chat.linkInk
                                selectedTextColor: chat.colors.panel
                                leftPadding: 11
                                rightPadding: 11
                                topPadding: 8
                                bottomPadding: 8
                                font.family: part.modelData.code ? "monospace" : Qt.platform.os === "android" ? "Roboto" : "Segoe UI"
                                font.pixelSize: chat.textSize
                                background: Rectangle {
                                    radius: 16
                                    topLeftRadius: card.modelData.mine ? 16 : 6
                                    topRightRadius: card.modelData.mine ? 6 : 16
                                    color: card.modelData.mine ? Qt.alpha(chat.colors.accent, 0.14)
                                          : Qt.alpha(chat.ink, 0.06)
                                }
                            }
                            WebButton {
                                objectName: "chatSpoiler"
                                Layout.minimumWidth: 0
                                Layout.alignment: card.modelData.mine ? Qt.AlignRight : Qt.AlignLeft
                                visible: part.modelData.spoiler
                                text: part.reveal ? qsTr("Hide spoiler") : qsTr("Show spoiler")
                                plain: true
                                colors: chat.colors
                                onClicked: part.reveal = !part.reveal
                            }
                        }
                    }
                    GridLayout {
                        id: gallery
                        readonly property var images: card.modelData.files.filter(chat.hasPreview)
                        visible: images.length > 0
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        columns: images.length <= 1 ? 1 : 2
                        columnSpacing: 4
                        rowSpacing: 4
                        Repeater {
                            model: gallery.images
                            delegate: PreviewButton {
                                required property int index
                                required property var modelData
                                file: modelData
                                single: gallery.images.length === 1
                                Layout.columnSpan: index === 0 && gallery.images.length % 2 ? gallery.columns : 1
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                Layout.preferredWidth: 1
                                Layout.preferredHeight: single ? Math.min(352, gallery.width * 0.8)
                                    : Math.min(176, gallery.width * 0.48)
                                onClicked: viewer.show(card.modelData.id, gallery.images, index)
                            }
                        }
                    }
                    Repeater {
                        model: card.modelData.files.filter(file => !chat.hasPreview(file))
                        delegate: WebButton {
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            colors: chat.colors
                            text: modelData.name
                            glyph: "file"
                            buttonHeight: chat.compact ? 44 : 36
                            Accessible.description: qsTr("Open attachment")
                            onClicked: chat.openFile(modelData)
                        }
                    }
                    Flow {
                        id: chips
                        objectName: "chatReactions"
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        layoutDirection: card.modelData.mine ? Qt.RightToLeft : Qt.LeftToRight
                        spacing: 4
                        visible: card.modelData.reactionGroups.length > 0
                        Repeater {
                            model: card.modelData.reactionGroups
                            delegate: ReactionButton {
                                required property var modelData
                                width: Math.min(implicitWidth, chips.width)
                                emoji: modelData.emoji
                                count: modelData.people.length
                                people: modelData.people.join(", ")
                                highlighted: modelData.mine
                                onClicked: chat.workspace.react(card.rowKey, emoji)
                            }
                        }
                    }
                    // Replace only the stamp area. The footer has identical
                    // height before and after a hover, even on a narrow board.
                    RowLayout {
                        id: footer
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        Layout.leftMargin: 5
                        Layout.rightMargin: 5
                        spacing: 2
                        readonly property int size: chat.compact ? 44 : 30
                        Item {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            implicitHeight: footer.size
                            Label {
                                anchors.fill: parent
                                visible: !card.expanded
                                verticalAlignment: Text.AlignVCenter
                                horizontalAlignment: card.modelData.mine ? Text.AlignRight : Text.AlignLeft
                                elide: Text.ElideRight
                                text: Qt.formatTime(new Date(card.modelData.ts), "HH:mm")
                                      + (card.modelData.editedTs ? " · " + qsTr("edited") : "")
                                color: chat.muted
                                font.pixelSize: Math.max(11, chat.textSize * 0.75)
                            }
                            FocusScope {
                                id: quickRow
                                objectName: "chatQuickRow"
                                anchors.fill: parent
                                visible: card.expanded
                                function enter() {
                                    const mine = card.modelData.reactionGroups.find(g => g.mine)
                                    options.itemAt(Math.max(0, chat.quickReactions.indexOf(mine?.emoji)))?.forceActiveFocus(Qt.TabFocusReason)
                                }
                                Row {
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: card.modelData.mine ? parent.width - width : 0
                                    Repeater {
                                        id: options
                                        model: chat.quickReactions
                                        delegate: ReactionButton {
                                            required property int index
                                            required property string modelData
                                            objectName: "chatQuickReaction" + index
                                            width: Math.min(implicitWidth, quickRow.width / options.count)
                                            emoji: modelData
                                            highlighted: card.modelData.reactionGroups.some(g => g.emoji === modelData && g.mine)
                                            activeFocusOnTab: false
                                            onClicked: {
                                                chat.workspace.react(card.rowKey, emoji)
                                                chat.reactingId = ""
                                                if (activeFocus) reactToggle.forceActiveFocus(Qt.OtherFocusReason)
                                            }
                                            Keys.onShortcutOverride: event => {
                                                if ([Qt.Key_Left, Qt.Key_Right, Qt.Key_Home, Qt.Key_End,
                                                     Qt.Key_Return, Qt.Key_Enter, Qt.Key_Escape].includes(event.key)) event.accepted = true
                                            }
                                            Keys.onPressed: event => {
                                                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) click()
                                                else if (event.key === Qt.Key_Escape) {
                                                    chat.reactingId = ""
                                                    reactToggle.forceActiveFocus(Qt.OtherFocusReason)
                                                } else {
                                                    let next
                                                    if (event.key === Qt.Key_Left) next = (index + options.count - 1) % options.count
                                                    else if (event.key === Qt.Key_Right) next = (index + 1) % options.count
                                                    else if (event.key === Qt.Key_Home) next = 0
                                                    else if (event.key === Qt.Key_End) next = options.count - 1
                                                    else return
                                                    options.itemAt(next)?.forceActiveFocus(Qt.TabFocusReason)
                                                }
                                                event.accepted = true
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        WebButton {
                            id: reactToggle
                            objectName: "chatReactToggle"
                            colors: chat.colors
                            buttonHeight: footer.size
                            glyph: "thumb"
                            glyphSize: 14
                            iconOnly: true
                            plain: true
                            text: qsTr("React")
                            visible: !chat.compact || chat.reactingId !== card.rowKey || quickRow.activeFocus
                            onClicked: {
                                if (visualFocus) quickRow.enter()
                                else chat.showReactions(card.rowKey)
                            }
                            Keys.onReturnPressed: quickRow.enter()
                            Keys.onEnterPressed: quickRow.enter()
                            Keys.onLeftPressed: quickRow.enter()
                            Keys.onRightPressed: quickRow.enter()
                        }
                        WebButton {
                            id: more
                            objectName: "chatActions"
                            visible: !chat.editing || !!card.sourceText || !!card.modelData.canDelete
                            colors: chat.colors
                            buttonHeight: footer.size
                            glyph: "more"
                            iconOnly: true
                            plain: true
                            text: qsTr("Message actions")
                            onClicked: {
                                chat.reactingId = ""
                                messageMenu.show(card.rowKey, this)
                            }
                        }
                    }
                }
            }
        }

        Label {
            Layout.fillWidth: true
            visible: text.length > 0
            text: chat.workspace.chatError
            textFormat: Text.PlainText
            color: chat.colors.danger
            wrapMode: Text.Wrap
        }
        RowLayout {
            Layout.fillWidth: true
            visible: !!chat.editing || !!chat.replying
            Label {
                Layout.fillWidth: true
                text: chat.editingMissing ? qsTr("Message no longer available") : chat.editing ? qsTr("Editing message")
                    : chat.replying ? qsTr("Reply to %1").arg(chat.replying.name) : ""
                textFormat: Text.PlainText
                color: chat.muted
                elide: Text.ElideRight
            }
            Button {
                text: qsTr("Cancel")
                onClicked: if (chat.editing) chat.finishEdit(); else chat.replying = undefined
            }
        }
        Repeater {
            model: chat.editing ? [] : chat.workspace.attachments
            delegate: RowLayout {
                id: attachment
                required property var modelData
                required property int index
                Layout.fillWidth: true
                PreviewButton {
                    visible: chat.hasPreview(attachment.modelData)
                    file: attachment.modelData
                    maxSourceSize: Qt.size(96, 96)
                    Layout.preferredWidth: 44
                    Layout.preferredHeight: 44
                    onClicked: viewer.show(undefined, [file], 0)
                }
                Label {
                    Layout.fillWidth: true
                    text: attachment.modelData.name
                    textFormat: Text.PlainText
                    elide: Text.ElideMiddle
                }
                WebButton {
                    colors: chat.colors
                    iconOnly: true
                    plain: true
                    buttonHeight: chat.compact ? 44 : 36
                    glyph: "close"
                    text: qsTr("Remove")
                    onClicked: chat.workspace.removeAttachment(attachment.index)
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            visible: chat.workspace.uploadPercent >= 0
            ProgressBar { Layout.fillWidth: true; from: 0; to: 100; value: chat.workspace.uploadPercent }
            Button { text: qsTr("Cancel upload"); onClicked: chat.workspace.cancelAttachments() }
        }
        Control {
            Layout.fillWidth: true
            Layout.leftMargin: 10
            Layout.rightMargin: 10
            Layout.bottomMargin: 10
            Layout.topMargin: 5
            padding: 5
            background: Rectangle {
                radius: 24
                color: Qt.alpha(chat.ink, composer.activeFocus ? 0.10 : 0.07)
                border.width: composer.activeFocus && !chat.compact ? 2 : 0
                border.color: chat.colors.focusRing
            }
            contentItem: RowLayout {
                spacing: 4
                WebButton {
                    Layout.alignment: Qt.AlignBottom
                    visible: !chat.editing
                    colors: chat.colors
                    text: qsTr("Attach files")
                    glyph: "attach"
                    plain: true
                    iconOnly: true
                    round: true
                    glyphSize: 17
                    buttonHeight: 44
                    Layout.preferredWidth: chat.compact ? 44 : 40
                    enabled: chat.workspace.uploadPercent < 0 && chat.workspace.attachments.length < 5
                    onClicked: files.open()
                }
                ScrollView {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(108, Math.max(44, composer.implicitHeight))
                    TextArea {
                        id: composer
                        objectName: "roomChatComposer"
                        persistentSelection: true
                        Accessible.name: qsTr("Message")
                        color: chat.ink
                        selectionColor: chat.linkInk
                        selectedTextColor: chat.colors.panel
                        font.pixelSize: chat.textSize
                        textFormat: TextEdit.PlainText
                        wrapMode: TextEdit.Wrap
                        background: null
                        leftPadding: 4
                        rightPadding: 4
                        topPadding: 10
                        bottomPadding: 10
                        Keys.onPressed: event => {
                            if (composer.inputMethodComposing) return
                            if (event.modifiers === Qt.ControlModifier) {
                                const mark = event.key === Qt.Key_B ? "**" : event.key === Qt.Key_I ? "_"
                                    : event.key === Qt.Key_U ? "++" : event.key === Qt.Key_K ? "[" : ""
                                if (mark) {
                                    chat.formatSelection(mark)
                                    event.accepted = true
                                    return
                                }
                            }
                            if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                                    && ((event.modifiers & Qt.ControlModifier)
                                        || (!chat.compact && !(event.modifiers & Qt.ShiftModifier)))) {
                                chat.publish()
                                event.accepted = true
                            }
                        }
                        DropArea {
                            anchors.fill: parent
                            enabled: !chat.editing
                            onDropped: drop => {
                                if (drop.hasUrls) chat.workspace.addAttachments(drop.urls)
                            }
                        }
                    }
                }
                WebButton {
                    id: sendButton
                    objectName: "sendChatButton"
                    Layout.alignment: Qt.AlignBottom
                    colors: chat.colors
                    text: chat.editing ? qsTr("Save edit") : qsTr("Send message")
                    glyph: chat.editing ? "" : "send"
                    round: true
                    buttonHeight: 44
                    iconOnly: !chat.editing
                    highlighted: enabled
                    opacity: 1
                    ink: enabled ? chat.colors.accentText : chat.muted
                    enabled: !chat.editingMissing && chat.workspace.uploadPercent < 0 && (!!composer.text.trim() || (!chat.editing && chat.workspace.attachments.length > 0))
                    background: Rectangle {
                        radius: height / 2
                        color: sendButton.enabled ? chat.colors.accent : Qt.alpha(chat.ink, 0.08)
                    }
                    onClicked: chat.publish()
                }
            }
        }
    }
}
