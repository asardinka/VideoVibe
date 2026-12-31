pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import VideoVibeClient

Dialog {
    id: notice
    objectName: "updateNotice"
    required property LobbyDirectory directory
    required property var updates
    readonly property var colors: directory.appearance
    readonly property bool russian: directory.language === "ru"
    readonly property bool idle: directory.callState === LobbyDirectory.NoCall
    property bool pending: false
    function showOffer() {
        pending = true
        if (idle) open()
    }
    onIdleChanged: {
        if (!idle) close()
        else if (pending) open()
    }
    Connections {
        target: notice.updates
        function onOffered() { notice.showOffer() }
    }
    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(380, parent ? parent.width - 24 : 380)
    modal: true
    closePolicy: Popup.NoAutoClose
    padding: 18
    background: Rectangle { radius: 16; color: notice.colors.panel; border.color: notice.colors.outline }
    contentItem: ColumnLayout {
        spacing: 12
        Label {
            text: "VideoVibe " + (notice.updates?.version ?? "")
            color: notice.colors.foreground
            font.pixelSize: 20
            font.bold: true
        }
        Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            color: notice.colors.muted
            text: notice.updates?.problem ? (notice.russian ? "Не удалось проверить или установить обновление. Повторите попытку." : notice.updates.problem)
                  : notice.updates?.busy ? (notice.russian ? "Загрузка и проверка…" : "Downloading and verifying…")
                  : !notice.updates?.ready ? (notice.russian ? "Доступно обновление" : "Update available")
                  : notice.updates.portable ? (notice.russian ? "Распакуйте ZIP в новую папку." : "Extract the ZIP to a new folder.")
                  : Qt.platform.os === "android" ? (notice.russian ? "Подтвердите установку в Android." : "Confirm installation in Android.")
                  : (notice.russian ? "VideoVibe закроется для установки." : "VideoVibe will close for setup.")
        }
        RowLayout {
            Layout.alignment: Qt.AlignRight
            WebButton {
                colors: notice.colors
                text: notice.russian ? "Позже" : "Later"
                objectName: "deferUpdate"
                plain: true
                horizontalInset: 9
                onClicked: { notice.pending = false; notice.close(); notice.updates.defer() }
            }
            WebButton {
                colors: notice.colors
                enabled: notice.idle && !!notice.updates && !notice.updates.busy
                objectName: "acceptUpdate"
                highlighted: true
                text: !notice.updates?.ready ? (notice.russian ? "Загрузить" : "Download")
                      : notice.updates.portable ? (notice.russian ? "Показать ZIP" : "Show ZIP")
                      : (notice.russian ? "Обновить" : "Update")
                onClicked: notice.updates.ready ? notice.updates.install() : notice.updates.download()
            }
        }
    }
}
