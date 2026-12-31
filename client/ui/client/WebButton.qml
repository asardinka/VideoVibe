pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls

Button {
    id: button
    required property var colors
    property string glyph
    property string tooltip: text
    property bool iconOnly: false
    property bool round: false
    property bool plain: false
    property bool destructive: false
    property int buttonHeight: round ? 52 : iconOnly ? 32 : 35
    property int glyphSize: round ? 21 : 16
    property int textSize: 14
    property int horizontalInset: 17
    readonly property int glyphWidth: glyph ? glyphSize + (iconOnly ? 0 : 6) : 0
    property color ink: destructive ? "white" : highlighted ? colors.accentText
                       : plain && !hovered ? colors.muted : colors.foreground

    implicitHeight: buttonHeight
    implicitWidth: iconOnly ? buttonHeight : Math.ceil(caption.implicitWidth) + glyphWidth + horizontalInset * 2
    padding: 0
    hoverEnabled: true
    property real pressScale: down ? (iconOnly || round ? 0.94 : 0.98) : 1
    Behavior on pressScale { NumberAnimation { duration: button.down ? 55 : 120; easing.type: Easing.OutCubic } }
    opacity: enabled ? 1 : 0.5
    Accessible.name: text
    ToolTip.text: tooltip
    ToolTip.delay: visualFocus ? 0 : 450
    ToolTip.visible: (iconOnly || tooltip !== text) && tooltip.length > 0 && !down && (hovered || visualFocus)
    activeFocusOnTab: true

    contentItem: Item {
        scale: button.pressScale
        Row {
            anchors.centerIn: parent
            spacing: 6
            WebIcon {
                anchors.verticalCenter: parent.verticalCenter
                visible: button.glyph !== ""
                name: button.glyph
                width: button.glyphSize
                height: width
                ink: button.ink
            }
            Label {
                id: caption
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(Math.ceil(implicitWidth), Math.max(0, button.availableWidth - button.horizontalInset * 2 - button.glyphWidth))
                visible: !button.iconOnly
                text: button.text
                color: button.ink
                elide: Text.ElideRight
                textFormat: Text.PlainText
                font.family: "Arial"
                font.pixelSize: button.textSize
            }
        }
    }

    background: Rectangle {
        scale: button.pressScale
        radius: button.round ? Math.min(width, height) / 2 : 8
        color: button.destructive ? (button.hovered || button.down ? Qt.darker(button.colors.danger, 1.12) : button.colors.danger)
              : button.highlighted ? (button.hovered || button.down ? button.colors.accentHover : button.colors.accent)
              : button.hovered || button.down ? button.colors.buttonHover
              : button.plain ? "transparent" : button.colors.raised
        Behavior on color { ColorAnimation { duration: 130 } }
        border.width: button.visualFocus ? 2 : button.plain ? 0 : 1
        border.color: button.visualFocus ? button.colors.focusRing
                      : button.highlighted || button.destructive ? color : button.colors.outline
    }
}
