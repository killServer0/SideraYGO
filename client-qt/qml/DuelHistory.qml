import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

Rectangle {
    id: history
    required property var messages
    property bool readOnly: false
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
                visible: !history.readOnly && !view.atYEnd && view.count > 0
                Rectangle {
                    visible: view.unread
                    anchors.right: parent.right; anchors.top: parent.top
                    width: 6; height: 6; radius: 3; color: Theme.gold
                }
                onClicked: view.showLatest()
            }
            IconAction {
                objectName: "duelLogButton"
                visible: !history.readOnly
                symbol: "history-expand"; text: "展开记录"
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
            journal: history.messages
            delegate: HistoryEntry {}
        }
    }
}
