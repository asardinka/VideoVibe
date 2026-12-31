pragma ComponentBehavior: Bound
import QtQuick

// Only fade the incoming pane. The former one stops accepting input immediately.
NumberAnimation {
    required property var selection
    required property bool reduceMotion
    property bool ready: false
    property: "opacity"
    from: 0.72
    to: 1
    duration: 105
    easing.type: Easing.OutCubic
    Component.onCompleted: ready = true
    onSelectionChanged: {
        if (!ready || !target) return
        if (!reduceMotion && target.visible) restart()
        else if (running) complete()
    }
    onReduceMotionChanged: if (reduceMotion && running) complete()
}
