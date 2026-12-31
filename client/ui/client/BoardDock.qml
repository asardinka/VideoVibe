pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import VideoVibeClient

Control {
    id: dock
    required property BoardCanvas canvas
    required property var workspace
    required property var colors
    property bool compact: false
    property bool vertical: false
    property bool folded: false
    property point offset: Qt.point(0, 0)
    property color penColor: "#1f2937"
    property color markerColor: "#facc15"
    property real penWidth: 3
    property real markerWidth: 8
    property int editingSwatch: -1
    property bool editingMarker: false
    signal saveRequested()
    signal imageRequested()
    signal sharedUndoRequested()
    signal colorRequested(color selected)
    signal stylePersisted()

    readonly property bool marker: canvas.tool === "highlight"
    // One row for frequent pen tools. Extra controls wrap on narrower devices.
    readonly property bool phone: compact && !vertical
    readonly property bool strip: phone && parent.width >= 350
    readonly property bool narrow: !strip && parent.width < 741
    property bool paletteOpen: false
    readonly property bool stacked: vertical || narrow
    readonly property bool selecting: canvas.tool === "select"
    onSelectingChanged: if (selecting) paletteOpen = false
    readonly property int topGap: compact && vertical ? 58 : 8
    readonly property int bottomGap: compact ? 8 : 74
    readonly property int controlSize: !compact ? 34 : vertical ? 38
        : Math.max(30, Math.min(40, Math.floor((parent.width - (strip ? 80 : 42)) / (strip ? 9 : 6))))
    readonly property int swatchSize: compact ? Math.min(32, controlSize) : 26
    readonly property color ink: "#1f2937"
    readonly property color paper: "#fcfdff"
    readonly property color line: "#cbd4df"
    readonly property color accent: Qt.tint("#14253f", Qt.alpha(colors.accent, 0.55))
    readonly property color group: Qt.tint(paper, Qt.alpha(accent, 0.06))
    readonly property color active: Qt.tint(paper, Qt.alpha(accent, 0.14))
    readonly property real clampedWidth: Math.max(0.1, Math.min(10, Math.round(canvas.penWidth * 10) / 10))
    readonly property real actualPx: clampedWidth * canvas.zoom
    readonly property real displayPx: Math.round(actualPx * 100) / 100
    readonly property int targetThumb: compact ? 17 : 14
    readonly property real targetSample: Math.max(1.5, Math.min(28, actualPx))
    readonly property color sampleColor: marker ? Qt.rgba(canvas.penColor.r, canvas.penColor.g, canvas.penColor.b, 80 / 255) : canvas.penColor
    property var pens: ["#1f2937", "#dc2626", "#eab308", "#16a34a", "#2563eb"]
    property var markers: ["#facc15", "#fb923c", "#f472b6", "#c084fc", "#38bdf8"]

    padding: folded || compact ? 4 : 5
    implicitWidth: toolsLayout.implicitWidth + leftPadding + rightPadding
    implicitHeight: toolsLayout.implicitHeight + topPadding + bottomPadding
    width: Math.min(implicitWidth, parent.width - 16)
    height: Math.min(implicitHeight, Math.max(50, parent.height - topGap - bottomGap))
    readonly property real originX: vertical ? 8 : (parent.width - width) / 2
    readonly property real originY: vertical ? (parent.height - height + topGap - bottomGap) / 2
                                            : parent.height - height - (compact ? 8 : 80)
    x: Math.round(Math.max(8, Math.min(parent.width - width - 8, originX + offset.x)))
    y: Math.round(Math.max(topGap, Math.min(parent.height - height - bottomGap, originY + offset.y)))

    function selectTool(tool: string) {
        canvas.tool = tool
        canvas.penColor = marker ? markerColor : penColor
        canvas.penWidth = marker ? markerWidth : penWidth
    }
    function setColor(color: color) {
        if (marker) markerColor = color
        else penColor = color
        canvas.penColor = color
        stylePersisted()
    }
    function editColor(index: int) {
        editingSwatch = index
        editingMarker = marker
        colorRequested(index < 0 ? canvas.penColor : (marker ? markers : pens)[index])
    }
    function changeSwatch(color: color) {
        if (editingSwatch >= 0) {
            const palette = (editingMarker ? markers : pens).slice()
            palette[editingSwatch] = color.toString()
            if (editingMarker) markers = palette
            else pens = palette
        }
        editingSwatch = -1
        setColor(color)
    }
    function setWidth(value: real) {
        const clamped = Math.max(0.1, Math.min(10, Math.round(value * 10) / 10))
        if (clamped === clampedWidth) return
        if (marker) markerWidth = clamped
        else penWidth = clamped
        canvas.penWidth = clamped
        widthDirty = true
        // Keyboard and wheel moves need not send a pressed transition.
        if (!strokeSize.pressed) flushWidth()
    }
    property bool widthDirty: false
    function flushWidth() {
        if (!widthDirty) return
        widthDirty = false
        stylePersisted()
    }
    onVisibleChanged: if (!visible) flushWidth()

    background: Rectangle {
        width: dock.width
        height: dock.height
        radius: dock.folded ? 13 : 15
        color: dock.paper
        border.color: dock.line
        layer.enabled: GraphicsInfo.api !== GraphicsInfo.Software
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "#2407111c"
            shadowBlur: 0.6
            shadowVerticalOffset: 3
        }
    }

    component Tool: Button {
        id: tool
        required property string glyph
        property bool selected: false
        hoverEnabled: true
        property real pressScale: down ? 0.94 : 1
        Behavior on pressScale { NumberAnimation { duration: tool.down ? 55 : 120; easing.type: Easing.OutCubic } }
        implicitWidth: dock.controlSize
        implicitHeight: dock.controlSize
        padding: 0
        opacity: enabled ? 1 : 0.46
        Accessible.name: text
        ToolTip.text: text
        ToolTip.delay: visualFocus ? 0 : 450
        ToolTip.visible: !down && (hovered || visualFocus)
        contentItem: Item {
            scale: tool.pressScale
            WebIcon { anchors.centerIn: parent; name: tool.glyph; width: 18; height: 18; ink: tool.selected ? dock.accent : dock.ink }
        }
        background: Rectangle {
            radius: 9
            scale: tool.pressScale
            color: tool.down ? Qt.tint(dock.paper, Qt.alpha(dock.accent, 0.22))
                 : tool.selected ? dock.active : tool.hovered ? Qt.tint(dock.paper, Qt.alpha(dock.accent, 0.1)) : "transparent"
            Behavior on color { ColorAnimation { duration: 110 } }
            border.width: tool.visualFocus ? 2 : 0
            border.color: dock.accent
        }
    }

    component ViewTools: GridLayout {
        columns: dock.vertical ? 1 : 3
        columnSpacing: 2
        rowSpacing: 2
        Tool { objectName: "boardGrid"; text: qsTr("Grid"); glyph: "grid"; selected: dock.canvas.grid; onClicked: { dock.canvas.grid = !dock.canvas.grid; dock.stylePersisted() } }
        Tool { objectName: "boardFit"; text: qsTr("Fit"); glyph: "fullscreen"; onClicked: dock.canvas.fit() }
        Tool { objectName: "boardPdf"; text: qsTr("PDF"); glyph: "download"; onClicked: dock.saveRequested() }
    }

    component ToolGroup: Control {
        padding: 2
        background: Rectangle { radius: 11; color: dock.phone ? "transparent" : dock.group }
    }

    contentItem: GridLayout {
        id: toolsLayout
        clip: true
        columns: dock.narrow || dock.vertical ? 1 : 2
        rowSpacing: 4
        columnSpacing: 5
        GridLayout {
            id: gripGroup
            Layout.alignment: Qt.AlignHCenter
            columns: dock.vertical && dock.parent.height >= 250 ? 1 : dock.phone ? 4 : 3
            columnSpacing: 3
            rowSpacing: 2
            // 2x3 dot-matrix drag grip matching boardToolbar.css (.board-panel-bar::before).
            Item {
                objectName: "boardMoveGrip"
                Layout.alignment: Qt.AlignCenter
                implicitWidth: dock.vertical ? dock.controlSize : (dock.compact ? 24 : 20)
                implicitHeight: dock.vertical ? (dock.compact ? 24 : 20) : dock.controlSize
                Accessible.name: qsTr("Move toolbar")
                visible: !dock.folded
                Grid {
                    anchors.centerIn: parent
                    columns: dock.vertical ? 3 : 2
                    spacing: 3
                    Repeater {
                        model: 6
                        Rectangle { width: 3; height: 3; radius: 1.5; color: "#697990" }
                    }
                }
                HoverHandler { cursorShape: Qt.SizeAllCursor }
                DragHandler {
                    id: grip
                    target: null
                    // Start at the clamped, visible position. Pending overshoot
                    // from an earlier drag must not swallow a new gesture.
                    property point grabPoint
                    onActiveChanged: if (active) {
                        grabPoint = dock.mapFromItem(null, centroid.scenePressPosition)
                        moveDock()
                    }
                    onActiveTranslationChanged: if (active) moveDock()
                    function moveDock() {
                        const p = dock.parent.mapFromItem(null, centroid.scenePosition)
                        dock.offset = Qt.point(p.x - grabPoint.x - dock.originX,
                                               p.y - grabPoint.y - dock.originY)
                    }
                }
            }
            // Distinguish the rotation button from the six-dot move handle.
            Button {
                id: turnButton
                objectName: "boardTurnButton"
                Layout.alignment: Qt.AlignCenter
                visible: !dock.folded
                implicitWidth: dock.controlSize
                implicitHeight: dock.controlSize
                padding: 0
                hoverEnabled: true
                text: qsTr("Rotate toolbar")
                Accessible.name: text
                Accessible.checkable: true
                Accessible.checked: dock.vertical
                ToolTip.text: text
                ToolTip.delay: visualFocus ? 0 : 450
                ToolTip.visible: !down && (hovered || visualFocus)
                onClicked: {
                    dock.vertical = !dock.vertical
                    dock.offset = Qt.point(0, 0)
                    dock.stylePersisted()
                }
                contentItem: Item {
                    WebIcon {
                        anchors.centerIn: parent
                        width: 17; height: 17
                        name: "turnToolbar"
                        ink: dock.ink
                        rotation: dock.vertical ? 90 : 0
                    }
                }
                background: Rectangle {
                    radius: 9
                    color: turnButton.hovered || turnButton.down ? dock.group : "transparent"
                    border.width: turnButton.visualFocus ? 2 : 0
                    border.color: dock.accent
                }
            }
            Tool {
                objectName: "boardPaletteToggle"
                visible: dock.phone && !dock.folded
                glyph: ""
                text: qsTr("Color")
                selected: dock.paletteOpen
                onClicked: dock.paletteOpen = !dock.paletteOpen
                Rectangle {
                    anchors.centerIn: parent
                    width: 18
                    height: width
                    radius: width / 2
                    border.width: 1
                    border.color: dock.line
                    color: dock.canvas.penColor
                }
            }
            Tool { text: dock.folded ? qsTr("Tools") : qsTr("Collapse tools"); glyph: dock.folded ? "pencil" : "collapse"; onClicked: dock.folded = !dock.folded }
        }
        ScrollView {
            id: scroll
            visible: !dock.folded
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.fillHeight: dock.vertical || dock.phone
            Layout.preferredWidth: groups.implicitWidth
            Layout.preferredHeight: groups.implicitHeight
            Layout.minimumHeight: 0
            Layout.maximumHeight: Math.max(0, dock.parent.height - dock.topGap - dock.bottomGap - dock.padding * 2 - (toolsLayout.columns === 1 ? gripGroup.implicitHeight + 4 : 0))
            clip: true
            contentWidth: dock.phone ? groups.implicitWidth : availableWidth
            contentHeight: groups.implicitHeight
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
            GridLayout {
                id: groups
                width: dock.phone ? implicitWidth : scroll.availableWidth
                columns: 3
                columnSpacing: 4
                rowSpacing: 4
                ToolGroup {
                    Layout.row: 0
                    Layout.column: 0
                    Layout.alignment: Qt.AlignHCenter
                    contentItem: GridLayout {
                        columns: dock.vertical ? 1 : 4
                        columnSpacing: 2
                        rowSpacing: 2
                        Repeater {
                            model: [
                                { key: "pen", title: qsTr("Pen"), glyph: "pencil" },
                                { key: "highlight", title: qsTr("Highlighter"), glyph: "highlighter" },
                                { key: "erase", title: qsTr("Eraser"), glyph: "eraser" },
                                { key: "select", title: qsTr("Select"), glyph: "lasso" }
                            ]
                            delegate: Tool {
                                required property var modelData
                                objectName: "boardTool:" + modelData.key
                                id: drawingTool
                                readonly property bool pen: modelData.key === "pen"
                                readonly property bool circle: pen && dock.canvas.tool === "circle"
                                property bool held: false
                                text: pen ? qsTr("Pen (hold or right-click for circle)") : modelData.title
                                glyph: circle ? "circle" : modelData.glyph
                                selected: circle || dock.canvas.tool === modelData.key
                                onPressed: held = false
                                onClicked: if (!held) dock.selectTool(modelData.key)
                                onPressAndHold: if (pen) {
                                    held = true
                                    dock.selectTool("circle")
                                }
                                TapHandler {
                                    enabled: drawingTool.pen
                                    acceptedButtons: Qt.RightButton
                                    onTapped: dock.selectTool("circle")
                                }
                            }
                        }
                    }
                }
                ToolGroup {
                    visible: !dock.phone || dock.paletteOpen || dock.selecting
                    Layout.row: dock.phone || dock.stacked ? 1 : 0
                    Layout.column: dock.phone || dock.stacked ? 0 : 1
                    Layout.columnSpan: dock.phone ? 2 : 1
                    Layout.alignment: Qt.AlignHCenter
                    contentItem: GridLayout {
                        columns: dock.vertical || dock.narrow || dock.phone ? 1 : 2
                        columnSpacing: 4
                        rowSpacing: 4
                        // The lasso uses the same space as the pen palette.
                        GridLayout {
                            visible: dock.selecting && (!dock.phone || !dock.paletteOpen)
                            Layout.alignment: Qt.AlignHCenter
                            columns: dock.vertical ? 1 : 5
                            columnSpacing: 2
                            rowSpacing: 2
                            Tool { text: qsTr("Copy"); glyph: "copy"; enabled: dock.canvas.selected; onClicked: dock.canvas.copySelection() }
                            Tool { text: qsTr("Cut"); glyph: "cut"; enabled: dock.canvas.selected; onClicked: dock.canvas.cutSelection() }
                            Tool { text: qsTr("Paste"); glyph: "paste"; onClicked: dock.canvas.pasteSelection() }
                            Tool { text: qsTr("Delete selection"); glyph: "trash"; enabled: dock.canvas.selected; onClicked: dock.canvas.eraseSelected() }
                            Tool { objectName: "boardImage"; text: qsTr("Image"); glyph: "image"; enabled: dock.workspace.uploadPercent < 0; onClicked: dock.imageRequested() }
                        }
                        GridLayout {
                            visible: !dock.selecting || (dock.phone && dock.paletteOpen)
                            Layout.alignment: Qt.AlignHCenter
                            columns: dock.vertical ? 1 : 5
                            columnSpacing: 4
                            rowSpacing: 4
                            Repeater {
                                model: dock.marker ? dock.markers : dock.pens
                                delegate: Button {
                                    id: swatch
                                    required property color modelData
                                    required property int index
                                    readonly property bool selectedSwatch: Qt.colorEqual(dock.canvas.penColor, swatch.modelData)
                                    implicitWidth: dock.swatchSize
                                    implicitHeight: implicitWidth
                                    padding: 0
                                    hoverEnabled: true
                                    text: modelData.toString()
                                    Accessible.name: qsTr("Color %1").arg(text)
                                    Accessible.checkable: true
                                    Accessible.checked: selectedSwatch
                                    ToolTip.text: qsTr("%1 (hold or right-click to edit)").arg(text)
                                    ToolTip.delay: 450
                                    ToolTip.visible: !down && (hovered || visualFocus)
                                    onClicked: dock.setColor(modelData)
                                    onPressAndHold: dock.editColor(index)
                                    Keys.onPressed: event => {
                                        if (event.key === Qt.Key_F2 || (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier))) {
                                            event.accepted = true
                                            dock.editColor(swatch.index)
                                        }
                                    }
                                    TapHandler { acceptedButtons: Qt.RightButton; onTapped: dock.editColor(swatch.index) }
                                    contentItem: Item {}
                                    background: Rectangle {
                                        radius: width / 2
                                        color: swatch.modelData
                                        border.width: 1
                                        border.color: Qt.alpha(dock.ink, 0.42)
                                        Rectangle {
                                            anchors.fill: parent
                                            anchors.margins: -2
                                            radius: width / 2
                                            color: "transparent"
                                            visible: swatch.selectedSwatch || swatch.visualFocus
                                            border.width: 2
                                            border.color: dock.accent
                                        }
                                    }
                                }
                            }
                        }
                        // BoardStrokeWidth.tsx parity: value readout and live pen sample with a stable grip.
                        ColumnLayout {
                            visible: !dock.selecting || (dock.phone && dock.paletteOpen)
                            Layout.alignment: Qt.AlignHCenter
                            spacing: 2
                            Label {
                                objectName: "strokeWidthLabel"
                                Layout.alignment: Qt.AlignHCenter
                                // The readout changes length during zoom and
                                // while dragging. Never reflow the dock for it.
                                Layout.minimumWidth: dock.vertical ? 64 : 124
                                Layout.preferredWidth: Layout.minimumWidth
                                Layout.maximumWidth: Layout.minimumWidth
                                horizontalAlignment: Text.AlignHCenter
                                fontSizeMode: Text.HorizontalFit
                                minimumPixelSize: 8
                                text: "%1 · %2 px".arg(dock.clampedWidth).arg(dock.displayPx)
                                font.pixelSize: dock.vertical ? 9 : 10
                                font.features: ({ "tnum": 1 })
                                color: dock.ink
                            }
                            Slider {
                                id: strokeSize
                                objectName: "strokeWidthSlider"
                                Layout.alignment: Qt.AlignHCenter
                                orientation: dock.vertical ? Qt.Vertical : Qt.Horizontal
                                implicitWidth: dock.vertical ? 32 : 132
                                implicitHeight: dock.vertical ? 130 : 32
                                leftPadding: dock.vertical ? 0 : 4
                                rightPadding: dock.vertical ? 0 : 4
                                topPadding: dock.vertical ? 4 : 0
                                bottomPadding: dock.vertical ? 4 : 0
                                from: 0.1
                                to: 10
                                stepSize: 0.1
                                snapMode: Slider.SnapAlways
                                value: dock.clampedWidth
                                Accessible.name: qsTr("Stroke width")
                                palette.highlight: dock.accent
                                onMoved: dock.setWidth(value)
                                onPressedChanged: if (!pressed) dock.flushWidth()
                                background: Item {
                                    clip: true
                                    // Live stroke sample bar showing actual screen thickness and color (including marker alpha).
                                    Rectangle {
                                        objectName: "strokeWidthSample"
                                        anchors.centerIn: parent
                                        width: dock.vertical ? dock.targetSample : strokeSize.availableWidth
                                        height: dock.vertical ? strokeSize.availableHeight : dock.targetSample
                                        radius: Math.min(width, height) / 2
                                        color: dock.sampleColor
                                        Behavior on color { ColorAnimation { duration: 120 } }
                                    }
                                    // Thin reference track line underneath thumb.
                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: dock.vertical ? 2 : strokeSize.availableWidth
                                        height: dock.vertical ? strokeSize.availableHeight : 2
                                        radius: 1
                                        color: Qt.alpha("#64748b", 0.35)
                                    }
                                }
                                handle: Rectangle {
                                    objectName: "strokeWidthHandle"
                                    x: dock.vertical ? (strokeSize.width - width) / 2
                                                     : strokeSize.leftPadding + strokeSize.visualPosition * (strokeSize.availableWidth - width)
                                    y: dock.vertical ? strokeSize.topPadding + strokeSize.visualPosition * (strokeSize.availableHeight - height)
                                                     : (strokeSize.height - height) / 2
                                    width: dock.targetThumb
                                    height: dock.targetThumb
                                    radius: width / 2
                                    color: "#334155"
                                    border.width: 2
                                    border.color: "white"
                                    Rectangle {
                                        anchors.fill: parent
                                        anchors.margins: -1
                                        radius: width / 2
                                        color: "transparent"
                                        border.width: 1
                                        border.color: strokeSize.visualFocus ? "#2563eb" : "#64748b"
                                    }
                                }
                            }
                        }
                    }
                }
                ToolGroup {
                    Layout.row: dock.phone ? 0 : dock.stacked ? 2 : 0
                    Layout.column: dock.phone ? 1 : dock.stacked ? 0 : 2
                    Layout.alignment: Qt.AlignHCenter
                    contentItem: GridLayout {
                        columns: dock.vertical ? 1 : 3
                        columnSpacing: 2
                        rowSpacing: 2
                        Tool {
                            id: undo
                            objectName: "boardUndo"
                            text: !dock.workspace.canUndoShared ? qsTr("Undo") : dock.workspace.canUndo
                                ? qsTr("Undo (hold or right-click for shared undo)") : qsTr("Undo shared edit")
                            glyph: "undo"
                            enabled: dock.workspace.canUndo || dock.workspace.canUndoShared
                            property bool held: false
                            onPressed: held = false
                            onClicked: {
                                if (held) return
                                if (dock.workspace.canUndo) dock.workspace.undo()
                                else if (dock.workspace.canUndoShared) dock.sharedUndoRequested()
                            }
                            onPressAndHold: if (dock.workspace.canUndoShared) {
                                held = true
                                dock.sharedUndoRequested()
                            }
                            TapHandler {
                                enabled: dock.workspace.canUndoShared
                                acceptedButtons: Qt.RightButton
                                onTapped: dock.sharedUndoRequested()
                            }
                        }
                        Tool { objectName: "boardRedo"; text: qsTr("Redo"); glyph: "redo"; enabled: dock.workspace.canRedo; onClicked: dock.workspace.redo() }
                        ViewTools {
                            visible: !dock.phone && (!dock.vertical || dock.selecting || dock.parent.height >= 870)
                        }
                    }
                }
                ViewTools {
                    visible: dock.phone && dock.paletteOpen
                    Layout.row: 2
                    Layout.column: 0
                    Layout.columnSpan: 2
                    Layout.alignment: Qt.AlignHCenter
                }
            }
        }
    }
}
