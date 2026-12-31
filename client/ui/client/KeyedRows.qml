pragma ComponentBehavior: Bound
import QtQuick

// A JS array used directly as a view model resets every delegate even when only
// one microphone changes. Keep the keys stable and publish fresh data separately.
ListModel {
    id: rows
    required property var entries
    property string keyField: "key"
    property var byKey: ({})
    property bool initialized: false

    function sync() {
        const next = Object.create(null)
        const keys = []
        for (const entry of entries) {
            const key = String(entry[keyField])
            if (next[key] !== undefined) continue
            keys.push(key)
            next[key] = entry
        }
        for (let i = count - 1; i >= 0; --i) {
            if (next[get(i).rowKey] === undefined) {
                remove(i)
            }
        }
        byKey = next
        for (let i = 0; i < keys.length; ++i) {
            if (i < count && get(i).rowKey === keys[i]) continue
            let j = i + 1
            while (j < count && get(j).rowKey !== keys[i]) ++j
            if (j < count) move(j, i, 1)
            else insert(i, {rowKey: keys[i]})
        }
    }

    onEntriesChanged: if (initialized) sync()
    Component.onCompleted: {
        sync()
        initialized = true
    }
}
