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
    property int currentPack: 0
    property int completedPacks: 0
    property string waitingPack: ""
    property bool delayed: false
    onWaitingPackChanged: {
        delayed=false
        if(waitingPack)waitTimer.restart()
        else waitTimer.stop()
    }
    Timer { id:waitTimer;interval:3000;onTriggered:startup.delayed=true }
    readonly property string recovery: {
        if (/磁盘|空间|写入|不可写|暂存目录|保存下载/.test(statusText))return "请检查目录写入权限和磁盘剩余空间后重试。"
        if (/解包|解压|资源包|校验/.test(statusText))return "资源包不完整或无法解包，请重新下载。"
        if (/连接|网络|HTTP|超时/.test(statusText))return "无法连接资源服务器，请检查网络后重试。"
        if (/另一版本决斗核心/.test(statusText))return "请先更新 Sidera 客户端。"
        if (/另一个 Sidera/.test(statusText))return "请等待另一个窗口更新完成后重试。"
        return "暂时无法准备游戏资源，请稍后重试。"
    }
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
        RowLayout {
            Layout.fillWidth:true
            Repeater {
                model:["正式版资源","超先行卡包"]
                Text {
                    required property string modelData
                    required property int index
                    readonly property bool ready:index<startup.completedPacks
                    readonly property bool active:index+1===startup.currentPack
                    Layout.fillWidth:true
                    text:modelData+"  ·  "+(ready?"已就绪":active?(startup.failed?"待重试":"处理中"):"待处理")
                    color:ready?"#89e6c8":active?(startup.failed?"#ffad9f":"#9de9ff"):"#b4c8e5"
                    font.pixelSize:14
                }
            }
        }
        Item { Layout.fillHeight: true }
        RowLayout {
            Layout.fillWidth: true
            Text {
                objectName: "resourceStatus"; text: startup.failed ? startup.recovery : startup.delayed ? "正在等待"+startup.waitingPack+"下载…" : startup.statusText; textFormat: Text.PlainText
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
