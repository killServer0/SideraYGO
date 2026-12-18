import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme
import "ChatEmotes.js" as Emotes

Rectangle {
    id: panel
    required property var session
    property real contentScale: 1
    property var entries: session.chatEntries
    property string notice: session.chatNotice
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
        Rectangle {
            visible: panel.notice.length > 0
            Layout.fillWidth: true
            implicitHeight: Math.ceil(noticeFont.lineSpacing * 2) + 10
            color: Qt.alpha(Theme.link, 0.09); radius: 6
            FontMetrics { id: noticeFont; font: noticeText.font }
            Flickable {
                id: noticeView; objectName: "chatNoticeView"
                anchors.fill: parent; anchors.margins: 4
                clip: true; boundsBehavior: Flickable.StopAtBounds
                contentHeight: noticeText.height
                interactive: contentHeight > height
                ScrollBar.vertical: ScrollBar { policy: noticeView.interactive ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff }
                Text {
                    id: noticeText; objectName: "chatSystemText"
                    x: 5; width: parent.width - 14
                    height: Math.max(implicitHeight, noticeView.height)
                    verticalAlignment: Text.AlignVCenter
                    text: panel.notice; textFormat: Text.PlainText; wrapMode: Text.Wrap
                    color: Theme.secondary; font.pixelSize: 14
                    onTextChanged: {
                        noticeView.cancelFlick()
                        noticeView.contentY = 0
                        if (noticeText.text) arrive.restart()
                    }
                    ParallelAnimation {
                        id: arrive
                        NumberAnimation { target: noticeText; property: "opacity"; from: 0.2; to: 1; duration: 160 }
                        NumberAnimation { target: noticeText; property: "y"; from: 6; to: 0; duration: 180; easing.type: Easing.OutCubic }
                    }
                }
            }
        }
        Rectangle { visible: !panel.notice; Layout.fillWidth: true; height: 1; color: Theme.borderSoft; opacity: 0.5 }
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
                leftPadding: 9; rightPadding: 74
                placeholderText: panel.session.joined || panel.session.inDuel ? "输入消息" : "加入房间后聊天"
                enabled: panel.session.active && panel.session.joined && !panel.session.reconnecting
                onEnabledChanged: if (!enabled) picker.close()
                background: Rectangle {
                    radius: 6; color: Theme.input
                    border.color: chatInput.activeFocus ? Theme.own : Theme.borderSoft
                }
                function sendMessage() { if(panel.session.sendChat(text)) clear() }
                onAccepted: sendMessage()
            }
            IconAction {
                id: emoteButton; objectName: "chatEmoteButton"
                parent: chatInput; anchors.right: parent.right; anchors.rightMargin: sendButton.width
                anchors.verticalCenter: parent.verticalCenter
                width: 34; height: 32
                text: "表情"; symbol: "smile"; checked: picker.visible
                onClicked: picker.visible ? picker.close() : picker.open()
            }
            IconAction {
                id: sendButton
                parent: chatInput; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                objectName: "sendChatButton"; text: "发送"; symbol: "send"; width: 36; height: 32
                enabled: chatInput.enabled && chatInput.text.trim().length > 0
                onClicked: chatInput.sendMessage()
            }
        }
    }
    Popup {
        id: picker; objectName: "chatEmotePicker"
        parent: emoteButton
        padding: 7
        width: Math.min(panel.width - 18, 238 * panel.contentScale); height: width
        x: emoteButton.width + sendButton.width - width / panel.contentScale
        y: - (height + 8) / panel.contentScale
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent
        background: Rectangle { radius: 12; color: Theme.panelRaised; border.color: Theme.borderSoft }
        contentItem: Item {
            Repeater {
                model: picker.visible ? Emotes.all : []
                delegate: AbstractButton {
                    required property int index
                    required property var modelData
                    objectName: "chatEmote-" + modelData.code
                    width: picker.availableWidth / 4; height: width
                    x: (index % 4) * width; y: Math.floor(index / 4) * height
                    text: modelData.name; Accessible.name: text
                    hoverEnabled: true; padding: 5
                    background: Rectangle { radius: 8; color: parent.hovered ? Theme.buttonHover : "transparent" }
                    contentItem: Image { source: parent.modelData.source; mipmap: true }
                    onClicked: if (panel.session.sendChat("&" + modelData.code)) picker.close()
                }
            }
        }
    }
    onVisibleChanged: if (!visible) picker.close()
}
