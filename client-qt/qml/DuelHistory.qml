import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

Rectangle {
    id: history
    required property var messages
    property int messageOffset: 0
    signal expand()
    color: Theme.surface(Window.window)
    radius: 15
    border.color: Theme.border

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 6
        RowLayout {
            spacing: 3
            Rectangle { implicitWidth: 3; implicitHeight: 15; radius: 1; color: Theme.own }
            Label { text: "对局记录"; color: Theme.text; font.pixelSize: 17; font.bold: true }
            Item { Layout.fillWidth: true }
            IconAction {
                objectName: "historyLatest"
                symbol: "latest"; text: "回到最新记录"
                Layout.preferredWidth: 28; Layout.preferredHeight: 28
                visible: !view.atYEnd && view.count > 0
                Rectangle {
                    visible: view.unread
                    anchors.right: parent.right; anchors.top: parent.top
                    width: 6; height: 6; radius: 3; color: Theme.gold
                }
                onClicked: view.showLatest()
            }
            IconAction {
                objectName: "duelLogButton"
                symbol: "log"; text: "展开记录"
                Layout.preferredWidth: 28; Layout.preferredHeight: 28
                onClicked: history.expand()
            }
        }
        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.borderSoft }
        HistoryList {
            firstSerial: history.messageOffset || 0
            id: view
            objectName: "historyEntries"
            Layout.fillWidth: true
            Layout.fillHeight: true
            model: history.messages
            delegate: Item {
                id: row
                required property string modelData
                readonly property var turn: /^G(\d+) · T(\d+)$/.exec(modelData)
                readonly property string side: /^(我方|对方)/.test(modelData) ? modelData.slice(0, 2) : ""
                width: view.width - 6
                height: Math.max(39, line.implicitHeight + 16)
                Rectangle {
                    anchors.fill: parent; anchors.topMargin: 3; anchors.bottomMargin: 3
                    visible: !!row.turn; radius: 5; color: Qt.alpha(Theme.own, 0.09)
                }
                Text {
                    id: who
                    x: 4; y: line.y
                    text: row.side
                    font.pixelSize: line.font.pixelSize
                    font.bold: true
                    color: row.side === "我方" ? Theme.own : Theme.opponent
                }
                Text {
                    id: line
                    x: row.side ? who.x + who.width + 5 : 5
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - x - 2
                    text: row.turn ? "第 " + row.turn[1] + " 局   第 " + row.turn[2] + " 回合" : row.modelData.slice(row.side.length)
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    color: row.turn ? Theme.own : Theme.text
                    font.pixelSize: 14
                    font.bold: !!row.turn
                }
            }
        }
    }
}
