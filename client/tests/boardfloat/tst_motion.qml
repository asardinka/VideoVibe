import QtQuick
import QtTest
import "../../ui/client"

Item {
    width: 430
    height: 320
    id: scene
    property int section: 0
    property bool reduce: false

    Rectangle {
        id: pane
        width: 200
        height: 100
        PaneFade {
            id: fade
            target: pane
            selection: scene.section
            reduceMotion: scene.reduce
        }
    }
    KeyedRows {
        id: rows
        entries: [{key:"a", name:"A"},{key:"b", name:"B"}]
    }
    Repeater {
        id: roster
        model: rows
        delegate: Item {
            required property string rowKey
            readonly property string name: rows.byKey[rowKey]?.name ?? ""
        }
    }
    TestCase {
        name: "ClientMotion"
        when: windowShown
        function test_fade() {
            compare(pane.opacity, 1)
            scene.section++
            verify(fade.running)
            verify(pane.opacity < 1)
            scene.section++
            tryCompare(pane, "opacity", 1)
            scene.section++
            scene.reduce = true
            verify(!fade.running)
            compare(pane.opacity, 1)
            scene.section++
            verify(!fade.running)
            compare(pane.opacity, 1)
        }
        function test_members() {
            compare(roster.count, 2)
            const a = roster.itemAt(0), b = roster.itemAt(1)
            rows.entries = [{key:"a",name:"Ada"},{key:"b",name:"B"}]
            compare(roster.itemAt(0), a)
            compare(a.name, "Ada")
            rows.entries = [{key:"b",name:"B"},{key:"c",name:"C"},{key:"a",name:"Ada"}]
            compare(roster.count, 3)
            compare(roster.itemAt(0), b)
            compare(roster.itemAt(2), a)
            rows.entries = [{key:"c",name:"C"},{key:"b",name:"B"}]
            compare(roster.count, 2)
            compare(roster.itemAt(1), b)
            rows.entries = []
            compare(roster.count, 0)
            compare(Object.keys(rows.byKey).length, 0)
        }
    }
}
