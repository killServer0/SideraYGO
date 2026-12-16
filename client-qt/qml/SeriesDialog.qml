import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme
import "CardTypes.js" as CardTypes

AnimatedDialog {
    id: dialog
    objectName: "seriesDialog"
    modal: true
    focus: true
    duelPanel: true
    inlineHeading: true
    width: Math.min(840, parent.width - 32)
    height: Math.min(580, parent.height - 32)
    rightClickEnabled: true
    onRightClicked: close()
    property bool searchable: false
    signal seriesRequested(string name, int code)
    property var matches: []
    // 预览使用本地卡库记录，不替换场上正在读的卡片或其效果状态。
    function lookup(name, code) {
        matches = client.deckSearch("", {series:name})
        title = "「" + name + "」"
        results.currentIndex = matches.length ? Math.max(0,matches.findIndex(c => c.code === code)) : -1
        if (!visible) open()
        else Qt.callLater(revealSelection)
    }
    function revealSelection() {
        if (results.currentIndex >= 0) results.positionViewAtIndex(results.currentIndex,ListView.Center)
    }
    onOpened: {
        if (searchable) query.forceActiveFocus()
        else revealSelection()
    }
    onClosed: {
        query.clear()
        matches = []
    }
    ColumnLayout {
        anchors.fill: parent
        spacing: 12
        RowLayout {
            Label {
                text: dialog.title; textFormat: Text.PlainText
                font.pixelSize: 20; font.bold: true; color: Theme.own
            }
            TextField {
                id: query
                objectName: "homeSearchInput"
                visible: dialog.searchable
                Layout.preferredWidth: 360
                placeholderText: "输入卡名或完整卡号"
                selectByMouse: true
                leftPadding: 32; rightPadding: 32
                ControlIcon { x: 9; anchors.verticalCenter: parent.verticalCenter; width: 16; height: width; kind: "search"; ink: Theme.muted }
                IconAction {
                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    text: "清空"; symbol: "close"; iconSize: 15; visible: query.text.length > 0
                    onClicked: { query.clear(); query.forceActiveFocus() }
                }
                font.pixelSize: 15
                background: Rectangle {
                    radius: 8; color: Theme.input
                    border.color: query.activeFocus ? Theme.own : Theme.borderSoft
                }
                onTextChanged: {
                    const term = text.trim()
                    const found = term ? client.search(term) : []
                    // 同名卡及其异画优先，部分匹配沿用卡库顺序。
                    dialog.matches = found.filter(c => c.name === term).concat(found.filter(c => c.name !== term))
                    results.currentIndex = dialog.matches.length ? 0 : -1
                    results.positionViewAtBeginning()
                }
                Keys.onDownPressed: results.incrementCurrentIndex()
                Keys.onUpPressed: results.decrementCurrentIndex()
            }
            Label {
                Layout.fillWidth: true
                text: dialog.searchable && !query.text.trim() ? "" :
                    (dialog.searchable && dialog.matches.length === 100 ? "显示前 " : "") + dialog.matches.length + " 张"
                color: Theme.secondary
            }
            IconAction { symbol: "close"; text: "关闭"; onClicked: dialog.close() }
        }
        RowLayout {
            Layout.fillWidth: true; Layout.fillHeight: true
            visible: !dialog.searchable || results.count > 0
            spacing: 14
            ListView {
                id: results
                objectName: dialog.searchable ? "homeSearchResults" : "seriesResults"
                Layout.preferredWidth: 342; Layout.fillHeight: true
                clip: true
                model: dialog.matches
                spacing: 4
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar {}
                delegate: AbstractButton {
                    id: result
                    required property var modelData
                    required property int index
                    width: results.width - 12; height: 76
                    padding: 6
                    hoverEnabled: true
                    Accessible.name: modelData.name
                    onClicked: results.currentIndex = index
                    background: Rectangle {
                        radius: 7
                        color: result.ListView.isCurrentItem ? Qt.alpha(Theme.own,0.14)
                            : result.hovered ? Theme.buttonHover : Theme.input
                        border.color: result.ListView.isCurrentItem ? Theme.own : "transparent"
                    }
                    contentItem: RowLayout {
                        spacing: 10
                        CardTile {
                            Layout.preferredWidth: 44; Layout.preferredHeight: 63
                            cardData: result.modelData; compact: true; enabled: false
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            Label {
                                Layout.fillWidth: true; Layout.minimumWidth: 0
                                text: result.modelData.name; textFormat: Text.PlainText
                                color: Theme.text; font.pixelSize: 15; font.bold: true
                                wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
                            }
                            Label {
                                text: CardTypes.describe(result.modelData).label + (dialog.searchable ? "  ·  " + result.modelData.code : "")
                                color: Theme.muted; font.pixelSize: 13
                            }
                        }
                    }
                }
            }
            Loader {
                Layout.fillWidth: true; Layout.fillHeight: true
                active: results.currentIndex >= 0 && !!dialog.matches[results.currentIndex]
                sourceComponent: CardInformationPanel {
                    objectName: dialog.searchable ? "homeSearchPreview" : "seriesPreview"
                    inSidebar: true
                    card: dialog.matches[results.currentIndex] || ({})
                    onSeriesRequested: name => {
                        if (dialog.searchable) dialog.seriesRequested(name,card.code)
                        else dialog.lookup(name,card.code)
                    }
                }
            }
            Label {
                Layout.fillWidth: true; visible: !results.count
                text: "卡库中暂无该系列卡片"; color: Theme.muted
            }
        }
        Item {
            visible: dialog.searchable && !results.count
            Layout.fillWidth: true; Layout.fillHeight: true
            Column {
                anchors.centerIn: parent; spacing: 14
                HomeIcon { anchors.horizontalCenter: parent.horizontalCenter; glyph: 7; width: 46; ink: Theme.own }
                Label {
                    text: query.text.trim() ? "没有找到匹配的卡片" : "按卡名或卡号查询"
                    anchors.horizontalCenter: parent.horizontalCenter
                    font.pixelSize: 18; font.bold: true; color: Theme.text
                }
                Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: query.text.trim() ? "试试更短的卡名，或核对卡号" : "选中卡片可查看卡图、卡文和所属系列"
                    color: Theme.secondary; font.pixelSize: 14
                }
            }
        }
    }
}
