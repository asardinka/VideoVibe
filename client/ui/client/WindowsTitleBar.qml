pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls

Rectangle {
    id: bar
    required property Window host
    required property var colors
    required property int buttonWidth
    required property int iconWidth
    property var menuAction
    property string captionHover: ""
    readonly property bool maximized: host.visibility === Window.Maximized
    readonly property color ink: host.active ? colors.foreground : colors.muted
    color: colors.panel
    Accessible.role: Accessible.TitleBar
    Accessible.name: host.title

    function toggleMaximize() {
        if (maximized) host.showNormal()
        else host.showMaximized()
    }

    component CaptionButton: Button {
        id: button
        property bool destructive: false
        property bool nativeHover: false
        readonly property color glyphColor: destructive && (hovered || nativeHover || down) ? "white" : bar.ink
        width: bar.buttonWidth
        height: bar.height
        padding: 0
        focusPolicy: Qt.TabFocus
        hoverEnabled: true
        Accessible.name: text
        ToolTip.text: text
        ToolTip.delay: 650
        ToolTip.visible: hovered || visualFocus
        background: Rectangle {
            color: button.down || button.hovered || button.nativeHover
                ? (button.destructive ? "#c42b37" : Qt.alpha(bar.colors.foreground, button.down ? 0.17 : 0.09))
                : "transparent"
            border.width: button.visualFocus ? 1 : 0
            border.color: bar.colors.focusRing
            Behavior on color { ColorAnimation { duration: 85 } }
        }
    }

    CaptionButton {
        id: logo
        objectName: "windowMenuButton"
        width: bar.iconWidth
        text: qsTr("Window menu")
        onClicked: if (bar.menuAction) bar.menuAction.trigger()
        contentItem: Item {
            Image {
                anchors.centerIn: parent
                source: bar.menuAction ? "qrc:/brand/apple-touch-icon.png" : ""
                width: 18
                height: 18
                sourceSize.width: 40
                sourceSize.height: 40
                smooth: true
            }
            WebIcon { anchors.centerIn: parent; visible: !bar.menuAction; name: "camera"; ink: bar.colors.accent }
        }
    }
    Label {
        anchors.left: logo.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.right: actions.left
        anchors.rightMargin: 8
        elide: Text.ElideRight
        text: bar.host.title
        textFormat: Text.PlainText
        color: bar.ink
        font.family: "Segoe UI"
        font.pixelSize: 12
        font.weight: Font.DemiBold
    }
    // On Windows the OS owns caption dragging and double-click through HTCAPTION.
    // Keep an explicit fallback for touches and non-native test windows.
    MouseArea {
        anchors.left: logo.right
        anchors.right: actions.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: mouse => {
            if (mouse.button === Qt.LeftButton) bar.host.startSystemMove()
            else if (bar.menuAction) bar.menuAction.trigger()
        }
        onDoubleClicked: mouse => { if (mouse.button === Qt.LeftButton) bar.toggleMaximize() }
    }
    Row {
        id: actions
        anchors.right: parent.right
        CaptionButton {
            id: minimize
            objectName: "windowMinimizeButton"
            nativeHover: bar.captionHover === "minimize"
            text: qsTr("Minimize")
            onClicked: bar.host.showMinimized()
            contentItem: Item {
                Rectangle { anchors.centerIn: parent; width: 10; height: 1; color: minimize.glyphColor }
            }
        }
        CaptionButton {
            id: maximize
            objectName: "windowMaximizeButton"
            nativeHover: bar.captionHover === "maximize"
            text: bar.maximized ? qsTr("Restore") : qsTr("Maximize")
            onClicked: bar.toggleMaximize()
            contentItem: Item {
                Rectangle {
                    anchors.centerIn: parent
                    anchors.horizontalCenterOffset: bar.maximized ? -1 : 0
                    anchors.verticalCenterOffset: bar.maximized ? 1 : 0
                    width: bar.maximized ? 8 : 10
                    height: width
                    color: "transparent"
                    border.color: maximize.glyphColor
                    radius: 1
                    Rectangle { visible: bar.maximized; x: 2; y: -2; width: 8; height: 1; color: maximize.glyphColor }
                    Rectangle { visible: bar.maximized; x: 9; y: -2; width: 1; height: 8; color: maximize.glyphColor }
                }
            }
        }
        CaptionButton {
            id: closeWindow
            objectName: "windowCloseButton"
            nativeHover: bar.captionHover === "close"
            text: qsTr("Close")
            destructive: true
            onClicked: bar.host.close()
            contentItem: Item {
                WebIcon { anchors.centerIn: parent; name: "close"; width: 17; height: 17; ink: closeWindow.glyphColor }
            }
        }
    }
}
