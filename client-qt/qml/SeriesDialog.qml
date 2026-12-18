import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

AnimatedDialog {
    id: dialog
    objectName: "seriesDialog"
    modal: true
    focus: true
    duelPanel: true
    inlineHeading: true
    readonly property bool browsing: searchable && !query.text.trim()
    readonly property int historyHeight: opponent.implicitHeight + own.implicitHeight
        + (opponent.codes.length && own.codes.length ? 12 : 0)
    readonly property int browseHeight: 76 + (historyHeight ? historyHeight + 12 : 0)
    width: Math.min(840, parent.width - 32)
    height: Math.min(browsing ? browseHeight : searchable && !matches.length ? 140 : 580, parent.height - 32)
    // 展开结果时固定输入框，清空后回到原处。
    y: presentationCenter.y - Math.min(parent.height - 32, searchable ? Math.max(580,browseHeight) : 580) / 2
    rightClickEnabled: true
    onRightClicked: close()
    property bool searchable: false
    signal seriesRequested(string name, int code)
    property var matches: []
    // 卡名相同且指向同一原卡才合并，卡号直查仍只显示命中的卡。
    function groupPrints(rows) {
        const groups = new Map(), list = []
        for (const card of rows) {
            const key = JSON.stringify([card.name,card.alias || card.code,!!card.mentioned])
            if (!groups.has(key)) {
                const entry = Object.assign({},card,{prints:[]})
                groups.set(key,entry)
                list.push(entry)
            }
            groups.get(key).prints.push(card)
        }
        return list
    }
    readonly property var rows: searchable ? groupPrints(matches) : matches
    readonly property var chosen: rows[results.currentIndex]
    property int printIndex: 0
    onMatchesChanged: printIndex = 0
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
            SearchInput {
                id: query
                objectName: "homeSearchInput"
                clearName: "clearHomeSearch"
                visible: dialog.searchable
                Layout.fillWidth: true; Layout.leftMargin: 12; Layout.rightMargin: 8
                placeholderText: "输入卡名"
                font.pixelSize: 15
                onTextChanged: {
                    const term = text.trim()
                    dialog.matches = term ? client.search(term) : []
                    results.currentIndex = dialog.matches.length ? 0 : -1
                    results.positionViewAtBeginning()
                }
                Keys.onDownPressed: event => { event.accepted = !inputMethodComposing; if (event.accepted) results.incrementCurrentIndex() }
                Keys.onUpPressed: event => { event.accepted = !inputMethodComposing; if (event.accepted) results.decrementCurrentIndex() }
            }
            Label {
                objectName: "searchResultCount"
                visible: !dialog.searchable || dialog.rows.length > 0
                Layout.fillWidth: !dialog.searchable
                Layout.preferredWidth: 92
                horizontalAlignment: dialog.searchable ? Text.AlignHCenter : Text.AlignLeft
                text: (dialog.searchable && dialog.matches.length === 100 ? "显示前 " : "") + dialog.rows.length + " 张"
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
                model: dialog.rows
                onCurrentIndexChanged: dialog.printIndex = 0
                spacing: 4
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar {}
                delegate: CardSearchResult {
                    required property int index
                    showFacts: dialog.searchable
                    groupStart: !!modelData.mentioned && !dialog.rows[index-1]?.mentioned
                    selected: ListView.isCurrentItem
                    onClicked: results.currentIndex = index
                }
            }
            Loader {
                Layout.fillWidth: true; Layout.fillHeight: true
                active: results.currentIndex >= 0 && !!dialog.chosen
                sourceComponent: CardInformationPanel {
                    objectName: dialog.searchable ? "homeSearchPreview" : "seriesPreview"
                    inSidebar: true
                    card: dialog.chosen?.prints?.[dialog.printIndex] || dialog.chosen || ({})
                    printCount: dialog.chosen?.prints?.length || 1
                    printNumber: dialog.printIndex + 1
                    onChangePrint: delta => dialog.printIndex = (dialog.printIndex + delta + printCount) % printCount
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
        Flickable {
            visible: dialog.browsing && dialog.historyHeight>0
            Layout.fillWidth: true; Layout.fillHeight: true; Layout.minimumHeight: 0
            contentHeight: dialog.historyHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar {}
            PublicCardGrid {
                id: opponent
                objectName: "recentOpponent"
                width: parent.width
                title: "对方最近公开"
                codes: dialog.visible && dialog.searchable ? client.session.recentOpponentCards : []
                onSeriesRequested: name => dialog.seriesRequested(name,selectedCode)
            }
            PublicCardGrid {
                id: own
                objectName: "recentOwn"
                y: opponent.height ? opponent.height+12 : 0
                width: parent.width
                title: "我方最近公开"
                accent: Theme.own
                codes: dialog.visible && dialog.searchable ? client.session.recentOwnCards : []
                onSeriesRequested: name => dialog.seriesRequested(name,selectedCode)
            }
        }
        Label {
            visible: dialog.searchable && !dialog.browsing && !results.count
            Layout.fillWidth: true; Layout.fillHeight: true
            text: "没有找到匹配的卡片"
            color: Theme.secondary
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
    }
}
