import QtQuick

// Windows reports both axes separately, sometimes several times before a
// frame. Keep the native frame live and commit one complete client size.
FrameAnimation {
    required property size requested
    required property bool coalesce
    property size current: Qt.size(0, 0)
    property bool initialized: false

    Component.onCompleted: {
        current = requested
        initialized = true
    }
    onRequestedChanged: {
        if (!initialized) return
        if (!coalesce) current = requested
        else if (!running) start()
    }
    onCoalesceChanged: {
        if (!coalesce) {
            stop()
            current = requested
        }
    }
    onTriggered: {
        // Stay active through the layout pass so that tile arrival/reflow
        // animations never chase a moving edge. Stop on the first idle frame.
        if (current === requested) stop()
        else current = requested
    }
}
