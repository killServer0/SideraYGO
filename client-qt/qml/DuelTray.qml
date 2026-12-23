import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme
import "CardGeometry.js" as Geometry
import "CardRim.js" as Rim

// 浏览和响应各保留一份滚动位置。临时看牌时不改动正在等待提交的候选和顺序。
Control {
    id: tray
    required property var controller
    property bool browsing: false
    property int player: 0
    property int location: 64
    property bool opened: false
    property var requestSerial
    readonly property var request: controller.request
    readonly property bool reveal: !browsing && controller.revealRequest
    readonly property bool selecting: !browsing && controller.cardRequest
    readonly property bool extra: browsing && (player === 0 || client.session.takeoverMode) && location === 64
    readonly property bool mainDeck: browsing && opened && location === 1
    readonly property bool replayDeck: mainDeck && client.session.replayMode
    readonly property var remaining: {
        if (!mainDeck) return {}
        if (!replayDeck) return player === 0 ? client.remainingDeck : {}
        // 引擎从数组末尾抽牌。只反转展示副本，同名卡和未知卡都保留原来的位置。
        const stack = controller.playField.scene[player ? "opponentDeck" : "ownDeck"] || []
        return {size: stack.length, cards: stack.map(card => ({code: card.code})).reverse()}
    }
    readonly property bool newestFirst: browsing && (location === 16 || location === 32)
    property int hostInstance: 0
    readonly property bool overlay: browsing && location === 128
    readonly property var cards: !browsing || !opened ? [] : overlay
        ? controller.hostMaterials(hostInstance) : controller.pileCards(player, location)
    onCardsChanged: if (overlay && opened && !cards.length) Qt.callLater(() => {
        if (overlay && opened && !cards.length) close()
    })
    readonly property var choices: browsing && !overlay && !mainDeck && controller.actionRequest && !controller.gallery.opened
        ? controller.options.filter(o => !o.decline && !o.operationEffect
            && o.relativePlayer === player && o.location === location) : []
    readonly property var pileEntries: {
        // 同一实例可能参与多环。只认仍可追踪的来源和有效对象，最新一环优先。
        const rank = new Map()
        for (const link of controller.chainMarkers?.active || []) {
            const mark = id => { if (id) rank.set(id, Math.max(rank.get(id) || 0, link.number)) }
            mark(link.traceInstance)
            for (const id of link.targets || []) mark(id)
        }
        const up = [], down = []
        cards.forEach((card, sequence) => {
            const actions = newestFirst && controller.effectSource(card.instance) ? controller.effectActions(card.instance)
                : choices.filter(o => o.instance > 0 ? o.instance === card.instance
                    : o.sequence === (card.sequence ?? sequence))
            const list = extra && card.faceDown !== false ? down : up
            const chain = rank.get(card.instance) || 0
            list.push({card, sequence, actions, chain, group: chain ? 0 : actions.length ? 1 : 2})
        })
        // 只重排浏览列表，连锁中的可操作卡保留操作且不重复列出。同环及普通卡保持各区域原有的展示顺序。
        const list = newestFirst ? up.reverse() : up.concat(down)
        list.forEach((entry,i) => entry.order = i)
        return list.sort((a,b) => a.group - b.group || b.chain - a.chain || a.order - b.order)
    }
    readonly property bool viewOnlyResponse: browsing && controller.chainRequest && !choices.length
    readonly property var entries: {
        if(!opened)return []
        if(mainDeck)return remaining.cards || []
        // 只读，按宿主上的素材顺序显示，不能借浏览提交当前选卡。
        if(overlay)return cards.map((card,sequence)=>({card,sequence,actions:[],group:2}))
        if(browsing)return pileEntries
        const list=controller.galleryOptions
        // 只折叠我方主卡组中位置明确且不重复的普通检索候选。保留每一张的原始响应序号。
        if(request.message!==15 || request.materialHint || !list.length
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
    readonly property bool iterative: selecting && request.message === 26
    readonly property bool materials: selecting && !sortRequest && (iterative || !!request.materialHint)
    // 保留每个委托与响应索引的对应关系，仅重排显示位置。分次选材每次会收到新索引。
    readonly property var materialLayout: {
        if (!materials) return null
        const picked = [], rest = []
        entries.forEach((e, i) => {
            const order = iterative ? controller.pickHistory.findIndex(p => p.instance === e.instance)
                                    : controller.selected.indexOf(e.index)
            if (iterative ? e.alreadySelected : order >= 0) picked.push({i, order})
            else rest.push(i)
        })
        picked.sort((a,b) => a.order - b.order || a.i - b.i)
        const positions = []
        picked.map(p => p.i).concat(rest).forEach((i, position) => positions[i] = position)
        return {positions, count:picked.length}
    }
    function zoneName(location) {
        if (location & 0x80) return "叠放素材"
        return ({1:"卡组",2:"手牌",4:"场上",8:"魔陷区",16:"墓地",32:"除外",64:"额外"})[location] || ""
    }
    readonly property bool bothSides: selecting && entries.some(e => e.relativePlayer === 1)
        && entries.some(e => e.relativePlayer === 0)
    readonly property bool mixedEffects: !browsing && controller.pendingGallery && controller.mandatoryCount>0
        && controller.mandatoryCount<controller.pendingEffects.length
    readonly property bool showSources: mixedEffects || (selecting && !sortRequest && (bothSides
        || entries.some(e => e.location !== entries[0].location)))
    function sourceLabel(e) {
        if (mixedEffects) return e.choices?.some(o=>o.mandatoryEffect) ? "待处理" : "可选"
        const zone = zoneName(e.location)
        if (!zone) return ""
        return (e.relativePlayer === 1 ? "对方" : bothSides ? "我方" : "") + zone
    }
    readonly property string sourceName: {
        if (!selecting || request.message !== 15 || !entries.length) return ""
        const first = entries[0]
        const name = ({1:"卡组",2:"手牌",16:"墓地",32:"除外",64:"额外卡组"})[first.location]
        if (!name || !entries.every(e=>e.location===first.location && e.relativePlayer===first.relativePlayer))
            return ""
        return (first.relativePlayer ? "对方" : "我方") + name
    }
    readonly property string title: browsing
        ? (player ? "对方" : "我方") + ({1:"主卡组",16:"墓地",32:"除外",128:"超量素材",64:player && !client.session.takeoverMode ? "表侧额外" : "额外卡组"})[location]
        : controller.galleryTitle || sourceName || request.title || (controller.actionRequest ? "选择操作" : "选择卡片")
    readonly property string identity: cards.map(c => c.instance).join("/")
    readonly property int chosenCount: iterative ? (materialLayout?.count || 0) : controller.selected.length
    readonly property int limit: request.max || 0
    readonly property color accent: browsing && player ? Theme.opponent : Theme.own
    readonly property bool pending: browsing && controller.gallery.opened
    // 浏览额外固定十列，表侧卡加入后按实际张数换行。效果选卡仍沿用原来的单行布局。
    readonly property bool extraGrid: browsing && opened && location === 64
    readonly property int extraColumns: 10
    readonly property real waveGapRatio: 18 / 80
    readonly property int extraRows: extraGrid ? Math.ceil(entries.length / extraColumns) : 0
    readonly property int visibleExtraRows: Math.min(3, extraRows)
    readonly property real extraCardWidth: {
        if (!visibleExtraRows) return 0
        // 两侧给波纹留白，最多三排，更多表侧卡只滚动卡片区。
        const span = width - prompt.width - actions.width - 50 - (extraRows > visibleExtraRows ? 8 : 0)
        const room = controller.stage.height * 0.66 - 48
        return Math.max(1, Math.min(controller.handCardHeight * 177 / 254,
            span / (extraColumns + (extraColumns - 1) * waveGapRatio),
            room / (visibleExtraRows * 254/177 + (visibleExtraRows - 1) * waveGapRatio)))
    }
    readonly property real extraGap: extraCardWidth * waveGapRatio
    readonly property real extraStepY: extraCardWidth * 254/177 + extraGap
    readonly property real extraHeight: extraRows ? visibleExtraRows * extraStepY - extraGap + 48 : 0
    readonly property bool fitExtra: !browsing && entries.length > 0 && entries.length <= 15
        && !bothSides && entries.every(e => e.location === 64)
    readonly property real labelSpace: showSources ? 24 : 0
    // 主卡组最多四排，录像逐张展示，实战和练习合并同卡号。
    readonly property int deckColumns: Math.min(Math.max(1,entries.length),Math.max(10,Math.ceil(entries.length/4)))
    readonly property int deckRows: Math.max(1,Math.ceil(entries.length/deckColumns))
    readonly property real deckGap: 5
    readonly property real deckCardHeight: Math.max(1,Math.min(132,
        Math.floor(((width-prompt.width-actions.width-30+deckGap)/deckColumns-deckGap)*254/177),
        Math.floor((controller.stage.height*0.66-32+deckGap)/deckRows-deckGap)))
    readonly property real deckHeight: deckRows*(deckCardHeight+deckGap)-deckGap+32
    readonly property real tileHeight: mainDeck ? deckCardHeight : extraGrid ? extraCardWidth * 254/177
        : browsing ? Math.min(controller.handCardHeight,height-32) : Math.max(48, height - 40 - labelSpace)
    readonly property real tileWidth: tileHeight * 177 / 254
    readonly property var splits: {
        if (extraGrid) return []
        if (!browsing) {
            const count = materialLayout?.count || 0
            return count > 0 && count < entries.length ? [count] : []
        }
        const result = []
        for (let i=1; i<entries.length; ++i)
            if (entries[i-1].group !== entries[i].group) result.push(i)
        return result
    }
    readonly property int splitAt: splits[0] || 0
    readonly property real cardGap: materials ? 14 : Geometry.handGap
    readonly property bool highlightedFirst: newestFirst && entries[0]?.group < 2
    // 可发动卡和连锁卡沿用相同的分组留白，普通卡之间不加宽。
    readonly property real waveClearance: 24
    readonly property real edgeSpace: highlightedFirst ? waveClearance + titleDivider.width - rail.anchors.leftMargin : 10
    readonly property real groupGap: highlightedFirst ? waveClearance + titleDivider.width + 15 : 30
    // 墓地和除外不叠放。连锁组内也可能有可发动卡，按相邻两张的实际状态留出波纹间距。
    readonly property var pileOffsets: {
        if (!newestFirst || !entries.length) return []
        const offsets = [0]
        for (let i=1; i<entries.length; ++i) {
            const prev = entries[i-1], next = entries[i]
            let gap = cardGap
            if (prev.group !== next.group)
                gap = next.actions.length ? 2 * waveClearance + titleDivider.width : groupGap
            else if (prev.actions.length && next.actions.length)
                gap = Math.max(cardGap, tileWidth * waveGapRatio)
            offsets.push(offsets[i-1] + tileWidth + gap)
        }
        return offsets
    }
    // 十五张以内的额外优先给分界线留空，其余卡平摊剩余的点击宽度。
    readonly property real groupStep: {
        if (!splitAt) return 0
        if (!fitExtra) return tileWidth + groupGap
        const span = Math.max(0, rail.width - 20 - tileWidth)
        const regular = entries.length - 1 - splits.length
        // 窄窗有两处分组时，先缩短组内露出的部分，尽量给每条分界线保留 6 像素。
        const room = span - splits.length * (tileWidth + 6)
        const reserved = regular ? Math.min(6, Math.max(1, room / regular)) : 0
        return Math.min(tileWidth + groupGap, (span - regular * reserved) / splits.length)
    }
    // 按显示顺序判断相邻卡。来源和选中状态的边界始终留空，只压缩同一来源内部的间距。
    readonly property var sourceBreaks: {
        if (!showSources || !entries.length) return []
        const ordered = []
        entries.forEach((e,i) => ordered[materialLayout?.positions[i] ?? i] = e)
        const counts = [0]
        for (let i = 1; i < ordered.length; ++i) {
            const a = ordered[i-1], b = ordered[i]
            const changed = a.relativePlayer !== b.relativePlayer || a.location !== b.location
            counts.push(counts[i-1] + (changed && i !== splitAt ? 1 : 0))
        }
        return counts
    }
    readonly property real sourceStep: tileWidth + Math.max(14,cardGap)
    function offsetFor(index) {
        if (extraGrid) return index % extraColumns * (tileWidth + extraGap)
        if (mainDeck) return index % deckColumns * (tileWidth + deckGap)
        if (newestFirst) return pileOffsets[index] || 0
        const passed = splits.reduce((n,at) => n + (index >= at ? 1 : 0), 0)
        return index * stride + passed * (groupStep - stride)
            + (sourceBreaks[index] || 0) * (sourceStep - stride)
    }
    readonly property real stride: {
        const natural = tileWidth + cardGap
        if (entries.length < 2 || newestFirst) return natural
        const breaks = sourceBreaks[entries.length-1] || 0
        const regular = entries.length - 1 - splits.length - breaks
        if (!regular) return natural
        const available = (rail.width - 2*edgeSpace - tileWidth - splits.length * groupStep - breaks*sourceStep) / regular
        const minimum = fitExtra ? 1 : tileWidth * (showSources ? 0.70 : 0.62)
        return Math.min(natural, Math.max(minimum, available))
    }
    visible: opened
    padding: 0
    background: null
    // 以完全展开的牌宽决定留白，不依赖滚动区的实际步长。长列表自动用满整行。
    readonly property real naturalWidth: extraGrid ? Math.min(extraColumns, entries.length) * (tileWidth + extraGap) - extraGap
        : mainDeck ? deckColumns * (tileWidth + deckGap) - deckGap : pileOffsets.length
        ? pileOffsets[pileOffsets.length-1] + tileWidth + cardGap
        : entries.length * (tileWidth + cardGap) + splits.length * (groupGap - cardGap)
        + (sourceBreaks[entries.length-1] || 0) * (sourceStep - tileWidth - cardGap)
    readonly property real spare: mainDeck ? 0 : Math.max(0,width-prompt.width-actions.width-naturalWidth-64)
    function open(instance = 0) {
        requestSerial = request.serial
        opened = true
        Qt.callLater(position, instance)
    }
    function close() { opened = false }
    function position(instance) {
        if (!opened) return
        rail.cancelFlick()
        rail.contentY = 0
        const last = Math.max(0, rail.contentWidth - rail.width)
        const i = instance ? entries.findIndex(e => e.card?.instance === instance) : -1
        if (extraGrid && i >= 0)
            rail.contentY = Math.max(0, Math.min(rail.contentHeight-rail.height, (Math.floor(i/extraColumns)+0.5)*extraStepY-rail.height/2))
        rail.contentX = i >= 0 ? Math.min(last, Math.max(0, offsetFor(i) + (tileWidth-rail.width)/2))
                              : 0
    }
    onIdentityChanged: if (opened && browsing) Qt.callLater(position, 0)
    function activate(entry, anchor) {
        if (requestSerial !== request.serial || !visible || reveal || mainDeck || overlay) return
        if(entry.copies) {
            const next=entry.copies.find(i=>!controller.selected.includes(i))
            if(next!==undefined && chosenCount<limit)controller.toggle(next,anchor)
            else {
                // 已满时再点同名卡，撤回该组最后选入的一张，即使这组还有余量。
                const last=entry.copies.filter(i=>controller.selected.includes(i)).pop()
                if(last!==undefined)controller.toggle(last,anchor)
            }
            return
        }
        const actions = browsing ? entry.actions : entry.choices || [entry]
        if (newestFirst && actions.length) {
            controller.activateOptions(actions, anchor, {player, location, instance:entry.card.instance}, true)
            return
        }
        if (controller.chainAsking && !(browsing && actions.length)) return
        if (!browsing && controller.pendingGallery) {
            controller.choosePendingEffect(actions, anchor)
            return
        }
        if (actions.length > 1 || (controller.actionRequest && actions.length
                && (controller.chainRequest || actions[0].action==="发动效果"))) controller.activateOptions(actions, anchor)
        else if (controller.actionRequest && actions.length) controller.send(actions[0].index, requestSerial)
        else if (selecting) controller.toggle(entry.index,anchor)
        else if (browsing && entry.card?.instance && !extra) client.activateCard(entry.card.instance)
    }
    contentItem: Item {
        Column {
            id: prompt
            width: tray.extraGrid ? 114 : Math.min(178, Math.max(114, tray.width * 0.108))
            x: tray.controller.chainInset ? 0 : tray.spare/2
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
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
                text: tray.iterative ? "已选 " + tray.chosenCount + " 张" : tray.selecting ? tray.chosenCount + " / " + tray.limit
                    : (tray.mainDeck ? tray.remaining.size ?? 0 : tray.entries.length) + " 张"
                color: tray.accent; font.pixelSize: 26; font.bold: true
                fontSizeMode: Text.HorizontalFit; minimumPixelSize: 18
            }
            Label {
                id: hint
                width: parent.width - 12; x: 6
                readonly property string error: tray.browsing ? "" : tray.controller.session.error || ""
                text: tray.remaining.uncertain ? "仅列可能剩余的卡" : error || (tray.pending ? "临时查看" : !tray.selecting ? ""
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
                    model: tray.selecting && tray.limit > 1 && tray.limit <= 6 ? tray.limit : 0
                    Rectangle {
                        required property int index
                        width: 13; height: 3; radius: 1
                        color: index < tray.chosenCount ? tray.accent : Theme.border
                    }
                }
            }
        }
        component TrayDivider: Rectangle {
            enabled: false
            width: 1; height: tray.height*0.72
            gradient: Gradient {
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 0.5; color: tray.accent }
                GradientStop { position: 1; color: "transparent" }
            }
        }
        TrayDivider {
            id: titleDivider
            objectName: "trayTitleDivider"
            anchors.left: prompt.right
            anchors.verticalCenter: parent.verticalCenter
        }
        Flickable {
            id: rail
            objectName: "galleryGrid"
            anchors.left: prompt.right
            anchors.right: actions.left
            anchors.top: parent.top; anchors.bottom: parent.bottom
            anchors.margins: 5
            // 用满牌条上下的留白，避免拖动时按到卡面或来源文字。
            anchors.topMargin: contentWidth > width ? 0 : 5
            anchors.bottomMargin: anchors.topMargin
            contentWidth: tray.extraGrid || tray.fitExtra || tray.mainDeck ? width : Math.max(width, 2 * tray.edgeSpace + tray.offsetFor(tray.entries.length-1) + tray.tileWidth)
            contentHeight: height + (tray.extraRows - tray.visibleExtraRows) * tray.extraStepY
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: tray.extraGrid ? Flickable.VerticalFlick : Flickable.HorizontalFlick
            ScrollBar.vertical: SideraScrollBar { largeTarget: true }
            ScrollBar.horizontal: SideraScrollBar { id: cardBar; largeTarget: true }
            WheelHandler {
                target: null
                enabled: !tray.extraGrid
                orientation: Qt.Vertical
                onWheel: event => {
                    rail.cancelFlick()
                    rail.contentX = Math.max(0, Math.min(rail.contentWidth-rail.width, rail.contentX -
                        (event.pixelDelta.y || event.angleDelta.y*tray.stride/120)))
                    event.accepted = true
                }
            }
            readonly property real startX: tray.highlightedFirst ? tray.edgeSpace
                : Math.max(tray.edgeSpace,(rail.width-tray.naturalWidth)/2)
            component GroupDivider: TrayDivider {
                required property int at
                visible: at > 0 && tray.groupStep > tray.tileWidth
                x: rail.startX + (tray.highlightedFirst
                    ? tray.offsetFor(at-1) + tray.tileWidth + tray.waveClearance
                    : tray.offsetFor(at) - (tray.groupStep - tray.tileWidth + width)/2)
                y: (rail.height - height)/2
            }
            GroupDivider { objectName: "trayDivider"; at: tray.splitAt }
            GroupDivider { objectName: "trayChainDivider"; at: tray.splits[1] || 0 }
            Item { id: waves; z: 1000; enabled: false; width: rail.contentWidth; height: rail.contentHeight }
            Repeater {
                model: tray.entries.length
                delegate: Item {
                    id: slot
                    required property int index
                    readonly property var entry: tray.entries[index] || ({})
                    readonly property bool playable: !!entry.actions?.length
                    readonly property int position: tray.materialLayout?.positions[index] ?? index
                    readonly property real exposedWidth: tray.extraGrid || tray.mainDeck || position === tray.entries.length-1 ? tile.width
                        : Math.min(tile.width, tray.offsetFor(position+1) - tray.offsetFor(position))
                    readonly property int order: tray.controller.selected.indexOf(entry.index)
                    readonly property int picked: entry.copies?.filter(i=>tray.controller.selected.includes(i)).length || 0
                    readonly property real centeredY: (rail.height - height - tray.labelSpace) / 2 - 2
                    x: rail.startX + tray.offsetFor(position)
                    y: tray.mainDeck ? (rail.height - tray.deckHeight + 32)/2 + Math.floor(position/tray.deckColumns)*(height+tray.deckGap)
                        : tray.extraGrid ? (rail.contentHeight - tray.extraRows*tray.extraStepY + tray.extraGap)/2 + Math.floor(position/tray.extraColumns)*tray.extraStepY
                        : rail.contentWidth <= rail.width ? centeredY : Math.min(centeredY,
                            rail.height - cardBar.hitSize - height - (tray.showSources ? sourceText.height + sourceText.anchors.topMargin : 0))
                    width: tray.tileWidth
                    height: tray.tileHeight
                    z: tile.hovered || tile.actionMenuOpen ? 500 : tile.related || tile.effectActive ? 200 + position : position
                    Item {
                        id: wave
                        parent: waves
                        x: slot.x + tile.x; y: slot.y
                        width: tile.width; height: tile.height
                    }
                    Label {
                        id: sourceText
                        objectName: "materialSource"
                        visible: tray.showSources
                        text: visible ? tray.sourceLabel(slot.entry) : ""
                        anchors.top: parent.bottom
                        anchors.topMargin: 5
                        width: slot.exposedWidth
                        horizontalAlignment: Text.AlignHCenter
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                        fontSizeMode: Text.HorizontalFit
                        minimumPixelSize: 12
                        color: slot.entry.relativePlayer === 1 ? Theme.opponent : Theme.own
                    }
                    CardTile {
                        id: tile
                        objectName: tray.replayDeck ? "replayDeckCard-" + slot.index
                            : tray.overlay ? "overlayCard-" + slot.entry.card.instance : tray.mainDeck ? "remainingCard-" + slot.entry.code : tray.extra ? "extraDeckCard-" + slot.entry.sequence
                            : tray.browsing ? "card-" + (cardData.instance || 0) : "galleryCard-" + (slot.entry.index ?? slot.index)
                        width: tray.tileWidth; height: tray.tileHeight
                        anchors.horizontalCenter: parent.horizontalCenter
                        compact: true
                        // 场面快照会重建条目。卡号不变时保留原卡图和悬停详情。
                        readonly property int lookupCode: slot.entry.code || 0
                        cardData: tray.browsing && !tray.mainDeck ? slot.entry.card || ({empty:true})
                            : lookupCode ? client.cardInfo(lookupCode)
                            : ({code:0,kind:"hidden",name:"未公开卡片",known:false})
                        backIndex: Theme.backIndex(tray.browsing ? tray.player : slot.entry.relativePlayer,
                            tray.browsing ? tray.location : slot.entry.location, cardData)
                        knownBackAmount: tray.extra ? 0 : Theme.showsKnownBack(cardData,false) ? 1 : 0
                        chosen: tray.selecting && (slot.order >= 0 || slot.entry.alreadySelected === true)
                        activatable: slot.playable
                        waveSurface: wave
                        targetHint: tray.controller.targetHints.find(h=>h.instance===cardData.instance) || null
                        previewByCode: !tray.browsing || tray.extra || tray.mainDeck
                        // 回放洗牌时卡位不动，指针下的卡变了也要同步左栏。
                        onCardDataChanged: if (tray.replayDeck && hovered && cardData.code) refreshHoverPreview()
                        previewContext: tray.extra || tray.mainDeck ? {player:tray.player, instance:cardData.instance || 0}
                            : !tray.browsing && [0,1].includes(slot.entry.relativePlayer)
                            ? {player:slot.entry.relativePlayer, instance:slot.entry.instance || 0} : null
                        hintText: tray.browsing ? cardData.hintText || "" : hovered && slot.entry.instance && slot.entry.code
                            ? client.instanceHints(slot.entry.instance,slot.entry.code) : ""
                        ToolTip.text: (slot.entry.description || slot.entry.label || cardData.name || "")
                            + (slot.entry.copies ? "\n可选 "+slot.entry.copies.length+" 张，已选 "+slot.picked+" 张" : "")
                        containmentMask: QtObject {
                            function contains(point: point): bool {
                                return point.x>=0 && point.y>=0 && point.y<tile.height && point.x<slot.exposedWidth
                            }
                        }
                        Loader {
                            objectName: "extraFaceUp"
                            active: tray.extra && tile.cardData.faceDown === false
                            visible: active
                            enabled: false
                            anchors.fill: parent
                            z: 1
                            sourceComponent: Canvas {
                                antialiasing: true
                                onPaint: {
                                    const ctx = getContext("2d")
                                    ctx.reset()
                                    if (width <= 0 || height <= 0) return
                                    Rim.faceUpExtra(ctx, width, height)
                                }
                            }
                        }
                        property var pressedEntry
                        onPressed: pressedEntry = slot.entry
                        onClicked: if (pressedEntry === slot.entry) tray.activate(slot.entry,tile)
                        // 只认场上仍可追踪的实例，同名卡和洗牌前的旧位置不能代替它。
                        readonly property var links: tray.browsing && cardData.instance && tray.controller.chainMarkers?.visible
                            ? tray.controller.chainMarkers.active.filter(l => l.traceInstance === cardData.instance) : []
                        Repeater {
                            model: tile.links.length
                            delegate: ChainBadge {
                                required property int index
                                markers: tray.controller.chainMarkers
                                peers: tile.links
                                link: peers[index] || ({})
                                objectName: "pileChainMarker-" + (link.number || 0)
                                visible: rank >= 0
                                center: Qt.point(tile.width/2,tile.height/2)
                                unit: tile.width / 76
                                z: 10
                            }
                        }
                        Label {
                            objectName: tray.sortRequest ? "sortOrder" : "copyCount"
                            visible: (tray.mainDeck && slot.entry.count > 1) || !!slot.entry.copies || (tray.sortRequest && slot.order >= 0)
                            x: 3; anchors.bottom: parent.bottom; anchors.bottomMargin: 4
                            text: tray.mainDeck ? (tray.remaining.uncertain ? "≤" : "×") + slot.entry.count : tray.sortRequest ? String(slot.order + 1)
                                : (slot.picked ? slot.picked+"/" : "×")+(slot.entry.copies?.length || 0)
                            color: tile.chosen ? Theme.primaryInk : Theme.text
                            font.pixelSize: 14; font.bold: true
                            padding: 2; leftPadding: 5; rightPadding: 5
                            background: Rectangle { radius: 3; color: tile.chosen ? Theme.selected : "#ed061a25" }
                        }
                    }
                }
            }
        }
        Column {
            id: actions
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            anchors.rightMargin: tray.controller.chainInset ? tray.spare : tray.spare/2
            width: tray.extraGrid && !tray.pending ? 76 : 116
            spacing: 7
            // 提前确认出现或收起时，取消和清空仍留在原位。
            topPadding: tray.selecting && !tray.iterative && tray.request.min < tray.limit && !primaryAction.visible
                ? primaryAction.height + spacing : 0
            UiButton {
                id: primaryAction
                objectName: "trayPrimary"
                width: actions.width - 12; height: 39
                font.pixelSize: 18; font.weight: Font.DemiBold
                primary: !tray.browsing && !tray.sortRequest
                readonly property bool finish: tray.iterative && tray.request.finishable === true
                visible: tray.browsing || tray.reveal || tray.sortRequest || finish
                    || (tray.selecting && tray.controller.canFinishEarly)
                enabled: tray.browsing || tray.reveal || finish || (tray.sortRequest ? !!tray.chosenCount : tray.controller.canConfirm)
                text: tray.pending ? "返回选卡" : tray.browsing ? "收起" : tray.reveal ? "确定"
                    : tray.sortRequest ? "撤回" : tray.chosenCount ? "确认选择" : "不选"
                onClicked: {
                    if (tray.browsing) tray.close()
                    else if (tray.requestSerial === tray.request.serial) {
                        if (tray.reveal) tray.controller.send(0, tray.requestSerial)
                        else if (finish) tray.controller.cancelSelection()
                        else if (tray.sortRequest) tray.controller.selected = tray.controller.selected.slice(0,-1)
                        else tray.controller.confirm()
                    }
                }
            }
            UiButton {
                width: actions.width - 12; height: 36
                font.pixelSize: 17
                visible: tray.selecting && tray.request.cancelable === true && !primaryAction.finish
                text: tray.request.cancelLabel || "取消"
                onClicked: tray.controller.cancelSelection()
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
