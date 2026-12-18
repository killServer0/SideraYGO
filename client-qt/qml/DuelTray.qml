import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme
import "CardGeometry.js" as Geometry

// 浏览和响应各保留一份滚动位置。临时看牌时不改动正在等待提交的候选和顺序。
Control {
    id: tray
    required property var controller
    readonly property alias clockSlot: clockSlot
    property bool browsing: false
    property int player: 0
    property bool grid: false
    property int location: 64
    property bool opened: false
    property var requestSerial
    property var removals: []
    readonly property var request: controller.request
    readonly property bool counters: !browsing && controller.counterRequest
    readonly property bool reveal: !browsing && controller.revealRequest
    readonly property bool selecting: !browsing && controller.cardRequest
    readonly property bool extra: browsing && player === 0 && location === 64
    readonly property var cards: browsing && opened ? controller.pileCards(player, location) : []
    readonly property var choices: browsing && controller.actionRequest && !controller.gallery.opened
        ? controller.options.filter(o => !o.decline && o.relativePlayer === player && o.location === location) : []
    readonly property var groups: {
        if (!browsing || !opened) return []
        const up = [], down = []
        cards.forEach((card, sequence) => {
            const actions = choices.filter(o => o.instance > 0 ? o.instance === card.instance
                : o.sequence === (card.sequence ?? sequence))
            const list = extra && card.faceDown !== false ? down : up
            list.push({card, sequence, actions})
        })
        return [up, down].filter(list => list.length).map(list => ({
            title: list === up ? "表侧表示" : "里侧表示",
            entries: extra ? list.filter(e => e.actions.length).concat(list.filter(e => !e.actions.length)) : list
        }))
    }
    readonly property bool viewOnlyResponse: browsing && controller.chainRequest && !choices.length
    readonly property var entries: {
        if(!opened)return []
        if(browsing)return groups.reduce((all,g) => all.concat(g.entries), [])
        const list=controller.galleryOptions
        // 只折叠我方主卡组中位置明确且不重复的普通检索候选。保留每一张的原始响应序号。
        if(request.message!==15 || !list.length
            || !list.every(o=>o.location===1 && o.relativePlayer===0 && o.code>0 && o.sequence>=0)
            || new Set(list.map(o=>o.sequence)).size!==list.length)return list
        const piles=new Map()
        for(const option of list) {
            if(!piles.has(option.code))piles.set(option.code,Object.assign({},option,{copies:[]}))
            piles.get(option.code).copies.push(option.index)
        }
        const codes=client.deckEditor.sortedCodes(Array.from(piles.keys()))
        return Array.from(codes,code=>piles.get(code))
    }
    readonly property bool sortRequest: selecting && request.message === 25
    readonly property string sourceName: {
        if (!selecting || request.message !== 15 || !entries.length) return ""
        const first = entries[0]
        const name = ({1:"卡组",2:"手牌",16:"墓地",32:"除外",64:"额外卡组"})[first.location]
        if (!name || !entries.every(e=>e.location===first.location && e.relativePlayer===first.relativePlayer))
            return ""
        return (first.relativePlayer ? "对方" : "我方") + name
    }
    readonly property string title: browsing
        ? (player ? "对方" : "我方") + ({16:"墓地",32:"除外",64:player ? "表侧额外" : "额外卡组"})[location]
        : controller.galleryTitle || sourceName || request.title || (controller.actionRequest ? "选择操作" : "选择卡片")
    readonly property string identity: cards.map(c => c.instance).join("/")
    readonly property int chosenCount: counters ? removals.length : controller.selected.length
    readonly property int limit: counters ? request.counterRequired || 0 : request.max || 0
    readonly property color accent: browsing && player ? Theme.opponent : Theme.own
    readonly property bool pending: browsing && controller.gallery.opened
    // 额外卡组保留原卡尺寸。先给末张留出整张宽度，其余牌只占各自露出的部分。
    readonly property bool fitExtra: entries.length > 0 && entries.length <= 15 && !counters
        && (browsing ? location === 64 : entries.every(e => e.location === 64))
    readonly property real gridHeight: Math.max(1,(width-36)/4)*254/177
    readonly property real tileHeight: grid ? Math.min(gridHeight,Math.max(54,(height-10)/2-8))
        : extra ? Math.min(controller.handCardHeight,height-32) : Math.max(48, height - (counters ? 72 : 40))
    readonly property real tileWidth: tileHeight * 177 / 254
    // 表侧、里侧各自保留原顺序。仅在相邻卡可操作状态不同时留出分组间距。
    readonly property var breaks: {
        const result = []
        if (extra) {
            for (let i = 1; i < entries.length; ++i)
                if (!!entries[i-1].actions.length !== !!entries[i].actions.length) result.push(i)
        }
        return result
    }
    readonly property real groupGap: 14
    // 窄窗里限制分组消耗的宽度，避免连锁或多个分组挤掉其他卡的点击范围。
    readonly property real groupStep: {
        if (!breaks.length) return 0
        if (!fitExtra) return tileWidth + groupGap
        const span = Math.max(0, rail.width - 20 - tileWidth)
        const regular = entries.length - 1 - breaks.length
        const reserved = Math.min(tileWidth * 0.32, span / (entries.length - 1))
        return Math.min(tileWidth + groupGap, (span - regular * reserved) / breaks.length)
    }
    function offsetFor(index) {
        if (!breaks.length) return index * stride
        return index * stride + breaks.filter(i => i <= index).length * (groupStep - stride)
    }
    readonly property real stride: {
        if (grid) return tileWidth+6
        if (counters) return 136
        const natural = tileWidth + Geometry.handGap
        if (entries.length < 2) return natural
        const regular = entries.length - 1 - breaks.length
        if (!regular) return groupStep
        const available = (rail.width - 20 - tileWidth - breaks.length * groupStep) / regular
        const minimum = fitExtra ? 1 : tileWidth * (browsing && !extra ? 0.52 : 0.62)
        return Math.min(natural, Math.max(minimum, available))
    }
    visible: opened
    padding: 0
    background: null
    // 以完全展开的牌宽决定留白，不依赖滚动区的实际步长。长列表自动用满整行。
    readonly property real naturalWidth: entries.length * (counters ? 136 : tileWidth + Geometry.handGap)
        + breaks.length * (groupGap - Geometry.handGap)
    readonly property real spare: Math.max(0,width-prompt.width-actions.width-naturalWidth-64)
    function open(instance = 0) {
        requestSerial = request.serial
        removals = []
        opened = true
        Qt.callLater(position, instance)
    }
    function close() { opened = false }
    function position(instance) {
        if (!opened) return
        rail.cancelFlick()
        const last = Math.max(0, rail.contentWidth - rail.width)
        const i = instance ? entries.findIndex(e => e.card?.instance === instance) : -1
        if (grid) {
            const focus = i < 0 ? entries.findIndex(e=>e.card?.targetSources?.length) : i
            const row = Math.floor(focus / 4)
            rail.contentY = Math.max(0, Math.min(rail.contentHeight-rail.height,
                focus < 0 ? rail.contentHeight : row*(tileHeight+8)+(tileHeight-rail.height)/2))
            return
        }
        rail.contentX = i >= 0 ? Math.min(last, Math.max(0, offsetFor(i) + (tileWidth-rail.width)/2))
                              : browsing && !extra ? last : 0
    }
    onIdentityChanged: if (opened && browsing) Qt.callLater(position, 0)
    function undoCounter() { removals = removals.slice(0,-1) }
    function adjust(i, delta) {
        if (!counters || requestSerial !== request.serial) return
        const next = removals.slice()
        if (delta > 0) next.push(i)
        else if (next.includes(i)) next.splice(next.lastIndexOf(i), 1)
        removals = next
        if (next.length === limit)
            controller.session.answerCounters(requestSerial, entries.map((_,j) => next.filter(k => k===j).length))
    }
    function activate(entry, anchor) {
        if (requestSerial !== request.serial || !visible || counters || reveal) return
        if(entry.copies) {
            const next=entry.copies.find(i=>!controller.selected.includes(i))
            if(next!==undefined)controller.toggle(next,anchor)
            else controller.toggle(entry.copies[entry.copies.length-1],anchor)
            return
        }
        if (controller.chainAsking) return
        const actions = browsing ? entry.actions : entry.choices || [entry]
        if (actions.length > 1 || (controller.actionRequest && actions.length
                && (controller.chainRequest || actions[0].action==="发动效果"))) controller.activateOptions(actions, anchor)
        else if (controller.actionRequest && actions.length) controller.send(actions[0].index, requestSerial)
        else if (selecting) controller.toggle(entry.index,anchor)
        else if (browsing && entry.card?.instance && !extra) client.activateCard(entry.card.instance)
    }
    contentItem: Item {
        Column {
            id: prompt
            visible: !tray.grid
            width: tray.browsing && tray.fitExtra ? 114 : Math.min(178, Math.max(114, tray.width * 0.108))
            x: tray.controller.chainInset ? 0 : tray.spare/2
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            Item {
                id: clockSlot
                anchors.horizontalCenter: parent.horizontalCenter
                visible: children.length > 0
                width: Math.min(108, parent.width - 12); height: width * 0.36
            }
            FontMetrics { id: titleFont; font.pixelSize: 24; font.bold: true }
            Label {
                width: parent.width - 12; x: 6
                text: tray.title; color: Theme.text
                readonly property bool singleLine: titleFont.advanceWidth(text) <= width * 1.5
                font.pixelSize: singleLine ? 24 : 20; font.bold: true
                fontSizeMode: singleLine ? Text.HorizontalFit : Text.FixedSize
                minimumPixelSize: 16
                wrapMode: singleLine ? Text.NoWrap : Text.Wrap
                maximumLineCount: hint.visible ? 2 : 3; elide: Text.ElideRight
                horizontalAlignment: Text.AlignHCenter
                textFormat: Text.PlainText
                HoverHandler { id: titleHover }
                ToolTip.visible: truncated && titleHover.hovered
                ToolTip.text: text
            }
            Label {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: tray.selecting || tray.counters ? tray.chosenCount + " / " + tray.limit : tray.entries.length + " 张"
                color: tray.accent; font.pixelSize: 26; font.bold: true
                fontSizeMode: Text.HorizontalFit; minimumPixelSize: 18
            }
            Label {
                id: hint
                width: parent.width - 12; x: 6
                readonly property string error: tray.browsing ? "" : tray.controller.session.error || ""
                text: error || (tray.pending ? "临时查看" : !tray.selecting ? ""
                    : tray.request.requiredCards?.length ? "必选 " + tray.request.requiredCards.map(c=>c.label).join("、")
                    : tray.sortRequest ? "依次点选" : tray.sourceName
                    ? "选择 " + (tray.request.min === tray.limit ? tray.limit : tray.request.min + "–" + tray.limit) + " 张" : "")
                visible: !!text
                font.pixelSize: 16
                textFormat: Text.PlainText; color: error ? Theme.error : Theme.secondary
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
                HoverHandler { id: hintHover }
                ToolTip.visible: truncated && hintHover.hovered
                ToolTip.text: text
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 4
                Repeater {
                    model: (tray.selecting || tray.counters) && tray.limit > 1 && tray.limit <= 6 ? tray.limit : 0
                    Rectangle {
                        required property int index
                        width: 13; height: 3; radius: 1
                        color: index < tray.chosenCount ? tray.accent : Theme.border
                    }
                }
            }
        }
        Rectangle {
            visible: !tray.grid
            anchors.left: prompt.right; anchors.verticalCenter: parent.verticalCenter
            width: 1; height: parent.height*0.72
            gradient: Gradient {
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 0.5; color: tray.accent }
                GradientStop { position: 1; color: "transparent" }
            }
        }
        Flickable {
            id: rail
            objectName: "galleryGrid"
            anchors.left: tray.grid ? parent.left : prompt.right
            anchors.right: tray.grid ? parent.right : actions.left
            anchors.top: parent.top; anchors.bottom: parent.bottom
            anchors.margins: 5
            contentWidth: tray.grid || tray.fitExtra ? width : Math.max(width, 20 + tray.offsetFor(tray.entries.length-1) + (tray.counters ? tray.stride : tray.tileWidth))
            contentHeight: tray.grid ? Math.max(height,Math.ceil(tray.entries.length/4)*(tray.tileHeight+8)) : height
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            onContentXChanged: if(tray.controller.pickedTile?.inChoiceTray)tray.controller.pickedTile=null
            flickableDirection: tray.grid ? Flickable.VerticalFlick : Flickable.HorizontalFlick
            ScrollBar.vertical: ScrollBar { policy: tray.grid ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff }
            ScrollBar.horizontal: ScrollBar { policy: rail.contentWidth > rail.width ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff }
            WheelHandler {
                enabled: !tray.grid
                target: null
                orientation: Qt.Vertical
                onWheel: event => {
                    rail.cancelFlick()
                    rail.contentX = Math.max(0, Math.min(rail.contentWidth-rail.width, rail.contentX -
                        (event.pixelDelta.y || event.angleDelta.y*tray.stride/120)))
                    event.accepted = true
                }
            }
            Item { id: waves; z: 1000; enabled: false; width: rail.contentWidth; height: rail.height }
            Repeater {
                model: tray.entries.length
                delegate: Item {
                    id: slot
                    required property int index
                    readonly property var entry: tray.entries[index] || ({})
                    readonly property bool playable: !!entry.actions?.length
                    readonly property real exposedWidth: index === tray.entries.length-1 ? tile.width
                        : Math.min(tile.width, tray.breaks.includes(index+1) ? tray.groupStep : tray.stride)
                    readonly property int order: tray.controller.selected.indexOf(entry.index)
                    readonly property int picked: entry.copies?.filter(i=>tray.controller.selected.includes(i)).length || 0
                    x: tray.grid ? (index%4)*rail.width/4+(rail.width/4-tray.tileWidth)/2 : Math.max(10,(rail.width-tray.naturalWidth)/2) + tray.offsetFor(index)
                    y: tray.grid ? Math.floor(index/4)*(tray.tileHeight+8) : tray.counters ? 12 : (rail.height - height) / 2 - 2
                    width: tray.counters ? tray.stride : tray.tileWidth
                    height: tray.tileHeight
                    z: tile.hovered || tile.actionMenuOpen ? 500 : tile.related || tile.effectActive ? 200 + index : index
                    Item {
                        id: wave
                        parent: waves
                        x: slot.x + tile.x; y: slot.y
                        width: tile.width; height: tile.height
                    }
                    CardTile {
                        id: tile
                        readonly property bool inChoiceTray: tray.selecting
                        objectName: tray.extra ? "extraDeckCard-" + slot.entry.sequence
                            : tray.browsing ? "card-" + (cardData.instance || 0) : "galleryCard-" + (slot.entry.index ?? slot.index)
                        width: tray.tileWidth; height: tray.tileHeight
                        anchors.horizontalCenter: parent.horizontalCenter
                        compact: true
                        cardData: tray.browsing ? slot.entry.card || ({empty:true})
                            : slot.entry.code ? client.cardInfo(slot.entry.code)
                            : ({code:0,kind:"hidden",name:"未公开卡片",known:false})
                        backIndex: Theme.backIndex(tray.browsing ? tray.player : slot.entry.relativePlayer,
                            tray.browsing ? tray.location : slot.entry.location, cardData)
                        knownBackAmount: tray.extra ? 0 : Theme.showsKnownBack(cardData,false) ? 1 : 0
                        chosen: tray.selecting && (slot.order >= 0 || slot.entry.alreadySelected === true)
                        activatable: slot.playable
                        extraRimWidth: tray.extra && slot.playable ? slot.exposedWidth : 0
                        waveSurface: wave
                        targetHint: tray.controller.targetHints.find(h=>h.instance===cardData.instance) || null
                        previewByCode: !tray.browsing || tray.extra
                        previewContext: tray.extra ? {player:tray.player, instance:cardData.instance || 0}
                            : !tray.browsing && [0,1].includes(slot.entry.relativePlayer)
                            ? {player:slot.entry.relativePlayer, instance:slot.entry.instance || 0} : null
                        ToolTip.text: (slot.entry.description || slot.entry.label || cardData.name || "")
                            + (slot.entry.copies ? "\n可选 "+slot.entry.copies.length+" 张，已选 "+slot.picked+" 张" : "")
                        containmentMask: QtObject {
                            function contains(point: point): bool {
                                return point.x>=0 && point.y>=0 && point.y<tile.height && point.x<slot.exposedWidth
                            }
                        }
                        property var pressedEntry
                        onPressed: pressedEntry = slot.entry
                        onClicked: if (pressedEntry === slot.entry) tray.activate(slot.entry,tile)
                        Label {
                            objectName: tray.sortRequest ? "sortOrder" : "copyCount"
                            visible: !!slot.entry.copies || (tray.sortRequest && slot.order >= 0)
                            x: 3; anchors.bottom: parent.bottom; anchors.bottomMargin: 4
                            text: tray.sortRequest ? String(slot.order + 1)
                                : (slot.picked ? slot.picked+"/" : "×")+(slot.entry.copies?.length || 0)
                            color: tile.chosen ? Theme.primaryInk : Theme.text
                            font.pixelSize: 14; font.bold: true
                            padding: 2; leftPadding: 5; rightPadding: 5
                            background: Rectangle { radius: 3; color: tile.chosen ? Theme.selected : "#ed061a25" }
                        }
                    }
                    Row {
                        visible: tray.counters
                        anchors.top: tile.bottom; anchors.topMargin: 6
                        anchors.horizontalCenter: parent.horizontalCenter
                        readonly property int amount: tray.removals.filter(i => i===slot.index).length
                        UiButton {
                            width: 32; height: 30; text: "−"
                            background: DockFace {}
                            enabled: parent.amount>0
                            onClicked: tray.adjust(slot.index,-1)
                        }
                        Label {
                            width: 58; height: 30; text: parent.amount + "/" + (slot.entry.available || 0)
                            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                        }
                        UiButton {
                            objectName: tray.counters ? "counterPlus-"+slot.index : ""; width: 32; height: 30; text: "+"
                            background: DockFace {}
                            enabled: parent.amount < slot.entry.available
                            onClicked: tray.adjust(slot.index,1)
                        }
                    }
                }
            }
        }
        Column {
            id: actions
            visible: !tray.grid
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            anchors.rightMargin: tray.controller.chainInset ? tray.spare : tray.spare/2
            width: tray.browsing && tray.fitExtra && !tray.pending ? 76 : 116
            spacing: 7
            UiButton {
                id: primaryAction
                objectName: "trayPrimary"
                width: actions.width - 12; height: 39
                font.pixelSize: 18; font.weight: Font.DemiBold
                primary: !tray.browsing && !tray.counters && !tray.sortRequest
                background: DockFace { primary: parent.primary }
                visible: tray.browsing || tray.reveal || tray.counters || (tray.selecting && tray.request.message !== 26
                    && !(tray.request.message === 15 && tray.request.min === 1 && tray.limit === 1))
                enabled: tray.browsing || tray.reveal || (tray.counters || tray.sortRequest ? !!tray.chosenCount : tray.controller.canConfirm)
                text: tray.pending ? "返回选卡" : tray.browsing ? "收起" : tray.reveal ? "确定" : tray.counters || tray.sortRequest ? "撤回" : "确认选择"
                onClicked: {
                    if (tray.browsing) tray.close()
                    else if (tray.requestSerial === tray.request.serial) {
                        if (tray.reveal) tray.controller.send(0, tray.requestSerial)
                        else if (tray.counters) tray.undoCounter()
                        else if (tray.sortRequest) tray.controller.selected = tray.controller.selected.slice(0,-1)
                        else tray.controller.confirm()
                    }
                }
            }
            UiButton {
                width: actions.width - 12; height: 36
                font.pixelSize: 17
                background: DockFace {}
                visible: tray.selecting && tray.request.cancelable === true || tray.counters
                enabled: !tray.counters || !!tray.chosenCount
                text: tray.counters ? "重置" : tray.request.cancelLabel || "取消"
                onClicked: if (tray.counters) tray.removals = []; else tray.controller.cancelSelection()
            }
            IconAction {
                objectName: "trayClear"
                anchors.horizontalCenter: primaryAction.horizontalCenter
                visible: tray.selecting && tray.request.message !== 26 && tray.limit > 1
                enabled: tray.chosenCount > 0
                symbol: "reset"; text: "清空"
                onClicked: tray.controller.selected = []
            }
        }
    }
}
