import QtQuick
import QtQuick.Controls
import "Theme.js" as Theme

Flickable {
    id: strip
    required property var links
    readonly property bool showing: links.some(link => !link.solved)
    readonly property int gap: 22
    readonly property int columns: Math.max(4, Math.floor((width + gap) / 160))
    readonly property int step: Math.max(152, Math.floor((width + gap) / columns))
    readonly property int resolvingIndex: links.findIndex(link => link.resolving)
    property int hoveredNumber: 0
    property real playbackRate:1
    property bool resolvingPulse:false
    property int pulseNumber:0
    property real progress:1
    property bool interrupted:false
    property Item effectSurface
    property var originFor: event=>null
    property int generation:0
    function resetPulse(){
        ++generation
        transfer.stop();pulseNumber=0;progress=1
        for(let i=0;i<entries.count;++i)entries.itemAt(i)?.stopTrace()
    }
    function pulse(event){
        pulseNumber=event.number || links.length
        interrupted=event.style==="negate"
        resolvingPulse=event.kind==="chainSolve"
        transfer.duration=event.duration
        transfer.restart()
        if(event.kind!=="localCue" || event.style!=="activate" || !effectSurface || !event.number)return
        // 发动事件先于底栏委托更新。场上的起点在发动时取，侧栏等列表定位到该实例再取。
        const pile=[16,32].includes(event.from?.location)
        const initial=pile ? null : originFor(event)
        const stamp=generation
        Qt.callLater(()=>{
            if(stamp!==generation || !showing || !effectSurface)return
            const index=links.findIndex(link=>link.number===event.number && link.instance===event.card?.instance)
            if(index<0 || links[index].solved || links[index].resolving)return
            const point=pile ? originFor(event) : initial
            if(point)entries.itemAt(index)?.startTrace(point,event.playbackRate || 1)
        })
    }
    NumberAnimation {id:transfer;target:strip;property:"progress";from:0;to:1}
    onShowingChanged: if (!showing) {hoveredNumber = 0;resetPulse()}
    readonly property var previewLink: links.find(link => link.number === hoveredNumber)
        || (current >= 0 ? links[current] : null)
    readonly property int current: {
        if (resolvingIndex >= 0) return resolvingIndex
        for (let i = links.length - 1; i >= 0; --i)
            if (!links[i].solved) return i
        return -1
    }
    visible: showing
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    contentWidth: Math.max(width, links.length * step - gap)
    contentHeight: height
    ScrollBar.horizontal: ScrollBar { policy: ScrollBar.AsNeeded }

    // 逆序处理时让当前环靠右，左侧留给接下来要处理的环。普通刷新保留手动滚动位置。
    function revealCurrent() {
        cancelFlick()
        const first = Math.max(0, current + 1 - columns)
        contentX = Math.min(contentWidth - width, first * step)
    }
    onCurrentChanged: Qt.callLater(revealCurrent)
    onLinksChanged:if(hoveredNumber && !links.some(l=>l.number===hoveredNumber))hoveredNumber=0
    onResolvingIndexChanged: Qt.callLater(revealCurrent)
    onWidthChanged: Qt.callLater(revealCurrent)
    // 整数模型在增减时会重建所有委托。只在末端增删，保留在途的前一环和悬停状态。
    ListModel { id:entrySlots }
    readonly property int entryCount:showing ? links.length : 0
    function syncEntries() {
        if(entrySlots.count>entryCount)entrySlots.remove(entryCount,entrySlots.count-entryCount)
        while(entrySlots.count<entryCount)entrySlots.append({slot:entrySlots.count})
    }
    onEntryCountChanged:syncEntries()
    Component.onCompleted:syncEntries()
    Repeater {
        id:entries
        model:entrySlots
        delegate: Rectangle {
            id: entry
            required property int index
            readonly property var link: strip.links[index] || ({})
            readonly property bool resolving: link.resolving === true
            readonly property int code: link.code || 0
            readonly property var card: code ? client.cardInfo(code) : {kind: "hidden", name: "未公开卡片"}
            readonly property color side: link.player ? Theme.opponent : Theme.own
            objectName: "chainEntry-" + link.number
            x: Math.max(0, Math.floor((strip.width + strip.gap - strip.links.length * strip.step) / 2))
                + index * strip.step
            // 横向命中区始终留在本环的位置，入场仅从左沿向上浮现。
            transformOrigin:Item.Left
            y: 2
            width: strip.step - strip.gap
            height: strip.height - 10
            radius: 13
            readonly property bool focused: hover.hovered || activeFocus
            activeFocusOnTab:true
            onFocusedChanged:{
                if(focused && code){
                    strip.hoveredNumber=link.number
                    client.inspectCode(code)
                }else if(strip.hoveredNumber===link.number)strip.hoveredNumber=0
            }
            color: resolving ? "#353552" : focused ? Theme.buttonHover : strip.current===index ? "#253e60" : "#14213d"
            border.color: focused ? Theme.own : resolving ? badge.accent : strip.current===index ? "#7399bddc" : Theme.borderSoft
            border.width: resolving ? 2 : 1
            opacity: (link.solved ? 0.48 : 1) * (0.35+0.65*arrival)
            property real fade:1
            property real travel:1
            property point origin
            readonly property bool receiving:travel<1
            readonly property real arrival:receiving ? Math.max(0,Math.min(1,(travel-0.38)/0.31)) : fade
            readonly property real landing:receiving ? Math.max(0,1-Math.abs(travel-0.71)/0.26) : 0
            function startTrace(point,rate) {
                arrive.stop();fade=1
                origin=point
                guide.duration=Math.round(460/rate)
                guide.restart()
            }
            function stopTrace(){guide.stop();travel=1}
            onResolvingChanged:if(resolving)stopTrace()
            NumberAnimation {id:guide;objectName:"chainGuide";target:entry;property:"travel";from:0;to:1;duration:460}
            // 轨迹在场地与底栏上方独立绘制，不占用飞牌队列，也不参与点击。
            Loader {
                parent:strip.effectSurface
                enabled:false
                active:entry.receiving && !!strip.effectSurface
                z:12
                sourceComponent:ChainTrail {
                    objectName:"chainTrail-"+entry.link.number
                    origin:entry.origin
                    progress:entry.travel
                    destination:{
                        // 后续连锁入列时底栏会居中重排，落点每帧跟随原来那一环。
                        const layout=[entry.travel,strip.contentX,entry.x,entry.width,entry.height]
                        return art.mapToItem(strip.effectSurface,art.width*0.5,art.height*0.45)
                    }
                }
            }
            Component.onCompleted:if(index===strip.links.length-1 && !link.solved && !link.resolving)arrive.start()
            NumberAnimation {id:arrive;target:entry;property:"fade";from:0;to:1;duration:Math.round(235/strip.playbackRate);easing.type:Easing.OutCubic}
            transform:Translate {y:6*(1-entry.arrival)}
            scale:0.96+0.04*arrival
            readonly property bool pulsing:strip.pulseNumber===link.number && strip.progress<1
            Rectangle {
                anchors.fill:parent;radius:entry.radius;color:"transparent";border.width:2
                border.color:strip.interrupted?"#ff626d":"#b5f6ff"
                opacity:entry.receiving ? entry.landing : entry.pulsing ? Math.sin(strip.progress*Math.PI) : 0
            }
            Item {
                visible:entry.index>0
                width:strip.gap;x:-width;y:parent.height/2
                Rectangle {width:parent.width*entry.arrival;height:1;color:"#729bc2"}
                Canvas {
                    anchors.centerIn:parent;width:32;height:32
                    visible:strip.Window.window?.appearance?.light ?? true
                    scale:entry.arrival*(entry.pulsing?1+0.44*Math.sin(strip.progress*Math.PI):1)
                    rotation:(entry.arrival-1)*22
                    onPaint:{
                        const c=getContext("2d");c.reset();c.translate(16,16)
                        const glow=c.createRadialGradient(0,0,0,0,0,16)
                        glow.addColorStop(0,"#c5edff");glow.addColorStop(0.36,"#536eceff");glow.addColorStop(1,"transparent")
                        c.fillStyle=glow;c.fillRect(-16,-16,32,32)
                        c.beginPath();c.moveTo(0,-9)
                        for(let i=0;i<4;++i){c.quadraticCurveTo(1,-1,9,0);c.rotate(Math.PI/2)}
                        c.fillStyle="#e3fdff";c.fill()
                    }
                }
                Rectangle {
                    visible:entry.pulsing
                    x:(parent.width-width)*(strip.resolvingPulse?1-strip.progress:strip.progress);y:-1.5
                    width:4;height:4;radius:2;color:"white"
                }
            }
            Text {
                visible:entry.link.lostTarget===true
                anchors.bottom:parent.bottom;anchors.bottomMargin:2
                anchors.horizontalCenter:parent.horizontalCenter
                text:"原对象已离场";font.pixelSize:12;color:Theme.gold
            }
            HoverHandler {id:hover}
            CardTile {
                id: art
                x: 7
                y: Math.round((entry.height - 32 - height) / 2)
                width: Math.min(entry.width - badge.width - 20, Math.round((entry.height - 42) * 177 / 254))
                height: Math.round(width * 254 / 177)
                enabled: false
                compact: true
                muted: entry.link.negated === true
                cardData: entry.card
            }
            Column {
                x: art.x + art.width
                width: entry.width - x - 3
                y: Math.round((entry.height - 32 - height) / 2)
                spacing: 3
                DuelNumber {
                    id: badge
                    objectName: "chainNumber-" + number
                    number: entry.link.number || 0
                    accent: entry.side
                    height:width*0.65
                    width: Math.max(64, Math.min(76, Math.round(entry.width * 0.44)))
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: !entry.link.solved
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: entry.link.player ? "对方" : "我方"
                    font.pixelSize: 14; font.bold: true
                    color: entry.side
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: entry.link.solved ? "已处理" : entry.link.negated ? "已无效" : entry.resolving ? "处理中"
                        : entry.link.currentLocation===16 && entry.link.location!==16 ? "已送墓"
                        : entry.link.currentLocation===32 && entry.link.location!==32 ? "已除外"
                        : entry.link.confirmed===false ? "发动中"
                        : ({1:"卡组",2:"手牌",4:"怪兽区",8:"魔陷区",16:"墓地",32:"除外",64:"额外"})[entry.link.currentLocation || entry.link.location] || ""
                    font.pixelSize: 13
                    color: entry.resolving ? badge.accent : Theme.secondary
                }
            }
            Text {
                x: 7; width: parent.width - 14
                anchors.bottom: parent.bottom; anchors.bottomMargin: entry.link.lostTarget?18:8
                text: entry.card.name || "#" + entry.code
                font.pixelSize: 14; font.bold: true
                color: Theme.text
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
            }
        }
    }
}
