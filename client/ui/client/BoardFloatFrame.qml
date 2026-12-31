pragma ComponentBehavior: Bound
import QtQuick

FocusScope {
    id: frame
    required property rect initialRect
    required property size minimumSize
    property real topLimit: 8
    property real aspectRatio: 0
    property Item dragSurface: body
    property list<Item> controls
    property rect wantedRect: initialRect
    property alias content: body.data
    readonly property rect fittedRect: fit(wantedRect)
    signal activated()

    x: fittedRect.x
    y: fittedRect.y
    width: fittedRect.width
    height: fittedRect.height
    onActiveFocusChanged: if (activeFocus) activated()

    Keys.onPressed: event => {
        if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return
        const dx = event.key === Qt.Key_Left ? -10 : event.key === Qt.Key_Right ? 10 : 0
        const dy = event.key === Qt.Key_Up ? -10 : event.key === Qt.Key_Down ? 10 : 0
        if (!dx && !dy) return
        const rect = fittedRect
        wantedRect = event.modifiers & Qt.ShiftModifier ? resize(rect, dx ? "e" : "s", dx, dy)
            : fit(Qt.rect(rect.x + dx, rect.y + dy, rect.width, rect.height))
        event.accepted = true
    }

    function clamp(value: real, lo: real, hi: real): real {
        return Math.max(lo, Math.min(hi, value))
    }

    function fit(rect: rect): rect {
        if (!parent || parent.width < 1 || parent.height <= topLimit) return Qt.rect(0, 0, 0, 0)
        const innerWidth = Math.max(1, parent.width - 16)
        const innerHeight = Math.max(1, parent.height - topLimit - 8)
        const maxWidth = aspectRatio > 0 ? Math.min(innerWidth, innerHeight * aspectRatio) : innerWidth
        const w = clamp(rect.width, Math.min(minimumSize.width, maxWidth), maxWidth)
        const h = aspectRatio > 0 ? w / aspectRatio : clamp(rect.height, Math.min(minimumSize.height, innerHeight), innerHeight)
        return Qt.rect(clamp(rect.x, 8, parent.width - w - 8), clamp(rect.y, topLimit, parent.height - h - 8), w, h)
    }

    function resize(from: rect, edges: string, dx: real, dy: real): rect {
        const west = edges.includes("w"), east = edges.includes("e")
        const north = edges.includes("n"), south = edges.includes("s")
        if (aspectRatio > 0) {
            // Anchor the opposite edge and preserve the video's aspect ratio.
            const horizontal = west ? -dx : east ? dx : 0
            const vertical = north ? -dy : south ? dy : 0
            // Project a corner drag onto the video's diagonal, as in Web.
            // Switching between the dominant axes jumps on opposing deltas.
            const change = (west || east) && (north || south)
                ? (horizontal * aspectRatio + vertical) * aspectRatio / (aspectRatio * aspectRatio + 1)
                : horizontal + vertical * aspectRatio
            const right = from.x + from.width, bottom = from.y + from.height
            const maxW = west ? right - 8 : parent.width - 8 - from.x
            const maxH = north ? bottom - topLimit : parent.height - 8 - from.y
            const limit = Math.min(maxW, maxH * aspectRatio)
            const width = clamp(from.width + change, Math.min(minimumSize.width, limit), limit)
            const height = width / aspectRatio
            return Qt.rect(west ? right - width : from.x, north ? bottom - height : from.y, width, height)
        }
        const minW = Math.min(minimumSize.width, parent.width - 16)
        const minH = Math.min(minimumSize.height, parent.height - topLimit - 8)
        const left = west ? clamp(from.x + dx, 8, from.x + from.width - minW) : from.x
        const top = north ? clamp(from.y + dy, topLimit, from.y + from.height - minH) : from.y
        const right = east ? clamp(from.x + from.width + dx, left + minW, parent.width - 8) : from.x + from.width
        const bottom = south ? clamp(from.y + from.height + dy, top + minH, parent.height - 8) : from.y + from.height
        return Qt.rect(left, top, right - left, bottom - top)
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onPressed: frame.activated()
        onWheel: wheel => { wheel.accepted = true }
    }
    Item { id: body; anchors.fill: parent }

    // One gesture owns the frame until release. In particular a resize that
    // crosses the video or the chat header must never become a move.
    readonly property int edgeSize: Qt.platform.os === "android" ? 9 : 5
    readonly property int cornerSize: Qt.platform.os === "android" ? 18 : 14

    function edgesAt(p: point): string {
        const h = Math.min(cornerSize, height / 2)
        const w = Math.min(cornerSize, width / 2)
        const vertical = p.y < h ? "n" : p.y >= height - h ? "s" : ""
        const horizontal = p.x < w ? "w" : p.x >= width - w ? "e" : ""
        if (vertical && horizontal) return vertical + horizontal
        if (p.y < edgeSize || p.y >= height - edgeSize) return vertical
        if (p.x < edgeSize || p.x >= width - edgeSize) return horizontal
        return ""
    }

    function cursorFor(edges: string): int {
        if (edges === "ne" || edges === "sw") return Qt.SizeBDiagCursor
        if (edges === "nw" || edges === "se") return Qt.SizeFDiagCursor
        if (edges === "e" || edges === "w") return Qt.SizeHorCursor
        if (edges === "n" || edges === "s") return Qt.SizeVerCursor
        return Qt.SizeAllCursor
    }

    Item {
        anchors.fill: parent
        containmentMask: QtObject {
            function contains(p: point): bool {
                if (p.x < 0 || p.y < 0 || p.x >= frame.width || p.y >= frame.height) return false
                for (const control of frame.controls) {
                    if (control && control.visible && control.enabled && control.opacity > 0
                        && control.contains(control.mapFromItem(frame, p.x, p.y))) return false
                }
                if (frame.edgesAt(p)) return true
                const surface = frame.dragSurface
                return !!surface && surface.contains(surface.mapFromItem(frame, p.x, p.y))
            }
        }
        HoverHandler {
            cursorShape: frame.cursorFor(frame.edgesAt(point.position))
        }
        DragHandler {
            target: null
            cursorShape: frame.cursorFor(edges)
            property string edges
            property point origin
            property rect startRect

            function updateRect() {
                const here = frame.parent.mapFromItem(null, centroid.scenePosition.x, centroid.scenePosition.y)
                const dx = here.x - origin.x, dy = here.y - origin.y
                frame.wantedRect = edges ? frame.resize(startRect, edges, dx, dy)
                    : frame.fit(Qt.rect(startRect.x + dx, startRect.y + dy, startRect.width, startRect.height))
            }
            onActiveChanged: {
                if (!active) return
                const press = centroid.scenePressPosition
                origin = frame.parent.mapFromItem(null, press.x, press.y)
                startRect = frame.fittedRect
                edges = frame.edgesAt(frame.mapFromItem(null, press.x, press.y))
                frame.activated()
                updateRect()
            }
            onActiveTranslationChanged: if (active) updateRect()
        }
    }
}
