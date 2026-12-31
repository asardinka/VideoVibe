// Run independently with qmltestrunner -platform offscreen. No call,
// clipboard, files, web requests or media devices are started by this test.
import QtQuick
import QtQuick.Controls
import QtTest
import "../../ui/client"

Item {
    id: root
    width: 320
    height: 360
    QtObject {
        id: fixture
        signal roomChanged()
        signal chatChanged()
        property bool active: true
        property int uploadPercent: -1
        property string chatError
        property var attachments: []
        property var messages: []
        property string latest
        property string copied
        property string sent
        function setChatReading(value) {}
        function chatMarkup(text, reveal, linkColor) {
            return text.indexOf("||") >= 0 ? "<p>" + text.replace(/\|\|(.+?)\|\|/g, reveal ? "$1" : "•••") + "</p>" : ""
        }
        function sendChat(text, replyId) {
            sent = text
            chatChanged()
            return true
        }
        function react(id, emoji) { latest = id + emoji }
        function copyText(text) { copied = text }
        onMessagesChanged: chatChanged()
    }
    RoomChat {
        id: chat
        anchors.fill: parent
        workspace: fixture
        compact: true
        textSize: 14
        colors: ({
            backdrop: "#0d0f14", panel: "#151922", raised: "#1d222d", outline: "#2b3140",
            foreground: "#e8ebf2", muted: "#949cad", accent: "#5b8cff", accentText: "#101522",
            accentHover: "#4a78f0", focusRing: "#7aa2ff", danger: "#ff5c5c", buttonHover: "#2a3144"
        })
    }

    TestCase {
        name: "RoomChat"
        when: windowShown
        function message(mine = false) {
            return { id: "m", ts: 1, name: "Иван", text: "OK", parts: [{ text: "OK", code: false, spoiler: false }],
                files: [], replyName: "", mine, canDelete: mine, reactionGroups: [] }
        }
        function init() {
            root.width = 320
            chat.textSize = 14
            chat.compact = true
            chat.overlayScale = 1
            chat.safeInsets = Qt.rect(0, 0, 0, 0)
            mouseMove(root, root.width - 1, root.height - 1)
            fixture.latest = ""
            fixture.copied = ""
            fixture.sent = ""
            fixture.messages = [message()]
            wait(20)
        }
        function cleanup() {
            chat.dismissActions()
            fixture.messages = []
        }
        function openMenu() {
            const trigger = findChild(chat, "chatActions")
            verify(!!trigger)
            trigger.click()
            const popup = findChild(chat, "chatActionMenu")
            verify(!!popup)
            tryCompare(popup, "opened", true)
            wait(10)
            return popup
        }
        function test_compactReactionBar() {
            const bar = findChild(chat, "chatQuickRow")
            const popup = findChild(chat, "chatActionMenu")
            verify(!!bar && !bar.visible)
            const bubble = findChild(chat, "chatMessagePart")
            const tap = touchEvent(bubble)
            tap.press(0).commit()
            tap.release(0).commit()
            tryCompare(bar, "visible", true)
            wait(25)
            const first = findChild(bar, "chatQuickReaction0")
            for (let i = 0; i < 5; i++) {
                const b = findChild(bar, "chatQuickReaction" + i)
                compare(b.y, first.y)
                verify(b.width >= 44 && b.height >= 44)
                verify(b.x + b.width <= bar.width + 1)
                compare(b.emoji, chat.quickReactions[i])
            }
            const select = touchEvent(first)
            select.press(0).commit()
            select.release(0).commit()
            tryCompare(fixture, "latest", "m👍")
            compare(popup.visible, false)
            compare(chat.reactingId, "")
        }
        function test_hoverAndFocusDoNotMoveMessages() {
            chat.compact = false
            const list = findChild(chat, "roomChatMessages")
            fixture.messages = [message(), outgoing("ответ")]
            wait(40)
            const row = list.itemAtIndex(0)
            const bar = findChild(row, "chatQuickRow")
            const bubble = findChild(row, "chatMessagePart")
            const next = list.itemAtIndex(1)
            const top = next.mapToItem(list, 0, 0).y
            const h = row.height
            verify(!bar.visible)
            mouseMove(bubble)
            tryCompare(bar, "visible", true)
            compare(row.height, h)
            compare(next.mapToItem(list, 0, 0).y, top)
            mouseClick(findChild(bar, "chatQuickReaction3"))
            compare(fixture.latest, "m🔥")
            mouseMove(root, root.width - 1, root.height - 1)
            tryCompare(bar, "visible", false)
            const trigger = findChild(row, "chatReactToggle")
            findChild(chat, "roomChatComposer").forceActiveFocus()
            trigger.forceActiveFocus(Qt.TabFocusReason)
            tryCompare(bar, "visible", true)
            keyClick(Qt.Key_Return)
            tryVerify(() => findChild(bar, "chatQuickReaction0").activeFocus)
            keyClick(Qt.Key_Right)
            keyClick(Qt.Key_Return)
            tryCompare(fixture, "latest", "m❤️")
            verify(trigger.activeFocus)
            compare(next.mapToItem(list, 0, 0).y, top)
        }
        function test_menuActions() {
            const popup = openMenu()
            const content = popup.contentItem
            verify(!findChild(content, "chatQuickReaction0"))
            verify(!findChild(content, "chatEdit").visible)
            verify(!findChild(content, "chatDelete").visible)
            verify(popup.height <= 170)
            verify(findChild(content, "chatReply").activeFocus)
            verify(findChild(content, "chatCopy").visible)
            keyClick(Qt.Key_Down)
            keyClick(Qt.Key_Return)
            tryCompare(fixture, "copied", "OK")
            tryCompare(popup, "visible", false)
        }
        function test_updateAndRemoveInlineReaction() {
            const list = findChild(chat, "roomChatMessages")
            const first = message()
            const second = message(true)
            second.id = "file"
            second.parts = []
            second.text = ""
            second.files = [{ name: "DeepMonitor-windows.exe", url: "file" }]
            fixture.messages = [first, second]
            wait(40)
            const row = list.itemAtIndex(1)
            const bar = findChild(row, "chatQuickRow")
            const trigger = findChild(row, "chatReactToggle")
            const tap = touchEvent(trigger)
            tap.press(0).commit()
            tap.release(0).commit()
            tryCompare(bar, "visible", true)
            wait(25)
            const target = findChild(bar, "chatQuickReaction3")
            const choose = touchEvent(target)
            choose.press(0).commit()
            choose.release(0).commit()
            tryCompare(fixture, "latest", "file🔥")
            compare(findChild(chat, "chatActionMenu").visible, false)
            const marked = Object.assign({}, second, {
                reactionGroups: [{ emoji: "🔥", mine: true, people: ["A", "B"] }]
            })
            fixture.messages = [first, marked]
            wait(30)
            verify(target.highlighted)
            const chips = findChild(row, "chatReactions")
            const counts = chips.children.filter(button => button.emoji === "🔥")
            compare(counts.length, 1)
            compare(counts[0].count, 2)
            verify(!findChild(list.itemAtIndex(0), "chatReactions").visible)
            fixture.messages = [first, second]
            wait(25)
            verify(!chips.visible)
            verify(!target.highlighted)
        }
        function test_ownActionsAtLargeScale() {
            chat.compact = false
            chat.safeInsets = Qt.rect(10, 24, 16, 20)
            chat.overlayScale = 2
            fixture.messages = [message(true)]
            wait(25)
            const popup = openMenu()
            verify(popup.x >= 10 && popup.y >= 24)
            verify(popup.x + popup.width * popup.scale <= root.width - 16 + 1)
            verify(popup.y + popup.height * popup.scale <= root.height - 20 + 1)
            verify(findChild(popup.contentItem, "chatEdit").visible)
            verify(findChild(popup.contentItem, "chatDelete").visible)
            keyClick(Qt.Key_Escape)
            tryCompare(popup, "visible", false)
        }
        function test_revalidateOpenMenu() {
            const popup = openMenu()
            const updated = message()
            updated.text = "new"
            fixture.messages = [updated]
            findChild(popup.contentItem, "chatCopy").click()
            compare(fixture.copied, "new")
            tryCompare(popup, "visible", false)
            wait(20)
            openMenu()
            fixture.messages = []
            tryCompare(popup, "visible", false)
            compare(chat.selectedId, "")
        }
        function test_chipWrappingAndToggle() {
            const updated = message()
            updated.reactionGroups = chat.quickReactions.concat(["__proto__"])
                .map(emoji => ({ emoji, mine: true, people: ["A", "B"] }))
            fixture.messages = [updated]
            wait(50)
            const chips = findChild(chat, "chatReactions")
            verify(!!chips)
            verify(chips.height >= 88)
            const buttons = chips.children.filter(b => b.emoji)
            compare(buttons.length, 6)
            for (const b of buttons) {
                verify(b.x + b.width <= chips.width + 1)
                verify(b.y + b.height <= chips.height + 1)
            }
            buttons[2].click()
            compare(fixture.latest, "m😂")
        }
        function outgoing(text) {
            const m = message(true)
            m.id = "mine"
            m.name = "фыв"
            m.text = text
            m.parts = [{ text, code: false, spoiler: text.indexOf("||") >= 0 }]
            return m
        }
        function test_outgoingGeometry() {
            const list = findChild(chat, "roomChatMessages")
            for (const width of [412, 250, 320]) {
                root.width = width
                chat.compact = width !== 412
                chat.textSize = width === 250 ? 20 : 14
                for (const text of ["эй", "Всем ||кто||", "||я||", "Всем кто ||читает|| " + "я".repeat(90)]) {
                    fixture.messages = [outgoing(text)]
                    // Wait for the actual layout pass at the selected scale.
                    verify(waitForPolish(root.Window.window))
                    const row = list.itemAtIndex(0)
                    const part = findChild(row, "chatMessagePart")
                    const spoiler = findChild(row, "chatSpoiler")
                    const more = findChild(row, "chatActions")
                    const bar = findChild(row, "chatQuickRow")
                    chat.reactingId = "mine"
                    wait(20)
                    verify(bar.mapToItem(list, 0, 0).x >= 11)
                    verify(bar.mapToItem(list, bar.width, 0).x <= width - 11)
                    for (let i = 0; i < 5; i++) {
                        const button = findChild(bar, "chatQuickReaction" + i)
                        const glyph = findChild(button, "chatReactionGlyph")
                        verify(!glyph.truncated, button.emoji + " elided in " + button.width)
                        verify(glyph.width > 0)
                        verify(button.mapToItem(more, button.width, button.height).x <= 0
                            || button.mapToItem(more, button.width, button.height).y <= 0)
                    }
                    compare(list.width, width)
                    compare(spoiler.visible, text.indexOf("||") >= 0)
                    for (let reveal = 0; reveal <= Number(spoiler.visible); ++reveal) {
                        if (reveal) {
                            spoiler.click()
                            verify(waitForPolish(root.Window.window))
                        }
                        for (const item of [part, spoiler, more]) {
                            if (!item.visible) continue
                            verify(item.mapToItem(list, 0, 0).x >= 11)
                            const right = item.mapToItem(list, item.width, 0).x
                            verify(Math.abs(right - width + (item === more ? 17 : 12)) <= 1,
                                item.objectName + " right " + right + " in " + width)
                        }
                        const available = part.width - part.leftPadding - part.rightPadding
                        verify(part.contentWidth <= available + 1, part.contentWidth + " in " + available)
                    }
                }
            }
        }
        function history(size, start = 0) {
            const rows = []
            for (let i = 0; i < size; i++) {
                const row = message()
                row.id = "m" + (i + start)
                rows.push(row)
            }
            return rows
        }
        function test_spoilerOnReactionAndEdit() {
            fixture.messages = [outgoing("||первый||")]
            wait(35)
            const part = findChild(chat, "chatMessagePart")
            findChild(chat, "chatSpoiler").click()
            compare(part.getText(0, part.length), "первый")
            const updated = outgoing("||первый||")
            updated.reactionGroups = [{emoji: "👍", mine: false, people: ["A"]}]
            fixture.messages = [updated]
            wait(35)
            compare(findChild(chat, "chatMessagePart"), part)
            compare(part.getText(0, part.length), "первый")
            fixture.messages = [outgoing("||второй||")]
            wait(35)
            const edited = findChild(chat, "chatMessagePart")
            compare(edited.getText(0, edited.length), "•••")
        }
        function test_markdownWithoutToolbar_data() {
            return [{ tag: "compact", compact: true }, { tag: "desktop", compact: false }]
        }
        function test_markdownWithoutToolbar(data) {
            chat.compact = data.compact
            const composer = findChild(chat, "roomChatComposer")
            verify(!findChild(chat, "chatFormatting"))
            composer.forceActiveFocus()
            composer.text = "Текст и _курсив_"
            composer.select(0, 5)
            keyClick(Qt.Key_B, Qt.ControlModifier)
            compare(composer.text, "**Текст** и _курсив_")
            findChild(chat, "sendChatButton").click()
            compare(fixture.sent, "**Текст** и _курсив_")
            compare(composer.text, "")
        }
        function test_sendThenReceiveEcho() {
            const list = findChild(chat, "roomChatMessages")
            const composer = findChild(chat, "roomChatComposer")
            fixture.messages = history(100)
            wait(40)
            verify(list.atYEnd)
            composer.text = "эй"
            findChild(chat, "sendChatButton").click()
            compare(fixture.sent, "эй")
            compare(composer.text, "")
            wait(40)
            fixture.messages = history(99, 1).concat(outgoing(fixture.sent))
            wait(80)
            verify(list.atYEnd)
            const last = list.itemAtIndex(99)
            verify(!!last)
            compare(findChild(last, "chatMessagePart").text, "эй")
            verify(last.mapToItem(list, 0, 0).y >= 0)
            verify(last.mapToItem(list, 0, last.height).y <= list.height)
        }
        function test_readingHistory() {
            const list = findChild(chat, "roomChatMessages")
            fixture.messages = history(100)
            wait(40)
            verify(list.atYEnd)
            mouseMove(list, 10, 90)
            mouseClick(list, 10, 90)
            mouseWheel(list, 10, 90, 0, 480)
            tryCompare(list, "atYEnd", false)
            tryCompare(list, "moving", false)
            const first = list.indexAt(10, list.contentY + 40)
            verify(first > 0 && first < 99)
            const row = list.itemAtIndex(first)
            const before = row.mapToItem(list, 0, 0).y
            fixture.messages = history(100, 1)
            wait(60)
            verify(!list.atYEnd)
            compare(list.itemAtIndex(first - 1), row)
            compare(row.mapToItem(list, 0, 0).y, before)
            findChild(chat, "roomChatComposer").text = "эй"
            findChild(chat, "sendChatButton").click()
            tryCompare(list, "atYEnd", true)
        }
    }
}
