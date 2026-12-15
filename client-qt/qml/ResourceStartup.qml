import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ApplicationWindow {
    id: startup
    width: 540; height: 280
    minimumWidth: 480; minimumHeight: 260
    visible: true
    title: "Sidera YGO"
    color: "#101d35"
    font.family: "Microsoft YaHei UI"
    property string statusText: "正在检查资源…"
    property real fraction: -1
    property bool failed: false
    signal retryRequested()
    signal quitRequested()
    onClosing: function(event) { event.accepted = false; quitRequested() }

    background: Rectangle {
        gradient: Gradient {
            GradientStop { position: 0; color: "#223658" }
            GradientStop { position: 1; color: "#0d1930" }
        }
    }
    component Action: Button {
        id: action
        property bool primary: false
        implicitHeight: 36; implicitWidth: 86
        background: Rectangle {
            radius: 10
            color: action.primary ? "#9de9ff" : action.hovered ? "#304e71" : "#1c304e"
            border.color: action.primary ? "transparent" : "#405574"
        }
        contentItem: Text {
            text: action.text; font.pixelSize: 14; color: action.primary ? "#10213e" : "#e6f3ff"
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
        }
    }
    ColumnLayout {
        transformOrigin: Item.TopLeft
        scale: Math.min(startup.width / 540, startup.height / 280)
        x: 28 * scale; y: 24 * scale
        width: startup.width / scale - 56; height: startup.height / scale - 48
        spacing: 12
        Text { text: "SIDERA  YGO"; color: "#9de9ff"; font.pixelSize: 14; font.bold: true; font.letterSpacing: 3 }
        Text {
            text: startup.failed ? "资源下载未完成" : "正在准备游戏资源"
            color: "#edf3ff"; font.pixelSize: 23; font.bold: true
        }
        Text {
            text: startup.failed ? "请检查网络和磁盘空间，然后重试。" : "正式版资源和超先行卡包就绪后，将自动进入首页。"
            color: "#b4c8e5"; font.pixelSize: 14
        }
        Item { Layout.fillHeight: true }
        RowLayout {
            Layout.fillWidth: true
            Text {
                objectName: "resourceStatus"; text: startup.statusText; textFormat: Text.PlainText
                color: startup.failed ? "#ffad9f" : "#edf3ff"; font.pixelSize: 15
                Layout.fillWidth: true; wrapMode: Text.WrapAnywhere; maximumLineCount: 2; elide: Text.ElideRight
            }
            Text {
                visible: !startup.failed && startup.fraction >= 0
                text: Math.round(startup.fraction*100)+"%"; color: "#9de9ff"; font.pixelSize: 15
            }
        }
        Rectangle {
            objectName: "resourceProgress"; Layout.fillWidth: true; implicitHeight: 6; radius: 3; color: "#345270"
            visible: !startup.failed; clip: true
            Rectangle {
                id: fillBar
                width: parent.width * (startup.fraction < 0 ? 0.25 : startup.fraction)
                height: parent.height; radius: 3; color: "#9de9ff"
                NumberAnimation on x {
                    running: startup.fraction < 0 && !startup.failed
                    from: -fillBar.width; to: fillBar.parent.width; duration: 1200; loops: Animation.Infinite
                    onRunningChanged: if (!running) fillBar.x = 0
                }
            }
        }
        RowLayout {
            Layout.alignment: Qt.AlignRight; Layout.topMargin: 8; spacing: 10
            Action { text: startup.failed ? "退出" : "取消"; onClicked: startup.quitRequested() }
            Action { objectName: "resourceRetry"; visible: startup.failed; primary: true; text: "重试"; onClicked: startup.retryRequested() }
        }
    }
}
