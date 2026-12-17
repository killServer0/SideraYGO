import "Theme.js" as Theme
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

AnimatedDialog {
    id: dialog
    objectName: "practiceOpeningDialog"
    title: "自定义起手练习"
    modal: true
    inlineHeading: true
    topPadding: 2
    width: Math.min(parent.width - 32, Math.round(height * 1.16))

    property var cards: []
    property var extraCards: []
    property var sideCards: []
    readonly property var sections: [
        {name:"主卡组", cards:cards}, {name:"额外卡组", cards:extraCards}, {name:"副卡组", cards:sideCards}
    ]
    property var selected: []
    readonly property int maxOpening: 20
    property string actionError: ""
    property string movingId: ""
    property var movingCard: null
    readonly property string validationError: cards.length < 5 ? "主卡组至少 5 张" : cards.length > 60 ? "主卡组最多 60 张"
        : extraCards.length > 15 ? "额外卡组最多 15 张" : sideCards.length > 15 ? "副卡组最多 15 张" : ""

    onAboutToShow: {
        const current = client.session.practiceMode ? client.engine.currentPracticeDeck() : null
        const deck = current ? null : client.deckEditor.sections
        const copy = zone => {
            const source = current ? current[["main","extra","side"][zone]].map(code=>client.cardInfo(code)) : deck[zone].cards
            return source.map((card,i) => Object.assign({},card,{practiceId:zone+"-"+i}))
        }
        cards = copy(0)
        extraCards = copy(1)
        sideCards = copy(2)
        // 同名卡按实际副本逐张匹配，只修改本次练习的临时牌表。
        const remaining = current ? client.engine.openingCodes.slice() : []
        selected = cards.filter(card=>{
            const i=remaining.indexOf(card.code)
            if(i<0)return false
            remaining.splice(i,1)
            return true
        }).map(card=>card.practiceId)
        actionError = ""
    }
    onClosed: {
        if (movingCard) movingCard.destroy()
        movingCard = null
        movingId = ""
    }
    function toggle(zone, index) {
        if (movingId || zone === 1) return
        const card = sections[zone].cards[index]
        if (!card || Theme.extraDeckType(card)) return
        const id = card.practiceId
        if (selected.includes(id)) selected = selected.filter(key => key !== id)
        else {
            if (selected.length >= maxOpening) return
            if (zone === 2 && !grid.moveCard(zone,index,0)) return
            selected = selected.concat([id])
        }
        actionError = ""
    }
    function move(from, index, to, before = -1) {
        if (movingId) return false
        const source = sections[from].cards.slice()
        const card = source[index]
        if (!card) return false
        if (to !== 2 && (to === 1) !== Theme.extraDeckType(card)) {
            actionError = to === 1 ? "这张卡属于主卡组" : "这张卡属于额外卡组"
            return false
        }
        const entry = grid.cardAt(from,index)
        const origin = entry.mapToItem(Overlay.overlay,0,0)
        const destination = from === to ? source : sections[to].cards.slice()
        source.splice(index,1)
        if (from === to && before > index) --before
        const position = before < 0 ? destination.length : Math.min(before,destination.length)
        destination.splice(position,0,card)
        movingId = card.practiceId
        movingCard = moveVisual.createObject(Overlay.overlay,{cardData:card,startX:origin.x,startY:origin.y,startWidth:entry.width})
        const zones = [cards,extraCards,sideCards]
        zones[from] = source
        zones[to] = destination
        cards = zones[0]
        extraCards = zones[1]
        sideCards = zones[2]
        actionError = ""
        if (to === 2) selected = selected.filter(id => id !== card.practiceId)
        const target = grid.cardAt(to,position)
        const end = target.mapToItem(Overlay.overlay,0,0)
        movingCard.endX = end.x
        movingCard.endY = end.y
        movingCard.endWidth = target.width
        movingCard.begin()
        return true
    }
    function practiceDeck() {
        const codes = list => list.map(card => card.code)
        return {main:codes(cards),extra:codes(extraCards),side:codes(sideCards)}
    }
    Component {
        id:moveVisual
        CardTile {
            id:flight;objectName:"practiceTransferAnimation";z:10000;enabled:false;showName:false;compact:true
            property real startX:0;property real startY:0;property real startWidth:0
            property real endX:startX;property real endY:startY;property real endWidth:startWidth
            property real progress:0
            x:startX+(endX-startX)*progress;y:startY+(endY-startY)*progress
            width:startWidth+(endWidth-startWidth)*progress;height:width*254/177
            function begin(){travel.start()}
            NumberAnimation {id:travel;target:flight;property:"progress";from:0;to:1;duration:280;easing.type:Easing.InOutCubic
                onFinished:{dialog.movingId="";dialog.movingCard=null;flight.destroy()}}
        }
    }
    Item { id: floatingCards; anchors.fill: parent; z: 1 }
    ColumnLayout {
        anchors.fill: parent
        spacing: 10
        RowLayout {
            Layout.fillWidth: true
            spacing: 16
            Label { text: dialog.title; color: Theme.text; font.pixelSize: 18; font.bold: true }

            Item { Layout.fillWidth: true }
        }
        DeckEditorGrid {
            id: grid
            Layout.fillWidth: true; Layout.fillHeight: true
            Layout.minimumHeight: 0
            editor: client.deckEditor
            opening: dialog
            dragLayer: floatingCards
            enabled: !dialog.movingId
            onInspect: card => client.inspectCode(card.code)
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            IconAction { symbol: "reset"; caption: true; text: "清空起手"; enabled: dialog.selected.length>0; onClicked: dialog.selected=[] }
            Label {
                Layout.fillWidth: true
                text: dialog.actionError || dialog.validationError
                color: Theme.error
                textFormat: Text.PlainText; elide: Text.ElideRight
                HoverHandler { id: hintHover }
                ToolTip.visible: truncated && hintHover.hovered
                ToolTip.text: text
            }
            UiButton { text: "取消"; onClicked: dialog.close() }
            UiButton {
                objectName: "practiceOpeningRandom"; text: "随机起手"
                visible: client.session.practiceMode
                enabled: !dialog.validationError && !dialog.movingId && !client.engine.busy
                onClicked: {
                    if (client.engine.startPractice(dialog.practiceDeck())) dialog.close()
                    else dialog.actionError = client.engine.error
                }
            }
            UiButton {
                objectName: "practiceOpeningConfirm"; text: "开始练习"; primary: true
                enabled: dialog.selected.length>0 && dialog.selected.length<=dialog.maxOpening && !dialog.validationError && !dialog.movingId && !client.engine.busy
                onClicked: {
                    const opening = dialog.cards.filter(card => dialog.selected.includes(card.practiceId)).map(card => card.code)
                    if (client.engine.startCustomPractice(dialog.practiceDeck(),opening)) dialog.close()
                    else dialog.actionError = client.engine.error
                }
            }
        }
    }
}
