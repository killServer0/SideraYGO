import QtQuick
import QtQuick.Controls
import "Theme.js" as Theme
import "ChatEmotes.js" as Emotes

Item {
    id: row
    required property var entry
    readonly property var message: Emotes.format(entry.text)
    readonly property bool selfMessage: entry.self === true
    readonly property color accent: entry.side === "own" ? Theme.own
        : entry.side === "opponent" ? Theme.opponent : Theme.link
    height: bubble.y + bubble.height

    // 独立测量未换行的正文，避免气泡宽度与正文换行相互影响。
    Text {
        id: naturalBody
        visible: false
        text: body.text; textFormat: body.textFormat
        font: body.font
    }

    Item {
        id: sender
        width: parent.width * 0.90; height: Math.max(role.implicitHeight, author.implicitHeight)
        x: row.selfMessage ? parent.width - width : 0
        Text {
            id: role
            objectName: "chatSenderRole"
            anchors.right: row.selfMessage ? parent.right : undefined
            anchors.left: row.selfMessage ? undefined : parent.left
            text: row.entry.role; textFormat: Text.PlainText
            font.pixelSize: 13; font.weight: Font.DemiBold; color: row.accent
        }
        Text {
            id: author; objectName: "chatSenderName"
            anchors.left: row.selfMessage ? parent.left : role.right
            anchors.right: row.selfMessage ? role.left : parent.right
            anchors.leftMargin: row.selfMessage ? 0 : 6
            anchors.rightMargin: row.selfMessage ? 6 : 0
            horizontalAlignment: row.selfMessage ? Text.AlignRight : Text.AlignLeft
            text: row.entry.author; textFormat: Text.PlainText
            elide: Text.ElideRight; color: Theme.secondary; font.pixelSize: role.font.pixelSize
        }
    }
    Rectangle {
        id: bubble
        objectName: "chatBubble"
        y: sender.height + 5
        width: Math.min(parent.width * 0.90, Math.ceil(naturalBody.implicitWidth) + 20)
        x: row.selfMessage ? parent.width - width : 0
        height: body.implicitHeight + 16
        radius: 7
        color: row.entry.side === "own" ? Theme.chatOwn
            : row.entry.side === "opponent" ? Theme.chatOpponent : Theme.chatObserver
        Rectangle {
            width: 2; height: Math.min(18, parent.height - 16); radius: 1
            x: row.selfMessage ? parent.width - 2 : 0; y: 8
            color: row.accent
        }
        Text {
            id: body
            objectName: "chatMessageText"
            // 中文字形下方含字体下伸空间，向下补偿 1px，使视觉留白均衡。
            x: 10; y: 9; width: parent.width - 20
            text: row.message.body
            textFormat: row.message.styled ? Text.StyledText : Text.PlainText
            wrapMode: Text.Wrap
            color: Theme.text; font.pixelSize: 16
        }
    }
    Accessible.role: Accessible.StaticText
    Accessible.name: entry.role + "，" + entry.author + "：" + message.label
}
