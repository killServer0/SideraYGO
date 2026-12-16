import QtQuick
import QtQuick.Controls
import "Theme.js" as Theme
import "EffectText.js" as EffectText

// 以服务器请求为准。对方回合中出现响应机会时，下沿接替上沿。
Item {
    id: signalBar
    required property var controller
    property bool waiting: false
    readonly property bool responding: controller.chainRequest
    readonly property bool choosing: controller.placeRequest || controller.cardRequest
    readonly property bool mine: controller.request.serial !== undefined
    readonly property bool theirs: !mine && waiting
    readonly property color ink: theirs ? "#ff97ab" : responding ? "#ffce70" : choosing ? "#9dc5ff" : "#60f6dc"
    readonly property string description: theirs ? "对方正在思考"
        : responding ? (sourceLink ? rank.text+(sourceLink.player ? "对方" : "我方")+sourceName+suffix.text+(question ? "，"+question : "") : controller.request.title || "请选择发动的卡片")
            + (controller.declineOption ? " · 右键不连锁" : "")
        : controller.commandRequest ? "轮到我方行动" : (controller.request.title || "轮到我方选择")
    readonly property var request: controller.request
    readonly property bool direct: controller.directSelection
    readonly property bool chain: responding && request.respondingToChain === true
    readonly property bool trigger: responding && request.triggerChoice === true
    readonly property var sourceLink: chain && !trigger ? request.responseLink || null : null
    readonly property var sourceCard: sourceLink?.code ? client.cardInfo(sourceLink.code) : null
    readonly property string sourceName: sourceCard?.name && sourceCard.kind!=="unknown" ? "「"+sourceCard.name+"」" : ""
    readonly property string effectNumber: {
        if(!sourceName)return ""
        const part=EffectText.linkHighlight(client,(sourceCard.text || "").replace(/\r\n?/g,"\n"),sourceLink)
        const number=part?.text.match(/^\s*([①-⑳])\s*[：:]/)
        return number ? number[1] : ""
    }
    readonly property var hoveredResponse: sourceTitle.hovered ? sourceLink : null
    readonly property bool emptyResponse: responding && !controller.chainOptions.length
    readonly property bool effect:request.message===12
    readonly property string timing: {
        if(theirs)return "对方思考中"
        if(controller.commandRequest)return request.message===10 ? "战斗行动" : "自由行动"
        if(chain)return "连锁响应"
        const event=request.eventContext
        if(event && event!=="描述未收录")return event.replace(/^怪兽(特殊召唤|反转召唤|召唤)成功$/, "$1成功时")
        if(trigger || request.effectDescription===221)return "诱发时点"
        if(responding)return "自由时点"
        return controller.phaseName
    }
    readonly property string selectionHint:direct ? (request.title || "").split("\n").slice(0,-1).join(" ") : ""
    readonly property string context:request.extraSummonName || (request.message===26 ? "" : selectionHint)
    readonly property string detail: {
        if(!direct || controller.previewing)return ""
        if(request.message===23 && request.materialHint!==512 && request.sumTarget!==undefined)
            return "合计 "+(request.sumMode ? "≥ " : "= ")+request.sumTarget
        if(request.message===20 && request.tributeMin!==undefined)
            return "总计 "+request.tributeMin+(request.tributeMin===request.tributeMax ? "" : "–"+request.tributeMax)
        if((request.message===15 || controller.placeRequest) && request.max>1)
            return controller.selected.length+" / "+request.max
        return ""
    }
    readonly property string question: {
        if(theirs)return "对方思考中"
        if(responding) {
            if(emptyResponse)return "无可发动"
            if(!controller.declineOption)return "必须发动"
            if(trigger)return "是否发动诱发效果？"
            // 连锁时由发动事实本身充当标题，下面只保留操作。自由时点才需要提问。
            if(sourceLink)return ""
            if(chain)return request.eventContext && request.eventContext!=="描述未收录" ? request.eventContext : "有卡片效果发动"
            return timing+"，是否发动效果？"
        }
        if(direct) {
            if(controller.previewing)return controller.materialDraft.length ? "选择非调整素材" : "选择调整"
            if(request.message===26) {
                if(selectionHint)return selectionHint
                if(request.materialHint===512)return "选择同调素材"
                return controller.reselectable || request.materialHint || controller.materialHistory.length ? "选择素材" : "选择卡片"
            }
            if(controller.reselectable)return "选择素材"
            if(controller.placeRequest)return "选择区域"
            if(request.message===20 && detail)return "选择解放"
            if(request.message===23 && detail)return "选择卡片"
            const task=(request.title || "选择卡片").split("\n").pop()
            if(request.message===15 && /^选择 \d+–\d+ 张卡$/.test(task) && request.min===request.max)
                return "选择卡片"
            return task
        }
        return "我方行动"
    }
    readonly property bool decoration: Window.window?.appearance?.light ?? true
    visible: controller.showSignal && (mine || theirs)
    objectName:"turnSignal"
    Accessible.role:Accessible.StaticText
    Accessible.name:description
    Item {
        id: rail
        width:parent.width-20;height:4;x:10
        y:signalBar.theirs?1:parent.height-height-1
        Repeater {
            model:3
            delegate:Rectangle {
                required property int index
                anchors.centerIn:parent;width:parent.width;height:[18,9,3][index];radius:height/2
                opacity:[0.09,0.19,0.98][index]
                gradient:Gradient {
                    orientation:Gradient.Horizontal
                    GradientStop {position:0;color:"transparent"}
                    GradientStop {position:0.14;color:signalBar.ink}
                    GradientStop {position:0.5;color:index===2?"white":signalBar.ink}
                    GradientStop {position:0.86;color:signalBar.ink}
                    GradientStop {position:1;color:"transparent"}
                }
            }
        }
        Rectangle {
            objectName:"turnRailSweep"
            visible:signalBar.decoration
            y:0;width:parent.width*0.18;height:3;radius:2
            gradient:Gradient {
                orientation:Gradient.Horizontal
                GradientStop {position:0;color:"transparent"}
                GradientStop {position:0.5;color:"#cbffffff"}
                GradientStop {position:1;color:"transparent"}
            }
            SequentialAnimation on x {
                running:signalBar.visible && signalBar.decoration
                loops:Animation.Infinite
                NumberAnimation {from:0;to:rail.width*0.82;duration:1800;easing.type:Easing.InOutSine}
                NumberAnimation {to:0;duration:1800;easing.type:Easing.InOutSine}
            }
        }
    }
    // 金色侧光只在等待响应期间出现。光带不接收输入，也不压住手牌和场地。
    Repeater {
        model: signalBar.visible && signalBar.responding && signalBar.decoration ? 2 : 0
        delegate: Rectangle {
            required property int index
            width: Math.min(65,parent.width*0.08)
            height: parent.height-10
            x: index ? parent.width-width : 0
            y: 5
            rotation: index ? 180 : 0
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position:0; color:"#4affbd4d" }
                GradientStop { position:0.12; color:"#24ffbd4d" }
                GradientStop { position:1; color:"transparent" }
            }
            SequentialAnimation on opacity {
                loops:Animation.Infinite
                NumberAnimation {from:0.55;to:1;duration:850;easing.type:Easing.InOutSine}
                NumberAnimation {to:0.55;duration:850;easing.type:Easing.InOutSine}
            }
        }
    }
    // 左下角固定留给时点；不放跳过按钮、候选卡或操作指令。
    Column {
        id: clock
        objectName:"timingClock"
        transformOrigin: Item.BottomLeft
        scale: controller.sizes.clock / 100
        visible:signalBar.timing.length>0
        anchors.left:parent.left;anchors.leftMargin:14
        anchors.bottom:parent.bottom;anchors.bottomMargin:13
        width:controller.clockWidth
        spacing:2
        Text {
            objectName:"timingPhase"
            visible:text.length>0 && text!==signalBar.timing
            text:controller.phaseName
            width:parent.width
            color:"#d7e5ff"
            font.pixelSize:Math.round(Math.max(21,Math.min(27,controller.clockWidth*0.135)))
            fontSizeMode:Text.HorizontalFit;minimumPixelSize:18
            font.weight:Font.DemiBold
        }
        TextMetrics {
            id:minimumTimingSize
            text:timingLabel.text
            font.family:timingLabel.font.family
            font.pixelSize:timingLabel.minimumPixelSize
            font.weight:timingLabel.font.weight
        }
        Text {
            id:timingLabel
            objectName:"timingEvent"
            width:parent.width
            text:signalBar.timing
            color:signalBar.responding || signalBar.effect ? Theme.gold : signalBar.ink
            font.pixelSize:Math.round(Math.max(28,Math.min(36,controller.clockWidth*0.18)))
            font.weight:Font.DemiBold
            // 先判断最小字号能否排成一行，避免换行后再缩字仍保留空白的第二行。
            fontSizeMode:Text.HorizontalFit;minimumPixelSize:20
            maximumLineCount:minimumTimingSize.advanceWidth<=width ? 1 : 2
            wrapMode:maximumLineCount===1 ? Text.NoWrap : Text.WrapAnywhere
            verticalAlignment:Text.AlignBottom
            elide:Text.ElideRight
            HoverHandler {id:eventHover}
            ToolTip.visible:eventHover.hovered && truncated
            ToolTip.text:text
        }
    }
    // 外观按内容留白。只有操作按钮接收点击，面板边缘允许点到下方的卡。
    Item {
        id: cue
        objectName:"timingCue"
        scale: controller.sizes.cue / 100
        readonly property bool resume:controller.resumeSelection
        readonly property bool response:signalBar.responding
        readonly property bool yielding:!resume && (response || signalBar.direct)
            && (controller.menu.visible || !!controller.playField?.hoveredCenterCard?.visible)
        // 看卡时保留待响应的提示，但立即把鼠标交给卡片。
        readonly property bool dimmed:yielding && response
        readonly property int fadeTime:yielding ? 65 : 100
        opacity:dimmed ? 0.48 : yielding ? 0 : 1
        enabled:!yielding
        Behavior on opacity {NumberAnimation {duration:cue.fadeTime;easing.type:Easing.OutQuad}}
        readonly property bool hasActions:actions.width>0
        visible:!controller.gallery.visible && (response || signalBar.direct || resume)
        TextMetrics {id:questionSize;font:questionLabel.font;text:questionLabel.text}
        TextMetrics {id:contextSize;font:contextLabel.font;text:contextLabel.text}
        TextMetrics {id:detailSize;font:detailLabel.font;text:signalBar.detail}
        readonly property real detailWidth:signalBar.detail ? Math.ceil(detailSize.advanceWidth)+10 : 0
        readonly property real textWidth:Math.ceil(Math.max(questionSize.advanceWidth+detailWidth,contextSize.advanceWidth,
            signalBar.sourceLink ? sourceLine.naturalWidth : 0))
        readonly property real side:22
        readonly property real contextHeight:signalBar.sourceLink ? sourceLine.height+(signalBar.question ? 3 : 0)
            : signalBar.context ? Math.ceil(contextSize.height)+3 : 0
        readonly property real topPad:12
        readonly property real rowGap:response ? 8 : 5
        readonly property real bottomPad:10
        // 回退字体的汉字可能很窄，按按钮所需宽度保留操作空间。
        readonly property real actionInset:14
        readonly property real minActionWidth:actions.pair ? 118 : hasActions ? 96 : 0
        readonly property real contentWidth:resume ? resumeButton.implicitContentWidth+28
            : Math.max(textWidth+2*side,minActionWidth+2*actionInset)
        readonly property real responseLimit:Math.min(440,(signalBar.width-24)/scale)
        width:Math.min(Math.ceil(contentWidth),response ? responseLimit : 296)
        height:resume ? 42 : questionRow.height+contextHeight
            + (hasActions ? topPad+rowGap+actions.height+bottomPad : 2*topPad)
        x:controller.cueCenter.x-width/2
        y:controller.cueCenter.y-height/2
        // 标题和背景不接收点击，按钮继续按相邻卡片的实际范围避让。
        DuelPromptFrame {
            id:backdrop
            objectName:"timingShadow"
            // 叠加父级的 48% 后，底色仅保留 16%。
            opacity:cue.dimmed ? 1/3 : 1
            Behavior on opacity {NumberAnimation {duration:cue.fadeTime;easing.type:Easing.OutQuad}}
            visible:!cue.resume
            anchors.centerIn:parent
            fadeWidth:cue.response ? 48 : 0
            width:parent.width+(cue.response ? 2*fadeWidth-cue.side : 24)
            height:parent.height
            accent:cue.response ? Theme.gold : Theme.own
            ribbon:true
            compact:true
            // 只展开底色。重复悬停、切换菜单和倒计时刷新不重播，也不移动点击范围。
            readonly property int responseSerial:cue.response ? signalBar.request.serial ?? -1 : -1
            onResponseSerialChanged: {
                spread.stop()
                if(responseSerial>=0 && signalBar.decoration)spread.restart()
                else stretch.xScale=1
            }
            transform:Scale {id:stretch;origin.x:backdrop.width/2}
            NumberAnimation {
                id:spread;target:stretch;property:"xScale"
                from:Math.max(0.76,cue.width/backdrop.width);to:1;duration:145;easing.type:Easing.OutCubic
            }
        }
        Column {
            visible:!cue.resume
            x:cue.side
            width:Math.max(0,parent.width-2*x)
            spacing:3
            y:cue.hasActions ? Math.min(cue.topPad,actions.y-height-5) : (parent.height-height)/2
            Item {
                id:sourceLine
                objectName:"chainSource"
                visible:!!signalBar.sourceLink
                anchors.horizontalCenter:parent.horizontalCenter
                readonly property color ink:signalBar.sourceLink?.player ? Theme.opponent : Theme.own
                // 先按整句测量，不用换行后的宽度反推布局。卡名略微缩小仍放不下时，整段效果文字另起一行。
                TextMetrics {id:nameSize;font:sourceTitle.font;text:sourceTitle.text}
                TextMetrics {id:compactName;font.pixelSize:18;font.bold:true;text:sourceTitle.text}
                readonly property real labelWidth:Math.ceil(nameSize.advanceWidth)+rank.width
                readonly property bool split:Math.ceil(compactName.advanceWidth)+rank.width+suffix.width > cue.responseLimit-2*cue.side
                readonly property real naturalWidth:split ? Math.max(labelWidth,suffix.width) : labelWidth+suffix.width
                readonly property real titleHeight:Math.max(sourceTitle.height,rank.height)
                width:Math.min(parent.width,naturalWidth)
                height:split ? titleHeight+suffix.height+1 : Math.max(titleHeight,suffix.height)
                Text {
                    id:rank
                    objectName:"chainSourceRank"
                    text:signalBar.sourceLink?.number>1 ? "C"+signalBar.sourceLink.number+"  " : ""
                    color:sourceLine.ink
                    font.pixelSize:14;font.bold:true
                    y:(sourceLine.titleHeight-height)/2
                }
                Text {
                    id:sourceTitle
                    objectName:"chainSourceName"
                    text:signalBar.sourceName;textFormat:Text.PlainText
                    x:rank.width
                    width:Math.max(0,parent.width-x-(sourceLine.split ? 0 : suffix.width))
                    fontSizeMode:Text.HorizontalFit;minimumPixelSize:14
                    maximumLineCount:1;elide:Text.ElideRight
                    horizontalAlignment:Text.AlignHCenter
                    font.pixelSize:20;font.bold:true
                    color:sourceLine.ink
                    font.underline:hovered
                    readonly property bool hovered:nameHover.hovered && visible && enabled && !!text
                    HoverHandler {id:nameHover}
                    onHoveredChanged:if(hovered)Window.window.previewOnHover(sourceTitle,()=>{
                        if(signalBar.sourceLink)client.inspectEffect(signalBar.sourceLink)
                    })
                }
                Text {
                    id:suffix
                    objectName:"chainSourceEffect"
                    text:signalBar.sourceName ? "的"+signalBar.effectNumber+"效果发动" : "效果发动"
                    font.pixelSize:17;font.weight:Font.DemiBold
                    color:signalBar.sourceName ? Theme.gold : sourceLine.ink
                    x:sourceLine.split ? (parent.width-width)/2 : parent.width-width
                    y:sourceLine.split ? sourceLine.titleHeight+1 : (parent.height-height)/2
                }
            }
            Text {
                width:parent.width
                id:contextLabel
                objectName:"timingContext"
                visible:text.length>0 && !signalBar.sourceLink
                text:signalBar.context
                color:"#bed6ee"
                font.pixelSize:14
                style:Text.Raised;styleColor:"#050c1a"
                horizontalAlignment:Text.AlignHCenter
                elide:Text.ElideRight
            }
            Item {
                id:questionRow
                visible:height>0
                width:parent.width
                height:signalBar.question ? Math.ceil(questionSize.height) : 0
                Text {
                    id:questionLabel
                    objectName:"timingQuestion"
                    width:Math.max(0,parent.width-cue.detailWidth)
                    x:Math.max(0,(width-questionSize.advanceWidth)/2)
                    anchors.verticalCenter:parent.verticalCenter
                    text:signalBar.question
                    font.pixelSize:cue.response ? 19 : 18;font.weight:Font.DemiBold
                    color:cue.response ? "#fff4db" : "#e6faff";style:Text.Raised;styleColor:"#050c1a"
                    fontSizeMode:Text.HorizontalFit;minimumPixelSize:14
                    elide:Text.ElideRight
                }
                Text {
                    id:detailLabel
                    objectName:"timingDetail"
                    anchors.baseline:questionLabel.baseline
                    x:questionLabel.x+Math.min(questionLabel.width,questionSize.advanceWidth)+10
                    text:signalBar.detail
                    font.pixelSize:15;font.weight:Font.DemiBold
                    color:"#a9def1";style:Text.Raised;styleColor:"#050c1a"
                }
            }
        }
        UiButton {
            id:resumeButton
            objectName:"expandGallery"
            anchors.centerIn:parent
            width:parent.width
            height:parent.height
            visible:cue.resume
            primary:true
            font.pixelSize:16
            leftPadding:3;rightPadding:3
            text:"继续选卡"+(controller.selected.length ? "   "+controller.selected.length+" / "+controller.request.max : "")
            background:DuelPromptFrame {
                ribbon:true;compact:true
                width:resumeButton.width+24;x:-12
                accent:resumeButton.down ? Theme.muted : resumeButton.hovered || resumeButton.activeFocus ? "#ffffff" : Theme.own
            }
            contentItem:Text {
                text:resumeButton.text;font:resumeButton.font;color:"#ccf6ff"
                horizontalAlignment:Text.AlignHCenter;verticalAlignment:Text.AlignVCenter
            }
            property int pressedSerial:-1
            onPressed:pressedSerial=controller.request.serial
            onClicked:if(cue.resume && pressedSerial===controller.request.serial)controller.gallery.open()
        }
        Row {
            id:actions
            x:(parent.width-width)/2
            // 空间紧张时只收紧按钮的点击范围，文字和外框不随格子缩小。
            readonly property real available:Math.max(0,Math.min(parent.width-2*cue.actionInset,
                controller.narrowCue ? (controller.cellWidth-4)/cue.scale : Infinity))
            y:Math.min(parent.height-height-cue.bottomPad,parent.height/2+controller.cellWidth*0.46/cue.scale-height)
            spacing:actions.pair && actions.available<90 ? 3 : 6
            readonly property bool pair:signalBar.responding ? controller.hiddenChoices && !!controller.declineOption
                : controller.request.cancelable===true && controller.canConfirm
            component TimingButton: UiButton {
                id:button
                // 即使没有先收到悬停事件，按下卡面也不能触发“不连锁”。
                containmentMask:QtObject {
                    function contains(point:point):bool {
                        return point.x>=0 && point.x<button.width && point.y>=0 && point.y<button.height
                            && !controller.playField?.overCenterMonster(button,point)
                    }
                }
                height:31
                width:actions.pair ? (actions.available-actions.spacing)/2 : Math.min(102,actions.available)
                font.pixelSize:actions.pair && actions.available<90 ? 12 : 14
                font.weight:Font.DemiBold
                leftPadding:1;rightPadding:1
                property int pressedSerial:-1
                signal accepted()
                onPressed:pressedSerial=controller.request.serial
                onClicked:if(pressedSerial===controller.request.serial)accepted()
                property bool rightClick:false
                property bool rightClickUndo:false
                TextMetrics {id:actionText;font:button.font;text:button.text}
                readonly property bool showMouse:(rightClick || rightClickUndo) && width>=Math.ceil(actionText.advanceWidth)+23
                readonly property bool lit:hovered || activeFocus
                Accessible.description:rightClickUndo ? "右键撤回上一张素材" : rightClick ? "右键"+text : ""
                background:Rectangle {
                    radius:height/2
                    color:button.down ? "#9a27415a" : button.lit ? "#503d6281" : "transparent"
                    border.color:button.activeFocus ? Theme.own : "transparent"
                }
                contentItem:Text {
                    text:button.text
                    font:button.font
                    leftPadding:button.showMouse ? 19 : 0
                    horizontalAlignment:Text.AlignHCenter
                    verticalAlignment:Text.AlignVCenter
                    elide:Text.ElideRight
                    color:button.lit ? "#fffdf5" : button.primary ? "#a3f1ef" : cue.response ? Theme.secondary : "#f5d699"
                    style:Text.Raised;styleColor:"#040d1c"
                    Canvas {
                        opacity:cue.response && !button.lit ? 0.82 : 1
                        objectName:"rightClickHint"
                        visible:button.showMouse
                        onVisibleChanged:if(visible)requestPaint()
                        width:14;height:18
                        anchors.verticalCenter:parent.verticalCenter
                        x:Math.round((parent.width-parent.contentWidth-19)/2)
                        onPaint:{
                            const c=getContext("2d")
                            c.reset()
                            c.strokeStyle="#eaf4ff";c.lineWidth=1.25
                            c.beginPath()
                            c.roundedRect(1,1,12,16,5.5,5.5)
                            c.stroke()
                            c.fillStyle=button.primary ? "#95e9f4" : "#ffd47b";c.beginPath()
                            c.moveTo(7.5,1);c.quadraticCurveTo(13,1,13,7)
                            c.lineTo(7.5,7);c.closePath();c.fill()
                            c.beginPath();c.moveTo(1,7.5);c.lineTo(13,7.5)
                            c.moveTo(7,1);c.lineTo(7,7.5);c.stroke()
                        }
                    }
                }
            }
            TimingButton {
                objectName:"hiddenChainChoices";text:"选卡"
                visible:signalBar.responding && controller.hiddenChoices
                primary:true
                onAccepted:controller.showChoices()
            }
            TimingButton {
                objectName:"chainNo"
                rightClick:true
                text:signalBar.emptyResponse ? "继续" : actions.pair ? "跳过" : signalBar.chain && !signalBar.trigger ? "不连锁" : "不发动"
                visible:signalBar.responding && !!controller.declineOption
                onAccepted:controller.declineChain()
            }
            TimingButton {
                objectName:"directCancel"
                rightClick:controller.selectionShortcut==="cancel"
                rightClickUndo:["draft","undo","unselect"].includes(controller.selectionShortcut)
                text:controller.request.finishable ? "完成" : "取消"
                visible:signalBar.direct && controller.request.cancelable===true
                primary:controller.request.finishable===true
                onAccepted:controller.cancelSelection()
            }
            TimingButton {
                objectName:"directConfirm"
                rightClick:controller.selectionShortcut==="confirm"
                visible:signalBar.direct && controller.canConfirm
                text:"确认";primary:true
                onAccepted:controller.confirm()
            }
        }
    }
}
