import "Theme.js" as Theme
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// 展示层只保存服务器选项索引；卡名、位置与视觉排列不能替代响应索引。
Item {
    id: interaction
    property point presentationCenter: Qt.point(width / 2, height / 2)
    property var session: client.session
    property var ownExtraCards: []
    required property real handCardHeight
    readonly property var request: session.request
    readonly property var options: request.options || []
    readonly property bool commandRequest: request.message === 10 || request.message === 11
    readonly property bool chainRequest: request.message === 16
    readonly property var declineOption: chainRequest ? options.find(o => o.decline === true) : undefined
    property Item stage: interaction
    property Item playField
    property bool waiting:false
    property bool showSignal:true
    property point cueCenter:presentationCenter
    property real cellWidth:120
    property bool extraOccupied:false
    readonly property bool narrowCue:extraOccupied || (placeRequest && options.some(o=>o.location===4 && o.sequence>=5))
    property string phaseName:""
    property real clockWidth:160
    property var sizes: Theme.duelSizes
    readonly property bool actionRequest: commandRequest || chainRequest
    readonly property bool hiddenChoices: chainOptions.some(o=>!onBoard(o) && o.location!==1 && o.location!==64)
    readonly property var chainOptions: chainRequest ? options.filter(o => !o.decline) : []
    readonly property bool cardRequest: [15, 20, 23, 25, 26].indexOf(request.message) >= 0
    readonly property bool placeRequest: (request.message === 18 || request.message === 24)
        && options.every(o => (o.location === 4 && o.sequence < 7) || (o.location === 8 && o.sequence < 6))
        // 共享额外区的双方索引同时出现时，保留列表以免一个格子吞掉另一种选择。
        && !options.some(o => o.location === 4 && o.sequence >= 5 && options.some(other =>
            other.location === 4 && other.relativePlayer !== o.relativePlayer && other.sequence === 11 - o.sequence))
    readonly property bool handlesRequest: commandRequest || chainRequest || cardRequest || placeRequest
    readonly property bool needsGallery: cardRequest && selectionNeedsGallery()
    readonly property bool directSelection: placeRequest || (cardRequest && !needsGallery)
    readonly property var phaseOptions: commandRequest ? options.filter(o => o.phase !== undefined) : []
    readonly property var shuffleOption: request.message === 11 ? options.find(o => o.shuffleHand) : undefined
    readonly property var operationOptions: (commandRequest || chainRequest) ? options.filter(o=>o.operationEffect) : []
    readonly property bool canConfirm: (cardRequest || placeRequest) && request.message !== 26 && selected.length >= request.min && selected.length <= request.max
        && (request.message !== 23 || session.sumSelectionValid(request.serial, selected))
        && (request.message !== 20 || session.tributeSelectionValid(request.serial, selected))
    property var selected: []
    // 预选使用实例号，和协议选项下标分开。首张始终是调整。
    property var materialDraft: []
    readonly property bool previewing:!!request.synchroPlans
    readonly property var remainingPlans:previewing ? request.synchroPlans.filter(group=>
        materialDraft.every(id=>group.includes(id))) : []
    property var materialHistory:[]
    readonly property bool reselectable:!!request.extraSummonName && request.cancelable===true && !request.finishable
    function cancelSelection() {
        if(!request.cancelable)return
        session.cancelRequest(request.serial)
    }
    function pickMaterial(instance) {
        const at=materialDraft.indexOf(instance)
        if(at===0) {materialDraft=[];return}
        if(at>0) {materialDraft=materialDraft.filter(id=>id!==instance);return}
        if(optionsFor(instance).length) {materialDraft=[instance];return}
        if(!materialDraft.length || !remainingPlans.some(group=>group.includes(instance)))return
        const next=materialDraft.concat(instance)
        if(remainingPlans.some(group=>group.length===next.length && group.includes(instance))) {
            session.answerSynchro(request.serial,next)
        } else materialDraft=next
    }
    property var menuOptions: []
    property int menuSerial: -1
    property point menuOrigin: Qt.point(0, 0)
    property Item menuAnchor
    Binding {
        target:interaction.menuAnchor
        property:"actionMenuOpen"
        when:!!interaction.menuAnchor
        value:cardMenu.visible
    }
    property var galleryOptions: []
    property int gallerySerial: -1
    property string galleryTitle:""
    readonly property bool resumeSelection: needsGallery && gallerySerial===request.serial && !cardGallery.visible
    readonly property alias menu: cardMenu
    readonly property alias gallery: cardGallery
    readonly property alias extraDeck: extraDeckDialog
    // 自由行动不挡住阶段提示，中央格出现 BP / M2 按钮时才让位。
    readonly property bool centerRequested: replyWait.visible || (request.serial !== undefined
        && (!commandRequest || phaseOptions.some(o=>o.phase!==512)))
    readonly property bool promptOpen: cardGallery.visible || cardMenu.visible || extraDeckDialog.visible

    function selectionNeedsGallery() {
        if(request.message === 25) return true
        // 侧栏能直接点击，不代表选卡请求可以省略原版的候选面板。
        // SELECT_CARD / UNSELECT 的 0xf1 包括卡组、墓地、除外、额外和叠放素材。
        if(request.message === 15 || request.message === 26) {
            if(options.some(o => (o.location & 0xf1) !== 0 || !onBoard(o))) return true
            for(const player of [0,1]) {
                const hand = client.scene[player === 0 ? "ownHand" : "opponentHand"] || []
                if(hand.length >= 10 && options.filter(o => o.location === 2 && o.relativePlayer === player).length > 1) return true
            }
            return false
        }
        if(request.message === 23) return options.some(o => (o.location & 0xe) === 0 || !onBoard(o))
        return options.some(o => !onBoard(o))
    }

    function onBoard(option) {
        return !!option.instance && (option.location === 2 || option.location === 4
            || (option.location === 8 && option.sequence <= 5) || option.location === 16 || option.location === 32
            || (option.location === 64 && (client.scene[option.relativePlayer === 1 ? "opponentExtra" : "ownExtra"] || [])
                .some(c => c.instance === option.instance && (option.relativePlayer === 0 || (c.faceDown === false && c.known && c.code > 0)))))
    }
    function optionsFor(instance) { return options.filter(o => o.instance === instance && instance > 0) }
    function selectable(instance) {
        if(previewing && materialDraft.length && remainingPlans.some(group=>group.includes(instance)))return true
        return (commandRequest || chainRequest || cardRequest) && optionsFor(instance).length > 0
    }
    // 原版只有连锁选择将手牌/场上候选标为 is_selectable；普通指令只设置 cmdFlag。
    function activatable(instance) {
        return chainRequest && optionsFor(instance).some(o => !o.operationEffect && !o.decline
            && [2,4,8].indexOf(o.location) >= 0)
    }
    function zoneActivatable(player, location) {
        // 卡堆按区域提示，候选卡不必位于最上层；普通阶段的特殊召唤也会点亮区域。
        return (commandRequest || chainRequest) && [1,16,32,64].indexOf(location) >= 0
            && options.some(o => o.relativePlayer === player && o.location === location && !o.operationEffect && !o.decline
                && (chainRequest || o.action === "特殊召唤" || (location !== 1 && o.action === "发动效果")))
    }
    function chosen(instance) {
        if(previewing)return materialDraft.includes(instance)
        return cardRequest && (optionsFor(instance).some(o => selected.indexOf(o.index) >= 0 || o.alreadySelected)
            || (request.requiredCards || []).some(o => o.instance === instance && instance > 0))
    }
    function attackable(instance) {return commandRequest && optionsFor(instance).some(o=>o.action==="攻击")}
    function pendulumActivatable(card,sequence) {
        return commandRequest && (Number(card.type)&0x1000000)!==0 && !card.equipped
            && sequence===(client.session.info.rule>=4?0:6) && optionsFor(card.instance).some(o=>o.action==="特殊召唤")
    }
    function placeOption(relativePlayer, location, sequence) {
        if(!placeRequest) return -1
        const match = options.find(o => o.relativePlayer === relativePlayer && o.location === location && o.sequence === sequence)
        return match ? match.index : -1
    }
    function placeChosen(relativePlayer, location, sequence) {
        return selected.indexOf(placeOption(relativePlayer, location, sequence)) >= 0
    }
    function send(index, serial) { return session.answer(serial, [index]) }
    function toggle(index) {
        if(!options.some(o => o.index === index)) return
        if(request.message === 26) {
            const option=options.find(o=>o.index===index)
            if(option.instance && (request.materialHint || materialHistory.length))
                materialHistory=option.alreadySelected ? materialHistory.filter(id=>id!==option.instance)
                    : materialHistory.concat(option.instance)
            send(index, request.serial)
            return
        }
        let next = selected.slice()
        const at = next.indexOf(index)
        if(at >= 0) next.splice(at, 1)
        else if(next.length < request.max) next.push(index)
        selected = next
        if(at<0) {
            if(request.message === 20 || request.message === 23) {
                if(session.materialSelectionComplete(request.serial,next)) confirm()
            } else if(next.length === request.max || (request.message === 15 && next.length === options.length)) confirm()
        }
    }
    function confirm() { if(canConfirm) session.answer(request.serial, selected) }
    function activatePlace(relativePlayer, location, sequence) {
        const index = placeOption(relativePlayer, location, sequence)
        if(index >= 0) toggle(index)
    }
    function activateCard(instance, anchor) {
        if(previewing) {pickMaterial(instance);return}
        if(!actionRequest && !cardRequest) return
        activateOptions(optionsFor(instance), anchor)
    }
    function activateOptions(choices, anchor) {
        if(!choices.length) return
        if(actionRequest || choices.length > 1) {
            const order={"发动效果":0,"通常召唤":1,"特殊召唤":2,"盖放怪兽":3,"盖放魔陷":4,"改变表示":5,"攻击":6}
            const rank=o => o.operationEffect ? 8 : (order[o.action] === undefined ? 7 : order[o.action])
            const ordered = choices.slice().sort((a,b)=>rank(a)-rank(b) || a.index-b.index)
            menuOptions = ordered.map(option => {
                const peers=ordered.filter(other=>other.action===option.action)
                const detail=(option.description || "").trim()
                if(detail && (detail===option.action || (option.action==="发动效果" && detail==="发动")))
                    return Object.assign({},option,{description:peers.length>1 ? "选项 "+(peers.indexOf(option)+1) : ""})
                return peers.length>1 && !detail
                    ? Object.assign({},option,{description:"选项 "+(peers.indexOf(option)+1)+"（描述未收录）"}) : option
            })
            menuSerial = request.serial
            menuAnchor=anchor || null
            menuOrigin = anchor ? anchor.menuPoint(interaction) : Qt.point(width / 2, height / 2)
            cardMenu.open()
        } else toggle(choices[0].index)
    }
    function activateZone(relativePlayer, location) {
        if(relativePlayer === 0 && location === 64 && ownExtraCards.length) {
            extraDeckDialog.requestSerial = request.serial
            extraDeckDialog.open()
            return
        }
        if(!actionRequest) return
        const choices=options.filter(o=>o.relativePlayer===relativePlayer && o.location===location && !o.decline)
        if(!choices.length)return
        if(location===16 || location===32 || location===1){
            const groups=[]
            for(const option of choices){
                const key=option.instance || ("s"+(option.sequence ?? option.index))
                let entry=groups.find(e=>e.key===key)
                if(!entry){entry=Object.assign({},option,{key,choices:[]});groups.push(entry)}
                entry.choices.push(option)
            }
            const title=(relativePlayer?"对方":"我方")+({1:"卡组",16:"墓地",32:"除外"})[location]
            openGallery(groups,title)
        }else openGallery(choices)
    }
    function zoneSelectable(relativePlayer, location) {
        return (commandRequest || chainRequest) && (relativePlayer === 0 || relativePlayer === 1) && location > 0
            && options.some(o => o.relativePlayer === relativePlayer && o.location === location)
    }
    // 按钮提示与右键共用同一判断。撤回素材时，右键和取消整次召唤是不同操作。
    readonly property var undoMaterial:request.message===26 && !request.finishable && materialHistory.length
        ? options.find(o=>o.alreadySelected && o.instance===materialHistory[materialHistory.length-1]) : null
    readonly property string selectionShortcut:{
        if(previewing && materialDraft.length)return "draft"
        if((cardRequest || placeRequest) && !canConfirm && selected.length)return "undo"
        if(undoMaterial)return "unselect"
        if(cardRequest && selected.length && canConfirm)return "confirm"
        if(handlesRequest && request.cancelable && (!selected.length || request.message===26))return "cancel"
        return ""
    }
    function cancelOrFinish() {
        if(cardMenu.visible) {cardMenu.close();return}
        if(extraDeckDialog.visible) { extraDeckDialog.close(); return }
        if(request.message === 12 || request.message === 13) { session.answer(request.serial, [1]); return }
        if(chainRequest) {
            if(cardGallery.visible){cardGallery.close();return}
            declineChain()
            return
        }
        if(commandRequest) { cardGallery.close(); return }
        // 未满足条件时先撤回最后一次点选，空选时才按请求权限取消。
        switch(selectionShortcut) {
        case "draft":materialDraft=materialDraft.slice(0,-1);break
        case "undo":selected=selected.slice(0,-1);break
        case "unselect":toggle(undoMaterial.index);break
        case "confirm":confirm();break
        case "cancel":cancelSelection();break
        }
    }
    function openGallery(entries,title="") {
        galleryTitle=title
        galleryOptions=entries
        gallerySerial=request.serial
        galleryGrid.positionViewAtBeginning()
        cardGallery.open()
    }
    function showChoices() {
        if(cardRequest || chainRequest) openGallery(chainRequest ? chainOptions : options)
    }
    function declineChain() {
        if(chainRequest && declineOption) send(declineOption.index, request.serial)
    }
    function syncRequest() {
        // 新指令收到后，上一帧已按新序号打开的菜单仍然有效。
        if(extraDeckDialog.requestSerial!==request.serial)extraDeckDialog.close()
        if(menuSerial!==request.serial)cardMenu.close()
        if(gallerySerial!==request.serial){cardGallery.close();galleryOptions=[]}
        selected = []
        materialDraft=[]
        if(request.serial!==undefined) {
            // 连续选材可能只在首包给提示。只保留当前可撤回的实例，绝不沿用旧下标。
            materialHistory=request.message===26 ? materialHistory.filter(id=>
                options.some(o=>o.alreadySelected && o.instance===id)) : []
        }
        if(request.message === 26 && request.finishable && !options.some(o => !o.alreadySelected)) {
            session.cancelRequest(request.serial)
            return
        }
        if(chainRequest)client.playUiSound("question")
        if(needsGallery) showChoices()
    }
    onRequestChanged: Qt.callLater(syncRequest)
    Connections {
        target:interaction.session
        ignoreUnknownSignals:true
        function onChanged() {
            if(!interaction.session.active)interaction.materialHistory=[]
        }
    }
    Component.onCompleted: Qt.callLater(syncRequest)
    ExtraDeckDialog {
        id: extraDeckDialog
        parent: interaction
        presentationCenter: interaction.presentationCenter
        cards: interaction.ownExtraCards
        viewOnlyResponse: interaction.chainRequest && choices.length===0
        tileHeight: interaction.handCardHeight
        choices: interaction.actionRequest || interaction.cardRequest
            ? interaction.options.filter(o => o.relativePlayer === 0 && o.location === 64 && !o.decline) : []
        onChosen: (options, anchor) => {
            if(requestSerial !== interaction.request.serial || !opened) return
            if(options.length > 1) {
                interaction.activateOptions(options, anchor)
            } else if(interaction.actionRequest) {
                interaction.send(options[0].index, requestSerial)
            } else if(interaction.cardRequest) {
                interaction.toggle(options[0].index)
                close()
            }
        }
    }
    UiButton {
        objectName: "operationEffectsButton"
        anchors.right: parent.right;anchors.top: parent.top;anchors.rightMargin: 24;anchors.topMargin: 78
        visible: interaction.operationOptions.length>0
        enabled: interaction.actionRequest
        text: "适用效果 · " + interaction.operationOptions.length
        onClicked: interaction.openGallery(interaction.operationOptions)
        SelectionOutline {anchors.fill: parent;accent: Theme.available}
    }

    Label {
        id: replyWait
        objectName: "duelReplyWait"
        parent: interaction.stage
        z: 20
        readonly property int seconds: interaction.session.replyWaitSeconds ?? -1
        visible: interaction.showSignal && seconds >= 0 && interaction.request.serial === undefined
        scale: interaction.sizes.cue / 100
        x: interaction.cueCenter.x - width / 2
        y: interaction.cueCenter.y - height / 2
        text: "等待服务器响应" + (seconds > 0 ? " · " + seconds + " 秒" : "")
        color: seconds >= 3 ? "#ffb174" : Theme.gold
        font.pixelSize: 16
        font.weight: Font.DemiBold
        leftPadding: 42; rightPadding: tip.visible ? tip.width + 30 : 16
        topPadding: 9; bottomPadding: 9
        IconAction {
            id: tip
            objectName: "sendTipButton"
            visible: replyWait.seconds >= 3 && interaction.session.active && interaction.session.joined
            anchors.right: parent.right; anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            height: 30; iconSize: 16; caption: true
            symbol: sent.running ? "confirm" : "send"
            text: "发送 /tip"
            hint: "操作后一直没有响应时，可向房间发送 /tip"
            enabled: !sent.running
            onClicked: if (interaction.session.sendChat("/tip")) sent.restart()
            onVisibleChanged: if (!visible) sent.stop()
            Timer { id: sent; interval: 1500 }
            Rectangle {
                x: -5; anchors.verticalCenter: parent.verticalCenter
                width: 1; height: 16; color: Qt.alpha(replyWait.color, 0.5)
            }
        }
        background: DuelPromptFrame { accent: replyWait.color; compact: true }
        Row {
            x: 14; anchors.verticalCenter: parent.verticalCenter
            spacing: 3
            Repeater {
                model: 3
                Rectangle {
                    required property int index
                    width: 5; height: 5; radius: 3
                    color: replyWait.color
                    SequentialAnimation on opacity {
                        running: replyWait.visible
                        loops: Animation.Infinite
                        PauseAnimation { duration: index * 130 }
                        NumberAnimation { from: 0.35; to: 1; duration: 220 }
                        NumberAnimation { to: 0.35; duration: 320 }
                        PauseAnimation { duration: (2 - index) * 130 }
                    }
                }
            }
        }
    }
    readonly property alias hoveredResponse: turnSignal.hoveredResponse
    TurnSignal {
        id:turnSignal
        parent:interaction.stage
        anchors.fill:parent;z:20
        controller:interaction
        waiting:interaction.waiting
        enabled:interaction.showSignal
        opacity:enabled ? interaction.opacity : 0
    }
    Popup {
        id: cardMenu
        objectName: "cardActionMenu"
        parent: interaction
        padding:4
        FontMetrics {id:actionFont;font.pixelSize:15;font.weight:Font.DemiBold}
        FontMetrics {id:detailFont;font.pixelSize:13}
        width:Math.min(interaction.width-16,268,Math.max(112,...interaction.menuOptions.map(o=>
            Math.ceil(Math.max(actionFont.advanceWidth(o.action || o.label || ""),
                               detailFont.advanceWidth(o.description || "")))+56)))
        background:Rectangle {
            radius:12
            gradient:Gradient {
                GradientStop {position:0;color:"#f31c3652"}
                GradientStop {position:1;color:"#f509192e"}
            }
            border.color:"#8098d9ef"
        }
        x: Math.max(8, Math.min(interaction.width-width-8, interaction.menuOrigin.x-width/2))
        y: Math.max(8, Math.min(interaction.height-implicitHeight-8, interaction.menuOrigin.y-implicitHeight-10))
        closePolicy: Popup.CloseOnPressOutside
        enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 120 } }
        exit: Transition { NumberAnimation { property: "opacity"; to: 0; duration: 80 } }
        MouseArea {
            parent: cardMenu.contentItem.parent; anchors.fill: parent; z: 10000
            acceptedButtons: Qt.RightButton
            onClicked: cardMenu.close()
        }
        contentItem: Column {
            spacing: 2
            Repeater {
                model: interaction.menuOptions
                delegate: ItemDelegate {
                    id: menuOption
                    required property var modelData
                    objectName: "cardAction-" + modelData.index
                    width: cardMenu.availableWidth
                    height: Math.max(36, menuLabel.implicitHeight + 14)
                    leftPadding:34;rightPadding:10;topPadding:(height-menuLabel.implicitHeight)/2;bottomPadding:topPadding
                    hoverEnabled:true
                    readonly property string actionText:modelData.action || modelData.label || ""
                    readonly property bool lit:hovered || activeFocus
                    Accessible.name:actionText
                    Accessible.description:modelData.description || ""
                    background:Rectangle {
                        radius:8
                        color:menuOption.down ? "#704588a5" : menuOption.lit ? "#403e87ad" : "transparent"
                        Canvas {
                            x:8;anchors.verticalCenter:parent.verticalCenter
                            width:18;height:18
                            onPaint:{
                                const c=getContext("2d")
                                c.reset();c.translate(9,9)
                                c.strokeStyle="#a8e6fa";c.fillStyle="#a8e6fa"
                                c.lineWidth=1.6;c.lineCap="round";c.lineJoin="round"
                                c.beginPath()
                                if(menuOption.actionText==="发动效果" || menuOption.actionText==="适用效果"){
                                    c.moveTo(0,-8)
                                    for(let i=0;i<4;++i){c.quadraticCurveTo(1,-1,8,0);c.rotate(Math.PI/2)}
                                    c.fill()
                                }else if(menuOption.actionText.endsWith("召唤")){
                                    c.moveTo(-6,1);c.lineTo(0,-5);c.lineTo(6,1)
                                    if(menuOption.actionText==="特殊召唤"){c.moveTo(-6,6);c.lineTo(0,0);c.lineTo(6,6)}
                                    c.stroke()
                                }else if(menuOption.actionText.startsWith("盖放")){
                                    c.roundedRect(-5,-7,10,14,2,2);c.moveTo(-2,0);c.lineTo(2,0);c.stroke()
                                }else if(menuOption.actionText==="改变表示"){
                                    c.arc(0,0,6,0,Math.PI*1.65)
                                    c.moveTo(-1,-8);c.lineTo(3,-5);c.lineTo(-1,-3);c.stroke()
                                }else{
                                    c.moveTo(-3,-5);c.lineTo(2,0);c.lineTo(-3,5);c.stroke()
                                }
                            }
                        }
                    }
                    contentItem: Column {
                        id:menuLabel
                        spacing:2
                        Text {
                            width:parent.width
                            text:menuOption.actionText
                            font:actionFont.font;color:Theme.text
                            wrapMode:Text.Wrap
                        }
                        Text {
                            width:parent.width
                            text:menuOption.modelData.description || ""
                            visible:text.length>0
                            font:detailFont.font;color:"#bed9ed"
                            wrapMode:Text.Wrap
                        }
                    }
                    onClicked: {
                        client.playUiSound("button")
                        if(interaction.menuSerial !== interaction.request.serial) return
                        cardMenu.close()
                        if(interaction.actionRequest) interaction.send(modelData.index, interaction.menuSerial)
                        else interaction.toggle(modelData.index)
                    }
                }
            }
        }
    }
    AnimatedDialog {
        id: cardGallery
        background: DuelPromptFrame {}
        duelPanel:true
        objectName: "cardChoiceGallery"
        parent: interaction
        presentationCenter: interaction.presentationCenter
        width: Math.min(760, interaction.width - 24)
        height: Math.min(470, interaction.height - 24)
        title: interaction.galleryTitle || (interaction.actionRequest ? "选择要操作的卡片" : interaction.request.title || "选择卡片")
        modal: false
        closePolicy: Popup.NoAutoClose
        ColumnLayout {
            anchors.fill: parent
            RowLayout {
                Layout.fillWidth: true
                Layout.minimumHeight: 24; Layout.maximumHeight: 24
                Label {
                    text: interaction.actionRequest ? "可选操作" : "已选 " + interaction.selected.length + " / " + (interaction.request.max || 0)
                    color: Theme.own
                }
                Label {
                    Layout.fillWidth: true; Layout.minimumWidth: 0
                    readonly property var requiredCards: interaction.request.requiredCards || []
                    text: requiredCards.length ? "必选：" + requiredCards.map(c => c.label).join("、") : ""
                    color: Theme.secondary; elide: Text.ElideRight; textFormat: Text.PlainText
                    HoverHandler { id: requiredHover }
                    ToolTip.visible: truncated && requiredHover.hovered
                    ToolTip.text: text
                }
            }
            GridView {
                id: galleryGrid
                objectName: "galleryGrid"
                Layout.fillWidth: true; Layout.fillHeight: true
                clip: true; cellWidth: 136; cellHeight: 206
                model: interaction.galleryOptions
                ScrollBar.vertical: ScrollBar {}
                delegate: Column {
                    id: galleryCard
                    required property var modelData
                    width: 128; spacing: 6; topPadding: 6
                    CardTile {
                        id: galleryTile
                        backIndex: Theme.backIndex(galleryCard.modelData.relativePlayer, galleryCard.modelData.location, cardData)
                        objectName: "galleryCard-" + galleryCard.modelData.index
                        width: 112; height: width * 254 / 177
                        anchors.horizontalCenter: parent.horizontalCenter
                        cardData: galleryCard.modelData.code ? client.cardInfo(galleryCard.modelData.code)
                            : ({code: 0, kind: "hidden", name: "未公开卡片", known: false, empty: false})
                        chosen: interaction.selected.indexOf(galleryCard.modelData.index) >= 0 || galleryCard.modelData.alreadySelected === true
                        selectable: true; compact: true
                        ToolTip.text: galleryCard.modelData.description || galleryCard.modelData.label || ""
                        previewByCode: true
                        onClicked: {
                            if(interaction.gallerySerial !== interaction.request.serial) return
                            const entry=galleryCard.modelData
                            if(entry.choices?.length>1) interaction.activateOptions(entry.choices,galleryTile)
                            else if(interaction.actionRequest) interaction.send(entry.index,interaction.gallerySerial)
                            else interaction.toggle(entry.index)
                        }
                    }
                    Label {
                        width: parent.width; horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight; font.pixelSize: 12
                        text: (interaction.request.message === 25 && interaction.selected.indexOf(galleryCard.modelData.index) >= 0
                            ? (interaction.selected.indexOf(galleryCard.modelData.index) + 1) + ". " : "")
                            + (galleryCard.modelData.choices?.length>1 ? "选择操作" : galleryCard.modelData.action || galleryCard.modelData.label)
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                UiButton { primary: true; text: "确认选择"; visible: !interaction.actionRequest; enabled: interaction.canConfirm; onClicked: interaction.confirm() }
                UiButton { text: interaction.request.cancelLabel || "取消"; visible: interaction.request.cancelable === true; onClicked: interaction.cancelSelection() }
                Label {
                    Layout.fillWidth: true; Layout.minimumWidth: 0
                    text: interaction.gallerySerial === interaction.request.serial ? interaction.session.error : ""
                    color: Theme.error
                    textFormat: Text.PlainText; elide: Text.ElideRight
                    HoverHandler { id: galleryErrorHover }
                    ToolTip.visible: truncated && galleryErrorHover.hovered
                    ToolTip.text: text
                }
                IconAction {symbol:"reset";caption:true;text:"清空";visible:interaction.cardRequest && interaction.selected.length>0;onClicked:interaction.selected=[]}
                IconAction {
                    objectName: "collapseGallery"
                    symbol: interaction.actionRequest ? "close" : "view"
                    caption: !interaction.actionRequest
                    text: interaction.actionRequest ? "关闭" : "查看场地"
                    onClicked: cardGallery.close()
                }
            }
        }
        rightClickEnabled: true
        onRightClicked: if(interaction.gallerySerial === interaction.request.serial)interaction.cancelOrFinish()
    }
}
