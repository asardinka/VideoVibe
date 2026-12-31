pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import QtQuick.Window

Item {
    id: avatar
    property url source
    required property string displayName
    required property color ink
    property color backdrop: "transparent"
    property color photoBackdrop: backdrop
    property color outline: "transparent"
    property real corner: width * 0.24
    property real letterSize: Math.max(12, width * 0.48)
    readonly property int targetExtent: {
        const dpr = Window.window ? Window.window.devicePixelRatio : 1
        const px = Math.ceil(Math.max(width, height) * dpr)
        return px <= 0 ? 64 : px <= 64 ? 64 : px <= 128 ? 128 : px <= 256 ? 256 : 512
    }
    readonly property bool hasImage: photo.status === Image.Ready
    readonly property bool maskPhoto: corner > 0 && GraphicsInfo.api !== GraphicsInfo.Software
    readonly property string initial: {
        const name = displayName.trim()
        return name ? String.fromCodePoint(name.codePointAt(0)).toLocaleUpperCase() : "?"
    }

    Accessible.role: Accessible.Graphic
    Accessible.ignored: !visible || !hasImage

    Rectangle {
        anchors.fill: parent
        radius: avatar.corner
        color: avatar.hasImage ? avatar.photoBackdrop : avatar.backdrop
        border.color: avatar.outline
    }

    Text {
        anchors.centerIn: parent
        visible: !avatar.hasImage
        text: avatar.initial
        textFormat: Text.PlainText
        color: avatar.ink
        font.pixelSize: avatar.letterSize
        font.weight: Font.DemiBold
    }

    Image {
        id: photo
        anchors.fill: parent
        source: avatar.source
        sourceSize: Qt.size(avatar.targetExtent, avatar.targetExtent)
        fillMode: Image.PreserveAspectCrop
        clip: true
        asynchronous: true
        visible: avatar.hasImage && !avatar.maskPhoto
    }

    Loader {
        anchors.fill: parent
        active: avatar.visible && avatar.hasImage && avatar.maskPhoto
        sourceComponent: MultiEffect {
            source: photo
            maskEnabled: true
            maskSource: mask
            Rectangle {
                id: mask
                width: avatar.width
                height: avatar.height
                radius: avatar.corner
                layer.enabled: avatar.visible && avatar.hasImage && avatar.maskPhoto
                visible: false
            }
        }
    }
}
