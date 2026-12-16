import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

Rectangle {
    id: history
    required property var messages
    signal expand()
    color: Theme.surface(Window.window)
    radius: 15
    border.color: Theme.border

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 6
        RowLayout {
            Rectangle { implicitWidth: 3; implicitHeight: 15; radius: 1; color: Theme.own }
            Label { text: "对局记录"; color: Theme.text; font.pixelSize: 17; font.bold: true }
            Item { Layout.fillWidth: true }
            IconAction {
                objectName: "duelLogButton"
                symbol: "log"; text: "展开记录"
                Layout.preferredWidth: 28; Layout.preferredHeight: 28
                onClicked: history.expand()
            }
        }
        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.borderSoft }
        ListView {
            id: view
            objectName: "historyEntries"
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: history.messages
            ScrollBar.vertical: ScrollBar {}
            // 模型整批刷新时保留正在回看的行。
            property real savedOffset: -1
            onMovementEnded: savedOffset = atYEnd ? -1 : contentY - originY
            onModelChanged: Qt.callLater(restore)
            onHeightChanged: Qt.callLater(restore)
            function restore() {
                if (moving) return
                if (savedOffset < 0 || savedOffset >= contentHeight - height) {
                    savedOffset = -1
                    positionViewAtEnd()
                } else contentY = originY + savedOffset
            }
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
            IconAction {
                parent: view
                anchors.right: parent.right; anchors.bottom: parent.bottom
                symbol: "latest"; text: "最新"
                visible: !view.atYEnd && view.count > 0
                onClicked: { view.savedOffset = -1; view.positionViewAtEnd() }
            }
        }
    }
}
