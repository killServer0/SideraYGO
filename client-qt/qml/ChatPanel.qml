import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

Rectangle {
    id: panel
    required property var session
    property real contentScale: 1
    property var entries: session.chatEntries
    color: Theme.surface(Window.window); radius: 15; border.color: Theme.border
    ColumnLayout {
        // 外框留白不变，按实际可用宽度换行，输入框和气泡共用缩放。
        anchors.centerIn: parent
        anchors.alignWhenCentered: false
        scale: panel.contentScale
        width: (panel.width - 18) / scale
        height: (panel.height - 18) / scale
        spacing: 8
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            Rectangle { width: 3; height: 14; radius: 1; color: Theme.own }
            Label { text: "聊天"; font.pixelSize: 16; font.weight: Font.DemiBold; color: Theme.text }
            Item { Layout.fillWidth: true }
            IconAction {
                objectName: "chatReconnect"
                Layout.preferredWidth: 28; Layout.preferredHeight: 28
                visible: !!panel.session.canReconnect && panel.session.joined && !panel.session.reconnectFailed
                    && panel.session.info.waiting && panel.session.replyWaitSeconds < 0
                symbol: "reset"; text: "一键重连"
                onClicked: panel.session.reconnectDuel()
            }
            IconAction {
                objectName: "chatLatest"
                Layout.preferredWidth: 28; Layout.preferredHeight: 28
                visible: chatMessages.count > 0 && !chatMessages.atYEnd
                symbol: "latest"; text: "回到最新消息"
                Rectangle {
                    visible: chatMessages.unread
                    anchors.right: parent.right; anchors.top: parent.top
                    width: 6; height: 6; radius: 3; color: Theme.gold
                }
                onClicked: chatMessages.showLatest()
            }
        }
        Rectangle { Layout.fillWidth: true; height: 1; color: Theme.borderSoft; opacity: 0.5 }
        HistoryList {
            firstSerial: panel.session.chatOffset || 0
            id: chatMessages; objectName: "chatMessages"
            Layout.fillWidth: true; Layout.fillHeight: true
            spacing: 10
            model: panel.entries
            delegate: ChatMessage {
                required property var modelData
                width: ListView.view.width - 8
                entry: modelData
            }
        }
        RowLayout {
            Layout.fillWidth: true; spacing: 6
            TextField {
                id: chatInput; objectName: "chatInput"
                Layout.fillWidth: true; Layout.minimumWidth: 0
                implicitHeight: 36; maximumLength: 255
                font.pixelSize: 16; color: Theme.text
                leftPadding: 9; rightPadding: 40
                placeholderText: panel.session.joined || panel.session.inDuel ? "输入消息" : "加入房间后聊天"
                enabled: panel.session.active && panel.session.joined && !panel.session.reconnecting
                background: Rectangle {
                    radius: 6; color: Theme.input
                    border.color: chatInput.activeFocus ? Theme.own : Theme.borderSoft
                }
                function sendMessage() { if(panel.session.sendChat(text)) clear() }
                onAccepted: sendMessage()
            }
            IconAction {
                parent: chatInput; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                objectName: "sendChatButton"; text: "发送"; symbol: "send"; width: 36; height: 32
                enabled: chatInput.enabled && chatInput.text.trim().length > 0
                onClicked: chatInput.sendMessage()
            }
        }
    }
}
