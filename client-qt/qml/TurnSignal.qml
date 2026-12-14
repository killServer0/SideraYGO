import QtQuick
import QtQuick.Controls
import "Theme.js" as Theme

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
        : responding ? (controller.request.title || "请选择发动的卡片") + (controller.declineOption ? " · 右键不连锁" : "")
        : controller.commandRequest ? "轮到我方行动" : (controller.request.title || "轮到我方选择")
    readonly property var request: controller.request
    readonly property bool direct: controller.directSelection
    readonly property bool chain: responding && request.respondingToChain === true
    readonly property bool trigger: responding && request.triggerChoice === true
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
    readonly property string context: {
        if(controller.reselectable)return request.extraSummonName || ""
        if(direct) {
            const parts=(request.title || "").split("\n")
            if(parts.length>1)return parts.slice(0,-1).join(" ")
        }
        return ""
    }
    readonly property string question: {
        if(theirs)return "对方思考中"
        if(responding) {
            if(emptyResponse)return "无可发动"
            if(!controller.declineOption)return "必须发动"
            if(trigger)return "发动诱发？"
            return chain ? "选择卡片连锁" : "发动效果？"
        }
        if(direct) {
            if(controller.previewing)return controller.materialDraft.length ? "选择非调整素材" : "选择调整"
            if(request.message===26)return controller.narrowCue ? "选择卡片" : "点选或撤回卡片"
            const progress=request.max>1 ? "  "+controller.selected.length+" / "+request.max : ""
            if(controller.reselectable)return "选择素材"+progress
            if(controller.placeRequest)return "选择区域"+progress
            if(controller.narrowCue) {
                if(request.message===23)return request.materialHint===512 ? request.title
                    : "合计 "+(request.sumMode ? "≥" : "=")+request.sumTarget
                if(request.message===20)return "选择解放"
                return "选卡"+progress
            }
            const task=(request.title || "选择卡片").split("\n").pop()
            return task+(request.message===15 ? progress : "")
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
        model: signalBar.responding && signalBar.decoration ? 2 : 0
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
        readonly property bool resume:controller.resumeSelection
        readonly property bool response:signalBar.responding
        readonly property bool yielding:response && (controller.menu.visible || !!controller.playField?.hoveredCenterCard?.visible)
        opacity:yielding ? 0 : 1
        enabled:!yielding
        Behavior on opacity {NumberAnimation {duration:cue.yielding ? 65 : 100;easing.type:Easing.OutQuad}}
        readonly property bool stacked:response || controller.narrowCue
        readonly property bool hasActions:actions.width>0
        readonly property bool glass:signalBar.Window.window?.appearance?.glass ?? true
        readonly property color accent:response ? "#ffda91" : signalBar.ink
        visible:!controller.gallery.visible && (response || signalBar.direct || resume)
        TextMetrics {id:questionSize;font:questionLabel.font;text:questionLabel.text}
        TextMetrics {id:contextSize;font:contextLabel.font;text:contextLabel.text}
        readonly property real textWidth:Math.ceil(Math.max(questionSize.advanceWidth,contextSize.advanceWidth))
        readonly property real side:response ? 22 : 14
        readonly property real gap:9
        readonly property real inset:6
        readonly property real topPad:12
        readonly property real rowGap:8
        readonly property real bottomPad:10
        // 回退字体的汉字可能很窄，按按钮所需宽度保留操作空间。
        readonly property real actionInset:14
        readonly property real minActionWidth:actions.pair ? 118 : response && hasActions ? 96 : 0
        readonly property real contentWidth:resume ? resumeButton.implicitContentWidth+28
            : stacked ? Math.max(textWidth+2*side,minActionWidth+2*actionInset)
            : textWidth+side+(hasActions ? gap+actions.width+inset : side)
        width:Math.min(Math.ceil(contentWidth),stacked ? 218 : 300)
        height:resume ? 42 : stacked ? Math.ceil(questionSize.height)
            + (signalBar.context ? Math.ceil(contextSize.height) : 0)
            + (hasActions ? topPad+rowGap+actions.height+bottomPad : 2*topPad) : signalBar.context ? 54 : 44
        x:controller.cueCenter.x-width/2
        y:controller.cueCenter.y-height/2
        Rectangle {
            visible:!cue.resume && !cue.response
            anchors.fill:parent
            radius:cue.stacked ? 16 : 13
            border.color:Qt.alpha(cue.accent,0.48)
            gradient:Gradient {
                GradientStop {position:0;color:Qt.alpha("#233453",cue.glass ? 0.87 : 1)}
                GradientStop {position:1;color:Qt.alpha("#0a1229",cue.glass ? 0.82 : 1)}
            }
            Rectangle {
                anchors.fill:parent;anchors.margins:2
                radius:parent.radius-2
                color:"transparent";border.color:"#13e3efff"
            }
        }
        // 响应时只在字后压暗桌面，柔边不接收输入。
        Canvas {
            visible:cue.response
            anchors.centerIn:parent
            width:parent.width+46;height:parent.height+18
            onPaint:{
                const c=getContext("2d")
                c.reset()
                c.scale(width/200,height/200)
                const shade=c.createRadialGradient(100,100,0,100,100,100)
                shade.addColorStop(0,"#f006142a")
                shade.addColorStop(0.48,"#db061429")
                shade.addColorStop(0.72,"#86051224")
                shade.addColorStop(1,"#00051224")
                c.fillStyle=shade;c.fillRect(0,0,200,200)
            }
        }
        Column {
            visible:!cue.resume
            x:cue.side
            width:Math.max(0, cue.stacked || !cue.hasActions ? parent.width-2*x : actions.x-x-cue.gap)
            y:cue.stacked && cue.hasActions ? Math.min(cue.topPad,actions.y-height-5) : (parent.height-height)/2
            Text {
                width:parent.width
                id:contextLabel
                visible:text.length>0
                text:signalBar.context
                color:signalBar.ink
                font.pixelSize:cue.stacked ? 11 : 13
                horizontalAlignment:Text.AlignHCenter
                elide:Text.ElideRight
            }
            Text {
                width:parent.width
                id:questionLabel
                objectName:"timingQuestion"
                text:signalBar.question
                horizontalAlignment:Text.AlignHCenter
                font.pixelSize:cue.response ? 18 : 16
                font.weight:Font.DemiBold
                color:cue.response ? "#f5faff" : Theme.text
                style:cue.response ? Text.Raised : Text.Normal
                styleColor:"#050c1a"
                fontSizeMode:Text.HorizontalFit
                minimumPixelSize:14
                elide:Text.ElideRight
            }
            HoverHandler {id:hover;enabled:!cue.response;blocking:false}
            ToolTip.visible:hover.hovered
            ToolTip.text:signalBar.description
        }
        UiButton {
            id:resumeButton
            objectName:"expandGallery"
            anchors.centerIn:parent
            width:controller.narrowCue ? Math.min(parent.width,controller.cellWidth-4) : parent.width
            height:parent.height
            visible:cue.resume
            primary:true
            font.pixelSize:cue.stacked ? 14 : 17
            leftPadding:3;rightPadding:3
            text:"继续选卡"+(!cue.stacked && controller.selected.length ? "   "+controller.selected.length+" / "+controller.request.max : "")
            property int pressedSerial:-1
            onPressed:pressedSerial=controller.request.serial
            onClicked:if(cue.resume && pressedSerial===controller.request.serial)controller.gallery.open()
        }
        Row {
            id:actions
            x:cue.stacked ? (parent.width-width)/2 : parent.width-width-cue.inset
            // 空间紧张时只收紧按钮的点击范围，文字和外框不随格子缩小。
            readonly property real available:Math.max(0,Math.min(parent.width-2*cue.actionInset,
                controller.narrowCue ? controller.cellWidth-4 : Infinity))
            y:cue.stacked ? Math.min(parent.height-height-cue.bottomPad,
                parent.height/2+controller.cellWidth*0.46-height) : (parent.height-height)/2
            spacing:actions.pair && actions.available<90 ? 3 : 6
            readonly property bool pair:signalBar.responding ? controller.hiddenChoices && !!controller.declineOption
                : controller.request.cancelable===true && controller.canConfirm
            component TimingButton: UiButton {
                id:button
                // 即使没有先收到悬停事件，按下卡面也不能触发“不连锁”。
                containmentMask:QtObject {
                    function contains(point:point):bool {
                        return point.x>=0 && point.x<button.width && point.y>=0 && point.y<button.height
                            && !(cue.response && controller.playField?.overCenterMonster(button,point))
                    }
                }
                height:cue.stacked ? 31 : 32
                width:cue.stacked ? (actions.pair ? (actions.available-actions.spacing)/2 : Math.min(102,actions.available))
                    : Math.ceil(implicitContentWidth)+leftPadding+rightPadding
                font.pixelSize:cue.stacked && actions.pair && actions.available<90 ? 12 : 14
                font.weight:Font.DemiBold
                leftPadding:cue.stacked ? 1 : 10;rightPadding:leftPadding
                property int pressedSerial:-1
                signal accepted()
                onPressed:pressedSerial=controller.request.serial
                onClicked:if(pressedSerial===controller.request.serial)accepted()
                background: Rectangle {
                    id:buttonSurface
                    radius:9
                    readonly property color fill:button.primary ? cue.accent : button.hovered ? Theme.buttonHover : "#93243655"
                    gradient:Gradient {
                        GradientStop {position:0;color:button.down ? Qt.darker(buttonSurface.fill,1.14)
                            : Qt.lighter(buttonSurface.fill,button.hovered ? 1.16 : 1.07)}
                        GradientStop {position:1;color:button.down ? Qt.darker(buttonSurface.fill,1.21) : buttonSurface.fill}
                    }
                    border.color:button.activeFocus || button.hovered ? "#edf8ff" : Qt.alpha(cue.accent,0.48)
                }
            }
            TimingButton {
                objectName:"hiddenChainChoices";text:"选卡"
                visible:signalBar.responding && controller.hiddenChoices
                onAccepted:controller.showChoices()
            }
            TimingButton {
                id:decline
                objectName:"chainNo"
                // 右键为常用操作，提示本身也保留原来的左键和键盘命中范围。
                readonly property bool showMouse:actions.pair ? actions.available>=114 : actions.available>=70
                readonly property bool lit:hovered || activeFocus
                Accessible.description:"右键跳过"
                background:Rectangle {
                    radius:height/2
                    color:decline.down ? "#9a27415a" : decline.lit ? "#503d6281" : "transparent"
                    border.color:decline.activeFocus ? Theme.own : "transparent"
                }
                contentItem:Text {
                    text:decline.text
                    font:decline.font
                    leftPadding:decline.showMouse ? 19 : 0
                    horizontalAlignment:Text.AlignHCenter
                    verticalAlignment:Text.AlignVCenter
                    elide:Text.ElideRight
                    color:decline.lit ? "#fff4d5" : "#f5d699"
                    style:Text.Raised;styleColor:"#040d1c"
                    Canvas {
                        objectName:"rightClickHint"
                        visible:decline.showMouse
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
                            c.fillStyle="#ffd47b";c.beginPath()
                            c.moveTo(7.5,1);c.quadraticCurveTo(13,1,13,7)
                            c.lineTo(7.5,7);c.closePath();c.fill()
                            c.beginPath();c.moveTo(1,7.5);c.lineTo(13,7.5)
                            c.moveTo(7,1);c.lineTo(7,7.5);c.stroke()
                        }
                    }
                }
                text:signalBar.emptyResponse ? "继续" : cue.stacked && actions.pair ? "跳过" : signalBar.chain && !signalBar.trigger ? "不连锁" : "不发动"
                visible:signalBar.responding && !!controller.declineOption
                onAccepted:controller.declineChain()
            }
            TimingButton {
                objectName:"directCancel"
                text:controller.request.finishable ? "完成" : "取消"
                visible:signalBar.direct && controller.request.cancelable===true
                primary:controller.request.finishable===true
                onAccepted:controller.cancelSelection()
            }
            TimingButton {
                objectName:"directConfirm"
                visible:signalBar.direct && controller.canConfirm
                text:"确认";primary:true
                onAccepted:controller.confirm()
            }
        }
    }
}
