import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme
import "ChatEmotes.js" as Emotes

Item {
    id: panel
    property url ownAvatar
    property url opponentAvatar
    required property var session
    property real contentScale: 1
    property var entries: session.chatEntries
    property string notice: session.chatNotice
    Rectangle {
        x: 12; y: -1; width: parent.width - 24; height: 1
        color: Theme.glassLine
    }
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
        Item {
            visible: panel.notice.length > 0
            Layout.fillWidth: true
            implicitHeight: Math.ceil(noticeFont.lineSpacing) + 6
            FontMetrics { id: noticeFont; font: noticeText.font }
            Flickable {
                id: noticeView; objectName: "chatNoticeView"
                anchors.fill: parent; anchors.margins: 2
                clip: true; boundsBehavior: Flickable.StopAtBounds
                contentHeight: noticeText.height
                interactive: contentHeight > height
                ScrollBar.vertical: ScrollBar { policy: noticeView.interactive ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff }
                Text {
                    id: noticeText; objectName: "chatSystemText"
                    x: 7; width: parent.width - 14
                    height: Math.max(implicitHeight, noticeView.height)
                    verticalAlignment: Text.AlignVCenter
                    text: panel.notice; textFormat: Text.PlainText; wrapMode: Text.Wrap
                    color: Theme.chatNotice; font.pixelSize: 13
                    horizontalAlignment: Text.AlignHCenter
                    onTextChanged: {
                        noticeView.cancelFlick()
                        noticeView.contentY = 0
                    }
                }
            }
        }
        HistoryList {
            firstSerial: panel.session.chatOffset || 0
            id: chatMessages; objectName: "chatMessages"
            Layout.fillWidth: true; Layout.fillHeight: true
            spacing: 5
            model: panel.entries
            delegate: Item {
                id: line
                readonly property alias message: bubbleRow.message
                required property int index
                required property var modelData
                readonly property var prior: index > 0 ? panel.entries[index - 1] : null
                // 按座位归组，不能把同名玩家或匿名观战者的消息合并。
                readonly property bool continuation: !!prior && modelData.side !== "observer"
                    && modelData.seat !== undefined && modelData.seat === prior.seat
                    && modelData.self === prior.self && modelData.author === prior.author && modelData.side === prior.side
                readonly property real gutter: 38
                width: ListView.view.width - 8
                height: bubbleRow.y + bubbleRow.height
                AccountAvatar {
                    objectName: "chatAvatar"
                    visible: !line.continuation
                    width: 30; height: width; cornerRadius: 5
                    y: bubbleRow.y
                    x: bubbleRow.selfMessage ? line.width - width : 0
                    lookupEnabled: false
                    sharedSource: line.modelData.side === "own" ? panel.ownAvatar
                        : line.modelData.side === "opponent" ? panel.opponentAvatar : ""
                }
                ChatMessage {
                    id: bubbleRow
                    width: line.width - line.gutter
                    x: selfMessage ? 0 : line.gutter
                    y: !line.continuation && line.index > 0 ? 6 : 0
                    entry: line.modelData
                    continuation: line.continuation
                }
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
                    radius: 6; color: "#59071523"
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
