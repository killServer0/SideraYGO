import QtQuick
import QtQuick.Controls
import "Theme.js" as Theme

Flickable {
    id: strip
    required property var links
    property bool showing:false
    property bool canExpand: false
    signal expansionToggled()
    readonly property int gap: 22
    // 窄栏按最小步长容纳前四环，宽栏保留正常间距。
    readonly property int columns: width + gap < 640 ? Math.max(1, Math.floor((width + gap) / 152))
                                                    : Math.floor((width + gap) / 160)
    readonly property int step: Math.max(152, Math.floor((width + gap) / columns))
    // 发动无效的环也可能收到开始处理消息，不能让它重新抢占金框。
    readonly property int resolvingIndex: links.findIndex(link => link.resolving && !link.negated && !link.solved)
    readonly property bool settling: resolvingIndex >= 0 || links.some(link => link.solved || link.negated)
    property int hoveredNumber: 0
    property real playbackRate:1
    property bool resolvingPulse:false
    property int pulseNumber:0
    property real progress:1
    property bool interrupted:false
    property Item effectSurface
    property var originFor: event=>null
    readonly property int traceDuration:460
    readonly property real impact:0.69
    property var pendingTrace:null
    property var rows:[]
    function resetPulse(){
        pendingTrace=null
        transfer.stop();pulseNumber=0;progress=1
        for(let i=0;i<entries.count;++i)entries.itemAt(i)?.stopTrace()
        if(!showing)setRows([])
    }
    function pulse(event){
        pulseNumber=event.number || links.length
        interrupted=event.style==="negate"
        resolvingPulse=event.kind==="chainSolve"
        transfer.duration=event.duration
        transfer.restart()
        if(event.style!=="activate" || !effectSurface || !event.number)return
        // 先记录真实起点。发动通知与列表刷新可能分两次到达，在同一帧内配对。
        const point=originFor(event)
        if(!point)return
        pendingTrace={number:event.number,instance:event.card?.instance,point:point,rate:event.playbackRate || 1,
            lead:event.handActivation ? 70 : 0}
        startPendingTrace()
    }
    function startPendingTrace(){
        const trace=pendingTrace
        if(!trace || !showing)return
        const i=links.findIndex(link=>link.number===trace.number && link.instance===trace.instance && !link.solved)
        const entry=i>=0 ? entries.itemAt(i) : null
        if(!entry)return
        pendingTrace=null
        entry.startTrace(trace.point,trace.rate,trace.lead)
    }
    NumberAnimation {id:transfer;target:strip;property:"progress";from:0;to:1}
    readonly property var previewLink: {
        const hovered = links.find(link => link.number === hoveredNumber)
        if (!hovered) return current >= 0 ? links[current] : null
        // 悬停回看的是发动时的效果。结算结果只留在底栏，不参与卡文定位。
        const {number, instance, code, player, location, description, selectedOption} = hovered
        return {number, instance, code, player, location, description, selectedOption}
    }
    readonly property int current: {
        if (resolvingIndex >= 0) return resolvingIndex
        for (let i = links.length - 1; i >= 0; --i)
            if (!links[i].solved && !links[i].negated) return i
        return -1
    }
    visible: rows.length>0
    enabled: showing && opacity===1
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    contentWidth: Math.max(width, rows.length * step - gap)
    contentHeight: height
    ScrollBar.horizontal: ScrollBar { policy: ScrollBar.AsNeeded }

    // 逆序处理时让当前环靠右，左侧留给接下来要处理的环。普通刷新保留手动滚动位置。
    function revealCurrent() {
        cancelFlick()
        const first = Math.max(0, current + 1 - columns)
        contentX = Math.min(contentWidth - width, first * step)
    }
    onCurrentChanged: Qt.callLater(revealCurrent)
    onResolvingIndexChanged: Qt.callLater(revealCurrent)
    onWidthChanged: Qt.callLater(revealCurrent)
    // 整数模型在增减时会重建所有委托。只在末端增删，保留在途的前一环和悬停状态。
    ListModel { id:entrySlots }
    function setRows(next) {
        if(entrySlots.count>next.length)entrySlots.remove(next.length,entrySlots.count-next.length)
        rows=next
        while(entrySlots.count<next.length)entrySlots.append({slot:entrySlots.count})
    }
    function clearFinished(){
        if(showing)return
        for(let i=0;i<entries.count;++i)if(entries.itemAt(i)?.receiving)return
        resetPulse()
    }
    function syncEntries(){
        showing=links.some(link=>!link.solved)
        if(hoveredNumber && (!showing || !links.some(l=>l.number===hoveredNumber)))hoveredNumber=0
        if(!showing){
            // 无人响应时整组连锁可能一帧内结算。只保留不可交互的已处理画面，让在途星光落地。
            if(rows.some(link=>!link.solved))
                rows=rows.map(link=>Object.assign({},link,{solved:true,resolving:false}))
            clearFinished()
            return
        }
        if(rows.length && rows.every(link=>link.solved))setRows([])
        setRows(links)
        startPendingTrace()
    }
    onLinksChanged:syncEntries()
    Component.onCompleted:syncEntries()
    Repeater {
        id:entries
        model:entrySlots
        delegate: Rectangle {
            id: entry
            required property int index
            readonly property var link: strip.rows[index] || ({})
            readonly property bool resolving: index === strip.resolvingIndex
            readonly property bool negated: link.negated === true
            readonly property bool finished: negated || link.solved === true
            readonly property real detailOpacity: finished ? 0.68 : 1
            readonly property color statusColor: negated ? "#ff808e" : finished ? "#70e8bb"
                : resolving ? "#ffda88" : Theme.secondary
            readonly property int code: link.code || 0
            readonly property var card: code ? client.cardInfo(code) : {kind: "hidden", name: "未公开卡片"}
            readonly property color side: link.player ? Theme.opponent : Theme.own
            readonly property string option: link.choiceText || ""
            readonly property int footer: (option ? 46 : 29) + (link.lostTarget ? 12 : 0)
            objectName: "chainEntry-" + link.number
            x: Math.max(0, Math.floor((strip.width + strip.gap - strip.rows.length * strip.step) / 2))
                + index * strip.step
            // 星光落地前不响应悬停或键盘焦点。
            enabled:arrival>0
            transformOrigin:Item.Left
            y: 2
            width: strip.step - strip.gap
            height: strip.height - 10
            radius: 6
            readonly property bool hovered: enabled && hover.hovered
            readonly property bool focused: hovered || activeFocus
            onFocusedChanged:{
                if(focused && code){
                    strip.hoveredNumber=link.number
                    if (activeFocus) client.inspectEffect(link)
                    else Window.window.previewOnHover(entry, () => client.inspectEffect(link))
                }else if(strip.hoveredNumber===link.number)strip.hoveredNumber=0
            }
            // 处理状态独立于玩家归属，编号和玩家名仍沿用各自的颜色。
            color: Qt.tint("#101e36",Qt.alpha(side,focused ? 0.20 : finished ? 0.025 : strip.current===index ? 0.12 : 0.055))
            border.color: resolving ? Theme.gold : Qt.alpha(side,focused ? 0.92 : finished ? 0.18 : 0.4)
            border.width: resolving ? 2 : 1
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width-24; height: 2
                color: entry.resolving ? Theme.gold : entry.side
                opacity: entry.finished ? 0.22 : 0.85
            }
            Rectangle {
                anchors.fill:parent;anchors.margins:1
                visible:entry.resolving
                radius:entry.radius-1
                gradient:Gradient {
                    GradientStop {position:0;color:entry.focused ? "#49574934" : "#33574934"}
                    GradientStop {position:1;color:"#0022435d"}
                }
            }
            opacity: arrival * (strip.showing ? 1 : Math.min(1,(1-travel)*10))
            property real fade:1
            property real travel:1
            property point origin
            readonly property bool receiving:travel<1
            readonly property real release:Math.max(0,(travel-strip.impact)/(1-strip.impact))
            readonly property real arrival:receiving ? 1-Math.pow(1-Math.min(1,release*2),3) : fade
            readonly property real landing:receiving ? Math.sin(Math.PI*release) : 0
            function startTrace(point,rate,lead) {
                arrive.stop();fade=1
                origin=point
                // 手牌先抬起，光点再出发。底栏从第一帧就等待落点，不另开定时器。
                const duration=lead ? 400 : strip.traceDuration
                guide.from=-lead/duration
                guide.duration=Math.round((duration+lead)/rate)
                guide.restart()
            }
            function stopTrace(){guide.stop();travel=1}
            NumberAnimation {
                id:guide;objectName:"chainGuide";target:entry;property:"travel";from:0;to:1
                onFinished:Qt.callLater(strip.clearFinished)
            }
            // 轨迹在场地与底栏上方独立绘制，不占用飞牌队列，也不参与点击。
            Loader {
                parent:strip.effectSurface
                opacity:strip.opacity
                enabled:false
                active:entry.receiving && !!strip.effectSurface
                z:12
                sourceComponent:ChainTrail {
                    objectName:"chainTrail-"+entry.link.number
                    origin:entry.origin
                    progress:Math.max(0,entry.travel)
                    impact:strip.impact
                    surfaceWidth:strip.effectSurface.width
                    destination:{
                        // 后续连锁入列时底栏会居中重排，落点每帧跟随原来那一环。
                        const layout=[entry.travel,strip.contentX,entry.x,entry.width,entry.height]
                        return art.mapToItem(strip.effectSurface,art.width*0.5,art.height*0.45)
                    }
                }
            }
            Component.onCompleted:if(index===strip.links.length-1 && !link.solved && !link.resolving)arrive.start()
            NumberAnimation {id:arrive;target:entry;property:"fade";from:0;to:1;duration:Math.round(235/strip.playbackRate);easing.type:Easing.OutCubic}
            transform:Translate {y:entry.receiving ? 0 : 6*(1-entry.arrival)}
            scale:receiving ? 1 : 0.96+0.04*arrival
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
                Rectangle {
                    anchors.centerIn: parent
                    visible: strip.Window.window?.appearance?.light ?? true
                    width: 4; height: 4; rotation: 45
                    color: entry.side; scale: entry.arrival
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
            HoverHandler {id:hover;cursorShape:strip.canExpand ? Qt.PointingHandCursor : Qt.ArrowCursor}
            TapHandler {
                enabled: strip.canExpand
                acceptedButtons: Qt.LeftButton
                onTapped: strip.expansionToggled()
            }
            CardTile {
                id: art
                backIndex: Theme.backIndex(entry.link.player, entry.link.location, cardData)
                x: 7
                y: Math.round((entry.height - entry.footer - height) / 2)
                width: Math.min(entry.width - badge.width - 20, Math.round((entry.height - entry.footer - (entry.option ? 5 : 13)) * 177 / 254))
                height: Math.round(width * 254 / 177)
                enabled: false
                compact: true
                muted: entry.negated
                opacity: entry.negated ? 0.81 : entry.detailOpacity
                cardData: entry.card
            }
            Column {
                x: art.x + art.width
                width: entry.width - x - 3
                y: Math.round((entry.height - entry.footer - height) / 2)
                spacing: entry.option ? 1 : 3
                DuelNumber {
                    id: badge
                    objectName: "chainNumber-" + number
                    number: entry.link.number || 0
                    accent: entry.side
                    height:width*0.65
                    width: entry.option && entry.link.lostTarget ? 54 : Math.max(64, Math.min(76, Math.round(entry.width * 0.44)))
                    anchors.horizontalCenter: parent.horizontalCenter
                    opacity: entry.detailOpacity
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: entry.link.player ? "对方" : "我方"
                    font.pixelSize: 14; font.bold: true
                    color: entry.side
                    opacity: entry.detailOpacity
                }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 3
                    Rectangle {
                        visible: entry.finished || entry.resolving
                        anchors.verticalCenter: parent.verticalCenter
                        width: 14; height: 14; radius: 7
                        color: entry.finished ? entry.statusColor : "transparent"
                        ControlIcon {
                            objectName: "chainStatusIcon-" + entry.link.number
                            anchors.centerIn: parent
                            width: entry.resolving ? 17 : 13; height: width
                            kind: entry.negated ? "close" : entry.finished ? "confirm" : "play"
                            ink: entry.resolving ? entry.statusColor : entry.negated ? "#301627" : "#10293a"
                        }
                    }
                    Text {
                        objectName: "chainStatus-" + entry.link.number
                        text: entry.negated ? "已无效" : entry.finished ? "已处理" : entry.resolving ? "处理中"
                            : strip.settling ? "待处理"
                            : entry.link.currentLocation===16 && entry.link.location!==16 ? "已送墓"
                            : entry.link.currentLocation===32 && entry.link.location!==32 ? "已除外"
                            : entry.link.confirmed===false ? "发动中"
                            : ({1:"卡组",2:"手牌",4:"怪兽区",8:"魔陷区",16:"墓地",32:"除外",64:"额外"})[entry.link.currentLocation || entry.link.location] || ""
                        font.pixelSize: 13
                        color: entry.statusColor
                        font.weight: entry.finished || entry.resolving ? Font.DemiBold : Font.Normal
                    }
                }
            }
            Text {
                id: optionText
                objectName: "chainOption-" + entry.link.number
                visible: entry.option.length > 0
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: cardName.top
                width: parent.width - 12
                text: entry.option
                textFormat: Text.PlainText
                color: entry.finished ? "#c0ad87" : "#ffdb8f"
                font.pixelSize: 14; font.weight: Font.DemiBold
                maximumLineCount: 1
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
            }
            ToolTip {
                id: choiceTip
                objectName: "chainOptionTip-" + entry.link.number
                visible: entry.hovered && optionText.visible && optionText.truncated
                text: entry.option
                width: Math.min(420, implicitWidth)
                contentItem: Text {
                    text: choiceTip.text
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    font.pixelSize: 15
                    color: Theme.text
                }
                background: Rectangle { color: Theme.panelRaised; border.color: Theme.borderSoft; radius: 4 }
            }
            Text {
                id: cardName
                x: 7; width: parent.width - 14
                anchors.bottom: parent.bottom; anchors.bottomMargin: entry.link.lostTarget?18:6
                text: entry.card.name || "#" + entry.code
                font.pixelSize: 14; font.bold: true
                color: entry.finished ? "#b2c3da" : Theme.text
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
            }
        }
    }
}
