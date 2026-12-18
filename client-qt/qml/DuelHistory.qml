import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

Rectangle {
    id: history
    required property var messages
    property bool readOnly: false
    property var interaction
    readonly property alias browserHost: browserArea
    readonly property var pile: interaction?.browser || null
    readonly property bool browsing: !!pile?.opened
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
            UiButton {
                objectName: "historyTab"
                flat: true; highlighted: !history.browsing
                text: history.interaction ? "记录" : "对局记录"
                Layout.preferredHeight: 30
                onClicked: history.pile?.close()
            }
            UiButton {
                objectName: "graveTab"
                visible: !!history.interaction
                flat: true; highlighted: history.browsing
                text: history.browsing && history.pile.location === 32 ? "除外" : "墓地"
                Layout.preferredHeight: 30
                onClicked: history.interaction.browseZone(history.browsing ? 1-history.pile.player : 0,
                                                         history.browsing ? history.pile.location : 16)
            }
            Label {
                visible: history.browsing
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignRight
                text: history.browsing ? history.pile.title + "  " + history.pile.cards.length : ""
                color: history.pile?.accent || Theme.text
                font.pixelSize: 15
            }
            Item {
                visible: !history.browsing
                Layout.fillWidth: true
                implicitHeight: 22
                readonly property var context: history.messages[view.readingIndex<0 ? history.messages.length-1 : view.readingIndex]
                Text {
                    anchors.centerIn: parent
                    visible: !!parent.context?.turn && implicitWidth<=parent.width
                    color: (parent.context?.turnSide ?? parent.context?.side) ? Theme.opponent : Theme.own
                    font.pixelSize: parent.width<120 ? 11 : 12
                    text: {
                        const r=parent.context
                        if(!r?.turn)return ""
                        const phase=(r.phaseName || "").replace("阶段","").trim()
                        const who=(r.turnSide ?? r.side) ? "对方" : "我方"
                        if(parent.width<77)return "第"+r.turn+"回合"
                        const turn="第"+r.turn+"回合·"+who
                        return phase && parent.width>=99 ? turn+" | "+phase : turn
                    }
                }
            }
            IconAction {
                objectName: "historyLatest"
                symbol: "latest"; text: "回到最新记录"
                Layout.preferredWidth: 24; Layout.preferredHeight: 28
                visible: !history.browsing && !history.readOnly && !view.atYEnd && view.count > 0
                Rectangle {
                    visible: view.unread
                    anchors.right: parent.right; anchors.top: parent.top
                    width: 6; height: 6; radius: 3; color: Theme.gold
                }
                onClicked: view.showLatest()
            }
            IconAction {
                objectName: "duelLogButton"
                visible: !history.browsing && !history.readOnly
                symbol: "history-expand"; text: "展开记录"
                Layout.preferredWidth: 24; Layout.preferredHeight: 28
                onClicked: history.expand()
            }
        }
        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.borderSoft }
        Item {
            id: browserArea
            visible: history.browsing
            Layout.fillWidth: true; Layout.fillHeight: true
        }
        HistoryList {
            visible: !history.browsing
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
