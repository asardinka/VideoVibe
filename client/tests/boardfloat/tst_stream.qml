// Exercise real pointer delivery. Testing resize() alone misses a competing drag.
import QtQuick
import QtTest
import "../../ui/client"

Item {
    id: scene
    width: 900
    height: 620

    BoardFloatFrame {
        id: frame
        initialRect: Qt.rect(212, 150, 320, 180)
        minimumSize: Qt.size(160, 90)
        aspectRatio: 16 / 9
        content: [
            Rectangle {
                anchors.fill: parent
                color: "black"
                TapHandler {}
            }
        ]
    }
    TestCase {
        name: "BoardStreamFrame"
        when: windowShown

        function init() {
            frame.wantedRect = frame.initialRect
            compare(frame.fittedRect, frame.initialRect)
        }
        function test_resize_data() {
            return ["se","s","e","w","n","ne","nw","sw"].map(edge => ({tag: edge, edge: edge}))
        }
        function test_resize(row) {
            const edge = row.edge, start = frame.initialRect
            const left = edge.includes("w"), right = edge.includes("e")
            const top = edge.includes("n"), bottom = edge.includes("s")
            const x = start.x + (left ? 2 : right ? start.width - 2 : start.width / 2)
            const y = start.y + (top ? 2 : bottom ? start.height - 2 : start.height / 2)
            const dx = left ? -80 : right ? 80 : 0
            const dy = top ? -45 : bottom ? 45 : 0
            mousePress(scene, x, y)
            for (let i=1; i<=5; ++i) mouseMove(scene, x + dx*i/5, y + dy*i/5, 5, Qt.LeftButton)
            mouseRelease(scene, x+dx, y+dy)
            const after = frame.fittedRect
            fuzzyCompare(after.x + (left ? after.width : 0), start.x + (left ? start.width : 0), 0.1, "stationary x")
            fuzzyCompare(after.y + (top ? after.height : 0), start.y + (top ? start.height : 0), 0.1, "stationary y")
            fuzzyCompare(after.width, start.width + 80, 0.1, "follows pointer")
            fuzzyCompare(after.height, start.height + 45, 0.1)
        }

        function test_touchResize() {
            const finger = touchEvent(scene)
            finger.press(0, scene, 530, 328).commit()
            for (let i=1; i<=5; ++i) finger.move(0, scene, 530 - i*16, 328 - i*9).commit()
            finger.release(0, scene, 450, 283).commit()
            tryCompare(frame, "fittedRect", Qt.rect(212,150,240,135))
        }

        function test_diagonalContinuity() {
            mousePress(scene, 530, 328)
            mouseMove(scene, 570, 305, 5, Qt.LeftButton)
            const w = frame.width
            mouseMove(scene, 570, 306, 5, Qt.LeftButton)
            mouseRelease(scene, 570, 306)
            verify(frame.width > w && frame.width - w < 1)
            compare(frame.x, 212)
            compare(frame.y, 150)
        }

        function test_clampAndReverse() {
            mousePress(scene, 530, 328)
            mouseMove(scene, 505, 310, 5, Qt.LeftButton)
            mouseMove(scene, 220, 165, 5, Qt.LeftButton)
            compare(frame.fittedRect, Qt.rect(212,150,160,90))
            mouseMove(scene, 610, 373, 5, Qt.LeftButton)
            mouseRelease(scene, 610, 373)
            compare(frame.fittedRect, Qt.rect(212,150,400,225))
        }

        function test_move() {
            mousePress(scene, 300, 240)
            for (let i=1; i<=5; ++i) mouseMove(scene, 300 + 16*i, 240 + 8*i, 5, Qt.LeftButton)
            mouseRelease(scene, 380, 280)
            compare(frame.fittedRect, Qt.rect(292, 190, 320, 180))
        }
    }
}
