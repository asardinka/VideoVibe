pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import VideoVibeClient

Item {
    id: stage
    required property LobbyDirectory directory
    required property var colors
    property bool compact: false
    property bool resizing: false
    property string focusKey: ""
    property int stripWidth: 260
    property var manualOrder: []
    readonly property int gap: 8
    clip: true
    readonly property var peers: [{ id: "self", local: true, name: directory.nickname,
        microphone: directory.microphone, deafened: directory.deafened, camera: directory.camera, screen: directory.sharing }]
        .concat(directory.participants)
    readonly property var rawTiles: {
        const result = []
        for (let i = 0; i < peers.length; ++i) {
            const peer = peers[i]
            result.push({ key: peer.id + ":user", peer: peer, kind: "user", board: null })
            if (peer.screen && !(peer.local ? directory.selfScreenHidden : directory.screenHidden[peer.id])) {
                result.push({ key: peer.id + ":screen", peer: peer, kind: "screen", board: null })
            }
            if (i === 0) {
                for (const b of directory.workspace.activeBoards) {
                    result.push({
                        key: "board:" + b.id,
                        kind: "board",
                        board: b,
                        peer: { id: b.id, local: false, name: b.name, microphone: false, deafened: false, camera: false, screen: false, away: false }
                    })
                }
            }
        }
        return result
    }
    readonly property var tiles: {
        if (directory.tilePlacement !== "manual" || manualOrder.length === 0) return rawTiles
        const byKey = {}
        for (const t of rawTiles) byKey[t.key] = t
        const ordered = []
        const seen = {}
        for (const k of manualOrder) {
            if (byKey[k]) {
                ordered.push(byKey[k])
                seen[k] = true
            }
        }
        for (const t of rawTiles) {
            if (!seen[t.key]) ordered.push(t)
        }
        return ordered
    }
    onTilesChanged: {
        if (focusKey.length > 0 && !tiles.some(tile => tile.key === focusKey)) focusKey = ""
    }
    readonly property var focused: tiles.find(tile => tile.key === focusKey)
    readonly property var shown: focused ? tiles.filter(tile => tile.key !== focusKey) : tiles
    readonly property int spotlightWidth: Math.max(100, Math.min(stripWidth, Math.floor((width - 14) / 2)))
    readonly property var placement: {
        const small = plan(shown.length, width, height, false)
        const allowFeatured = directory.gridMode !== "equal"
        const feature = allowFeatured && shown.length > 1 && small.cols >= 2 && small.rows >= 2
            ? (shown.find(tile => tile.kind === "screen") ?? shown.find(tile => tile.kind === "board"))
            : undefined
        const layout = feature ? plan(shown.length, width, height, true) : small
        const result = {}
        const cellWidth = Math.max(1, (width - (layout.cols - 1) * gap) / layout.cols)
        const cellHeight = Math.max(1, (height - (layout.rows - 1) * gap) / layout.rows)
        let next = 0
        for (const tile of shown) {
            if (feature && tile.key === feature.key) {
                result[tile.key] = Qt.rect(0, 0, cellWidth * 2 + gap, cellHeight * 2 + gap)
                continue
            }
            if (feature) {
                while (next < layout.cols * 2 && next % layout.cols < 2) next++
            }
            const column = next % layout.cols
            const row = Math.floor(next / layout.cols)
            result[tile.key] = Qt.rect(column * (cellWidth + gap), row * (cellHeight + gap), cellWidth, cellHeight)
            next++
        }
        return result
    }

    // Same aspect-ratio search and tie-break as the browser layout.
    function plan(count: int, w: real, h: real, featured: bool): var {
        const cells = Math.max(1, count) + (featured ? 3 : 0)
        let winner = { cols: 1, rows: cells }
        let bestArea = -1
        for (let columns = featured ? 2 : 1; columns <= cells; ++columns) {
            const rows = Math.ceil(cells / columns)
            const tileWidth = Math.min(w / columns, h / rows * (16 / 9))
            const area = tileWidth * tileWidth * (9 / 16)
            if (area >= bestArea) {
                bestArea = area
                winner = { cols: columns, rows: rows }
            }
        }
        return winner
    }

    function focusTile(key: string) { focusKey = focusKey === key ? "" : key }

    function moveTile(key: string, delta: int) {
        const keys = tiles.map(t => t.key)
        const idx = keys.indexOf(key)
        if (idx < 0) return
        const target = Math.max(0, Math.min(keys.length - 1, idx + delta))
        if (target === idx) return
        const swapped = keys.slice()
        const tmp = swapped[idx]
        swapped[idx] = swapped[target]
        swapped[target] = tmp
        manualOrder = swapped
    }

    visible: !directory.workspace.boardId.length
    Connections {
        target: stage.directory
        function onCallChanged() {
            if (stage.directory.callState === LobbyDirectory.NoCall) {
                stage.focusKey = ""
                stage.manualOrder = []
            }
        }
    }

    component TileArrival: NumberAnimation {
        property: "opacity"
        from: 0.4; to: 1; duration: 110; easing.type: Easing.OutCubic
    }
    component TileReflow: Transition {
        enabled: !stage.directory.reduceMotion
        NumberAnimation { properties: "x,y"; duration: 125; easing.type: Easing.OutCubic }
    }

    component ParticipantView: CallTile {
        id: view
        required property var entry
        directory: stage.directory
        colors: stage.colors
        compact: stage.compact
        participant: entry.peer
        kind: entry.kind
        boardInfo: entry.board
        focusedTile: stage.focusKey === entry.key
        manualSwapAvailable: stage.directory.tilePlacement === "manual" && stage.tiles.length > 1
        viewerAvailable: !board && inlineVideo && (kind === "screen" || stage.directory.canViewCameras)
        onTileActivated: {
            if (kind === "board" && entry.board) stage.directory.workspace.openBoard(entry.board.id, "")
            else stage.focusTile(entry.key)
        }
        onBoardFocusRequested: stage.focusTile(entry.key)
        onMoveTileRequested: delta => stage.moveTile(entry.key, delta)
        onViewerRequested: {
            if (kind === "screen") stage.directory.showScreen(participant.id)
            else stage.directory.showCamera(participant.id)
        }
    }

    Repeater {
        model: KeyedRows {
            id: desktopRows
            entries: stage.focused || stage.compact ? [] : stage.shown
        }
        delegate: ParticipantView {
            id: desktopTile
            required property string rowKey
            objectName: "desktopTile:" + rowKey
            property rect cell: stage.placement[rowKey] ?? Qt.rect(0, 0, 1, 1)
            entry: desktopRows.byKey[rowKey] ?? ({key: rowKey, kind: "user", peer: {}})
            Behavior on cell {
                enabled: !stage.resizing && !stage.directory.reduceMotion && stage.visible
                PropertyAnimation { duration: 120; easing.type: Easing.OutCubic }
            }
            TileArrival {
                target: desktopTile
                Component.onCompleted: if (!stage.directory.reduceMotion && stage.visible) start()
            }
            x: cell.x
            y: cell.y
            width: cell.width
            height: cell.height
        }
    }

    GridView {
        id: compactGrid
        anchors.fill: parent
        visible: stage.compact && !stage.focused
        readonly property int columns: count <= 1 ? 1 : count <= 4 ? 2 : count <= 9 ? 3 : 4
        cellWidth: Math.floor(width / columns)
        cellHeight: cellWidth
        model: KeyedRows { id: compactRows; entries: compactGrid.visible ? stage.shown : [] }
        displaced: TileReflow {}
        anchors.rightMargin: -stage.gap
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        delegate: ParticipantView {
            id: compactTile
            TileArrival { id: arrive; target: compactTile }
            GridView.onAdd: if (!stage.directory.reduceMotion) arrive.start()
            required property string rowKey
            entry: compactRows.byKey[rowKey] ?? ({key: rowKey, kind: "user", peer: {}})
            width: Math.max(0, compactGrid.cellWidth - stage.gap)
            height: width
        }
    }

    Loader {
        id: focusLoader
        active: !!stage.focused
        anchors.left: parent.left
        anchors.right: stripDivider.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        sourceComponent: ParticipantView { entry: stage.focused }
    }
    Item {
        id: stripDivider
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.right: strip.left
        visible: strip.visible
        width: visible ? 14 : 0
        Rectangle {
            anchors.centerIn: parent
            width: 3
            height: Math.min(44, parent.height * 0.6)
            radius: 2
            color: stripHover.hovered || stripDrag.active ? stage.colors.accent : stage.colors.outline
        }
        HoverHandler { id: stripHover; cursorShape: Qt.SizeHorCursor }
        DragHandler {
            id: stripDrag
            target: null
            yAxis.enabled: false
            onActiveTranslationChanged: {
                if (active) stage.stripWidth = Math.round(Math.max(100, Math.min(stage.width / 2, stage.width - centroid.scenePosition.x + stage.mapToItem(null, 0, 0).x)))
            }
        }
    }
    ListView {
        id: strip
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        visible: !!stage.focused && stage.shown.length > 0
        width: visible ? stage.spotlightWidth : 0
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        spacing: 10
        model: KeyedRows { id: stripRows; entries: strip.visible ? stage.shown : [] }
        displaced: TileReflow {}
        delegate: ParticipantView {
            id: stripTile
            TileArrival { id: arrive; target: stripTile }
            ListView.onAdd: if (!stage.directory.reduceMotion) arrive.start()
            required property string rowKey
            entry: stripRows.byKey[rowKey] ?? ({key: rowKey, kind: "user", peer: {}})
            width: strip.width
            height: width * 9 / 16
        }
        ScrollBar.vertical: ScrollBar {}
    }
}
