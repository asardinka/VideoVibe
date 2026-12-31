pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import VideoVibeClient

ColumnLayout {
    id: panel
    required property LobbyDirectory directory
    readonly property var colors: directory.appearance
    readonly property bool hard: directory.hardHotkeysAvailable
    property var draft: ({})
    property var check: ({})
    property string recording: ""
    property int pendingKey: 0
    property string pendingModifier: ""
    property string rejected: ""
    property bool edited: false
    spacing: 10

    readonly property var actions: {
        const list = [
            { key: "toggleMic", title: qsTr("Toggle microphone") },
            { key: "toggleAudio", title: qsTr("Toggle speakers (deafen)") },
            { key: "toggleCamera", title: qsTr("Toggle camera") },
            { key: "toggleScreen", title: qsTr("Toggle screen sharing") },
            { key: "toggleScreenAudio", title: qsTr("Toggle shared audio") }
        ]
        if (hard) {
            list.push(
                { key: "boardPen", title: qsTr("Pen") },
                { key: "boardErase", title: qsTr("Eraser") },
                { key: "boardSelect", title: qsTr("Select") },
                { key: "boardDelete", title: qsTr("Delete selection") },
                { key: "boardFit", title: qsTr("Fit board") },
                { key: "boardCircle", title: qsTr("Circle") },
                { key: "boardSave", title: qsTr("Save board") },
                { key: "boardPan", title: qsTr("Pan (hold)") },
                { key: "boardPeople", title: qsTr("Board participants") },
                { key: "boardTools", title: qsTr("Tools") },
                { key: "boardChat", title: qsTr("Chat") },
                { key: "boardCheckpoints", title: qsTr("Checkpoints") }
            )
            for (let i = 0; i < 10; ++i) {
                list.push({ key: "boardPersonal" + i, title: qsTr("Personal checkpoint %1").arg(i) })
                list.push({ key: "boardShared" + i, title: qsTr("Shared checkpoint %1").arg(i) })
            }
        }
        return list
    }

    Component.onCompleted: {
        draft = Object.assign({}, directory.hotkeys)
        check = directory.hotkeyStatuses
    }
    Connections {
        target: panel.directory
        function onShortcutChanged() {
            if (panel.edited || panel.recording) return
            panel.draft = Object.assign({}, panel.directory.hotkeys)
            panel.check = panel.directory.hotkeyStatuses
        }
    }
    onVisibleChanged: if (!visible) recording = ""
    onHardChanged: {
        recording = ""
        if (hard && !edited) draft = Object.assign({}, directory.hotkeys)
    }
    onRecordingChanged: {
        pendingKey = 0
        pendingModifier = ""
    }

    function apply(next: var) {
        recording = ""
        rejected = ""
        edited = true
        draft = next
        check = directory.previewHotkeys(next)
    }

    function change(action: string, keys: var) {
        const next = Object.assign({}, draft)
        next[action] = keys
        apply(next)
    }

    function appendPreset(preset: var) {
        const next = Object.assign({}, draft)
        const used = []
        for (const action of actions) {
            for (const key of (next[action.key] || [])) used.push(key)
        }
        for (const action of actions) {
            const id = action.key
            if ((next[id] || []).length || !preset[id]) continue
            next[id] = preset[id].filter(key => !used.includes(key))
            for (const key of next[id]) used.push(key)
        }
        apply(next)
    }

    function save(): bool {
        recording = ""
        if (!edited || directory.saveHotkeys(draft)) return true
        check = directory.hotkeyStatuses
        return false
    }

    function record(sequence: string) {
        const action = recording
        if (!action) return
        const keys = Array.from(draft[action] || [])
        if (!sequence.length) rejected = action
        else if (!keys.includes(sequence)) {
            keys.push(sequence)
            change(action, keys)
        }
        recording = ""
    }

    Item {
        id: capture
        Layout.preferredHeight: 0
        Keys.onShortcutOverride: event => { if (panel.recording) event.accepted = true }
        Keys.onPressed: event => {
            if (!panel.recording) return
            event.accepted = true
            if (event.isAutoRepeat) return
            const seq = panel.directory.formatKeyCombination(event.key, event.modifiers, event.nativeScanCode)
            if ([Qt.Key_Control, Qt.Key_Shift, Qt.Key_Alt, Qt.Key_Meta, Qt.Key_AltGr, Qt.Key_Super_L, Qt.Key_Super_R].includes(event.key)) {
                panel.pendingKey = event.key
                panel.pendingModifier = seq
                return
            }
            panel.record(seq)
        }
        Keys.onReleased: event => {
            if (!panel.recording || event.isAutoRepeat || event.key !== panel.pendingKey) return
            event.accepted = true
            panel.record(panel.pendingModifier)
        }
        onActiveFocusChanged: if (!activeFocus) panel.recording = ""
    }

    Label {
        Layout.fillWidth: true
        color: panel.colors.muted
        wrapMode: Text.Wrap
        text: qsTr("Mouse buttons, left and right modifiers and special keys work in this window. Other call shortcuts also work in the background. Click a shortcut to remove it.")
    }
    Flow {
        Layout.fillWidth: true
        Layout.preferredHeight: implicitHeight
        spacing: 6
        WebButton {
            objectName: "resetHotkeysButton"
            colors: panel.colors
            text: qsTr("Clear all")
            onClicked: panel.apply({})
        }
        WebButton {
            visible: Object.keys(panel.directory.previousHotkeys).length > 0
            colors: panel.colors
            text: qsTr("Restore previous shortcuts")
            onClicked: panel.appendPreset(panel.directory.previousHotkeys)
        }
    }
    Label {
        visible: panel.check.valid === false
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        color: panel.colors.danger
        text: qsTr("Resolve shortcut conflicts before saving.")
    }
    Repeater {
        model: panel.actions
        delegate: ColumnLayout {
            id: row
            required property var modelData
            readonly property string action: modelData.key
            readonly property bool recording: panel.recording === action
            readonly property var keys: panel.draft[action] || []
            readonly property var problem: panel.check[action] || ({})
            Layout.fillWidth: true
            spacing: 5
            Label {
                visible: row.action === "boardPen"
                Layout.topMargin: 8
                Layout.fillWidth: true
                color: panel.colors.foreground
                font.bold: true
                text: qsTr("Board shortcuts")
            }
            WebButton {
                visible: row.action === "boardPen"
                colors: panel.colors
                text: qsTr("Fill empty shortcuts from Web")
                onClicked: panel.appendPreset(panel.directory.hardHotkeyPreset())
            }
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 1
                color: Qt.alpha(panel.colors.foreground, 0.1)
            }
            RowLayout {
                Layout.fillWidth: true
                Label {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    wrapMode: Text.Wrap
                    text: row.modelData.title
                    color: panel.colors.foreground
                }
                WebButton {
                    objectName: "capture" + row.action.replace(/^toggle/, "") + "HotkeyButton"
                    colors: panel.colors
                    highlighted: row.recording
                    horizontalInset: 10
                    text: row.recording ? qsTr("Press a key or click here") : qsTr("Add shortcut")
                    Accessible.name: text + " · " + row.modelData.title
                    onClicked: {
                        panel.rejected = ""
                        panel.recording = row.recording ? "" : row.action
                        if (panel.recording) capture.forceActiveFocus()
                    }
                    MouseArea {
                        objectName: "captureMouse_" + row.action
                        anchors.fill: parent
                        visible: row.recording
                        acceptedButtons: Qt.AllButtons
                        onPressed: event => panel.record(panel.directory.formatMouseButton(event.button, event.modifiers))
                    }
                }
            }
            WebButton {
                visible: row.recording
                colors: panel.colors
                buttonHeight: 30
                text: qsTr("Cancel")
                onClicked: panel.recording = ""
            }
            Flow {
                Layout.fillWidth: true
                Layout.preferredHeight: implicitHeight
                visible: row.keys.length > 0
                spacing: 5
                Repeater {
                    model: row.keys
                    delegate: WebButton {
                        required property string modelData
                        required property int index
                        colors: panel.colors
                        horizontalInset: 10
                        buttonHeight: 30
                        text: modelData + "  ×"
                        tooltip: qsTr("Remove %1").arg(modelData)
                        Accessible.name: tooltip
                        onClicked: panel.change(row.action, row.keys.filter((_, n) => n !== index))
                    }
                }
            }
            Label {
                objectName: "hotkeyStatus_" + row.action
                Layout.fillWidth: true
                visible: text.length > 0
                color: row.recording ? panel.colors.muted : panel.colors.danger
                wrapMode: Text.Wrap
                text: row.recording ? qsTr("Release a modifier by itself to bind it. Click here with a mouse button, or press a key.")
                    : row.problem.duplicate ? qsTr("Conflicts with another VideoVibe action.")
                    : row.problem.osBlocked ? qsTr("Already used by another application in Windows.")
                    : row.problem.invalid || panel.rejected === row.action ? qsTr("Unsupported shortcut.")
                    : ""
            }
        }
    }
}
