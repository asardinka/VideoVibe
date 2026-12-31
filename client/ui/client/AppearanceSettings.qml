pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import VideoVibeClient

ColumnLayout {
    id: settings
    required property LobbyDirectory directory
    property string section: "interface"
    spacing: 4

    component Choice: ComboBox {
        id: choice
        readonly property var colors: settings.directory.appearance
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.bottomMargin: 6
        implicitHeight: 44
        hoverEnabled: true
        leftPadding: 12
        rightPadding: 38
        textRole: "label"
        valueRole: "value"
        contentItem: Label {
            text: choice.displayText
            textFormat: Text.PlainText
            color: choice.colors.foreground
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            font.pixelSize: 14
        }
        indicator: WebIcon {
            // Software shapes outside the scroll viewport can bleed into the footer.
            layer.enabled: GraphicsInfo.api === GraphicsInfo.Software
            x: choice.width - width - 12
            y: (choice.height - height) / 2
            name: "chevron"
            ink: choice.popup.visible ? choice.colors.accent : choice.colors.muted
            rotation: choice.popup.visible ? -90 : 90
            Behavior on rotation { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        }
        background: Rectangle {
            radius: 10
            color: choice.hovered || choice.down ? choice.colors.buttonHover : choice.colors.backdrop
            Behavior on color { ColorAnimation { duration: 110 } }
            border.width: choice.visualFocus || choice.popup.visible ? 2 : 1
            border.color: choice.visualFocus || choice.popup.visible ? choice.colors.focusRing : choice.colors.outline
        }
    }

    component SizeLabel: Label {
        Layout.fillWidth: true
        Layout.preferredWidth: 0
        Layout.minimumWidth: 0
        elide: Text.ElideRight
        color: settings.directory.appearance.muted
    }

    component SizeSlider: Slider {
        id: slider
        readonly property var colors: settings.directory.appearance
        readonly property real previewValue: valueAt(position)
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        implicitHeight: 44
        padding: 2
        live: false
        snapMode: Slider.SnapOnRelease
        background: Rectangle {
            x: slider.leftPadding + slider.handle.width / 2
            y: (slider.height - height) / 2
            width: Math.max(0, slider.availableWidth - slider.handle.width)
            height: 5
            radius: height / 2
            color: slider.colors.outline
            Rectangle {
                height: parent.height
                width: parent.width * slider.position
                x: slider.mirrored ? parent.width - width : 0
                radius: parent.radius
                color: slider.colors.accent
            }
        }
        handle: Rectangle {
            x: slider.leftPadding + slider.visualPosition * (slider.availableWidth - width)
            y: (slider.height - height) / 2
            implicitWidth: 22
            implicitHeight: 22
            radius: width / 2
            color: slider.pressed ? slider.colors.accent : slider.colors.panel
            border.color: slider.visualFocus ? slider.colors.focusRing : slider.colors.accent
            border.width: 3
        }
    }

    property string savedTheme
    property string savedLanguage
    Connections {
        target: settings.directory
        function onAppearanceChanged() {
            if (themeChoice.currentValue === settings.savedTheme)
                themeChoice.currentIndex = themeChoice.indexOfValue(settings.directory.colorTheme)
            settings.savedTheme = settings.directory.colorTheme
        }
        function onLanguageChanged() {
            if (languageChoice.currentValue === settings.savedLanguage)
                languageChoice.currentIndex = languageChoice.indexOfValue(settings.directory.language)
            settings.savedLanguage = settings.directory.language
        }
    }

    function reset() {
        savedTheme = directory.colorTheme
        savedLanguage = directory.language
        paletteChoice.currentIndex = paletteChoice.indexOfValue(directory.colorPalette)
        themeChoice.currentIndex = themeChoice.indexOfValue(directory.colorTheme)
        chatPosition.currentIndex = chatPosition.indexOfValue(directory.chatSide)
        chatSize.value = directory.chatFontSize
        languageChoice.currentIndex = languageChoice.indexOfValue(directory.language)
        interfaceScale.value = directory.interfaceScale
        gridModeChoice.currentIndex = gridModeChoice.indexOfValue(directory.gridMode)
        tilePlacementChoice.currentIndex = tilePlacementChoice.indexOfValue(directory.tilePlacement)
    }

    function apply() {
        directory.setAppearance(paletteChoice.currentValue, themeChoice.currentValue)
        directory.setChatPreferences(chatPosition.currentValue, chatSize.value)
        directory.setLanguage(languageChoice.currentValue)
        directory.setInterfaceScale(interfaceScale.value)
        directory.setGridMode(gridModeChoice.currentValue)
        directory.setTilePlacement(tilePlacementChoice.currentValue)
    }

    Label { visible: settings.section === "interface"; text: qsTr("Language"); color: settings.directory.appearance.muted }
    Choice {
        id: languageChoice
        visible: settings.section === "interface"
        Accessible.name: qsTr("Language")
        model: [{ label: "English", value: "en" }, { label: "Русский", value: "ru" }]
    }
    Label { visible: settings.section === "interface"; text: qsTr("Theme"); color: settings.directory.appearance.muted }
    Choice {
        id: themeChoice
        visible: settings.section === "interface"
        objectName: "themeChoice"
        Accessible.name: qsTr("Theme")
        model: [{ label: qsTr("Dark"), value: "dark" }, { label: qsTr("Light"), value: "light" }]
    }
    Label { visible: settings.section === "interface"; text: qsTr("Color palette"); color: settings.directory.appearance.muted }
    Choice {
        id: paletteChoice
        visible: settings.section === "interface"
        objectName: "paletteChoice"
        Accessible.name: qsTr("Color palette")
        model: [
            { label: qsTr("Classic"), value: "classic" },
            { label: qsTr("Aurora"), value: "aurora" },
            { label: qsTr("Warm Spectrum"), value: "amber" },
            { label: qsTr("Sea Glass"), value: "coast" }
        ]
    }
    SizeLabel {
        visible: settings.section === "interface"
        text: qsTr("Interface scale: %1%").arg(Math.round(interfaceScale.previewValue * 100))
    }
    SizeSlider {
        id: interfaceScale
        objectName: "interfaceScaleChoice"
        visible: settings.section === "interface"
        from: 0.8
        to: 1.4
        stepSize: 0.05
        Accessible.name: qsTr("Interface scale")
    }
    Label { visible: settings.section === "interface"; text: qsTr("Grid layout"); color: settings.directory.appearance.muted }
    Choice {
        id: gridModeChoice
        objectName: "gridModeChoice"
        visible: settings.section === "interface"
        Accessible.name: qsTr("Grid layout")
        model: [
            { label: qsTr("Priority (featured screen or board)"), value: "priority" },
            { label: qsTr("Equal tiles"), value: "equal" }
        ]
    }
    Label { visible: settings.section === "interface"; text: qsTr("Tile placement"); color: settings.directory.appearance.muted }
    Choice {
        id: tilePlacementChoice
        objectName: "tilePlacementChoice"
        visible: settings.section === "interface"
        Accessible.name: qsTr("Tile placement")
        model: [
            { label: qsTr("Automatic"), value: "auto" },
            { label: qsTr("Manual"), value: "manual" }
        ]
    }
    Label { visible: settings.section === "chat"; text: qsTr("Chat position"); color: settings.directory.appearance.muted }
    Choice {
        id: chatPosition
        visible: settings.section === "chat"
        objectName: "chatPositionChoice"
        Accessible.name: qsTr("Chat position")
        model: [{ label: qsTr("Left"), value: "left" }, { label: qsTr("Right"), value: "right" }]
    }
    SizeLabel {
        visible: settings.section === "chat"
        text: qsTr("Text size · %1 px").arg(chatSize.previewValue)
    }
    SizeSlider {
        id: chatSize
        visible: settings.section === "chat"
        objectName: "chatFontSizeChoice"
        from: 11
        to: 22
        stepSize: 1
        Accessible.name: qsTr("Text size")
    }
    Rectangle {
        visible: settings.section === "chat"
        Layout.fillWidth: true
        Layout.preferredHeight: 60
        Layout.topMargin: 6
        Layout.bottomMargin: 6
        radius: 12
        color: settings.directory.appearance.backdrop
        Label {
            objectName: "chatSizeExample"
            readonly property bool alignLeft: chatPosition.currentValue === "left"
            // Toggling two anchors on a side change can discard the width binding.
            x: alignLeft ? 10 : parent.width - width - 10
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("This is how chat messages will look.")
            color: settings.directory.appearance.foreground
            // Keep the glyph layout while dragging. Only the sample is transformed.
            font.pixelSize: chatSize.to
            renderType: Text.QtRendering
            transformOrigin: alignLeft ? Item.Left : Item.Right
            scale: chatSize.previewValue / chatSize.to
            padding: 8
            width: Math.min(implicitWidth, Math.max(0, parent.width - 20) / scale)
            elide: Text.ElideRight
            background: Rectangle { radius: 12; color: Qt.alpha(settings.directory.appearance.accent, 0.20) }
        }
    }
}
