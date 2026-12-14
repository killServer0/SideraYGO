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
            return chain ? "是否连锁？" : "发动效果？"
        }
        if(direct) {
            if(request.message===26)return controller.narrowCue ? "选择卡片" : "点选或撤回卡片"
            const progress=request.max>1 ? "  "+controller.selected.length+" / "+request.max : ""
            if(controller.placeRequest)return "选择区域"+progress
            if(controller.narrowCue) {
                if(request.message===23)return "合计 "+(request.sumMode ? "≥" : "=")+request.sumTarget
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
        spacing:1
        Text {
            visible:text.length>0 && text!==signalBar.timing
            text:controller.phaseName
            color:Theme.secondary
            font.pixelSize:Math.max(16,Math.min(21,controller.clockWidth*0.1))
            font.weight:Font.DemiBold
        }
        Text {
            objectName:"timingEvent"
            width:parent.width
            text:signalBar.timing
            color:signalBar.responding || signalBar.effect ? Theme.gold : signalBar.ink
            font.pixelSize:Math.max(22,Math.min(28,controller.clockWidth*0.14));font.weight:Font.DemiBold
            fontSizeMode:Text.HorizontalFit;minimumPixelSize:16
            maximumLineCount:2;wrapMode:Text.WrapAnywhere;elide:Text.ElideRight
            HoverHandler {id:eventHover}
            ToolTip.visible:eventHover.hovered && truncated
            ToolTip.text:text
        }
    }
    // 响应始终在中央格上下排列，不随两侧额外怪兽区的占用状态换行。
    Rectangle {
        id: cue
        objectName:"timingCue"
        readonly property bool resume:controller.resumeSelection
        readonly property bool narrow:signalBar.responding || controller.narrowCue
        readonly property bool hasActions:actions.width>0
        visible:!controller.gallery.visible && (signalBar.responding || signalBar.direct || resume)
        // 按原始字号量字，避免缩放后的文本宽度反过来影响外框。
        TextMetrics {id:questionSize;font:questionLabel.font;text:questionLabel.text}
        TextMetrics {id:contextSize;font:contextLabel.font;text:contextLabel.text}
        readonly property real textWidth:Math.ceil(Math.max(questionSize.advanceWidth,contextSize.advanceWidth))
        readonly property real side:narrow ? 4 : 10
        readonly property real gap:8
        readonly property real inset:5
        readonly property real contentWidth:resume ? resumeButton.implicitContentWidth+26
            : narrow ? Math.max(textWidth+2*side,actions.pair ? 74 : 0)
            : textWidth+side+(hasActions ? gap+actions.width+inset : side)
        width:Math.min(Math.ceil(contentWidth),controller.cellWidth*(narrow ? 0.98 : 2.84))
        height:resume ? 42 : signalBar.responding ? Math.min(controller.cellWidth*0.86,
            Math.ceil(questionSize.height)+(hasActions ? actions.height+11 : 14))
            : narrow ? Math.min(78,controller.cellWidth*0.86) : signalBar.context ? 52 : 42
        x:controller.cueCenter.x-width/2
        y:controller.cueCenter.y-height/2
        radius:narrow ? 8 : 12
        border.color:Qt.alpha(signalBar.ink,0.85)
        color:signalBar.responding ? "#ffda86" : "#fa12223c"
        Rectangle {
            anchors.fill:parent;radius:parent.radius
            gradient:Gradient {
                orientation:Gradient.Horizontal
                GradientStop {position:0;color:Qt.alpha(signalBar.ink,0.18)}
                GradientStop {position:0.85;color:"transparent"}
            }
        }
        Column {
            visible:!cue.resume
            x:cue.side
            width:Math.max(0, cue.narrow || !cue.hasActions ? parent.width-2*x : actions.x-x-cue.gap)
            y:((cue.narrow && cue.hasActions ? actions.y : parent.height)-height)/2
            Text {
                width:parent.width
                id:contextLabel
                visible:text.length>0
                text:signalBar.context
                color:signalBar.ink
                font.pixelSize:cue.narrow ? 11 : 13
                horizontalAlignment:Text.AlignHCenter
                elide:Text.ElideRight
            }
            Text {
                width:parent.width
                id:questionLabel
                objectName:"timingQuestion"
                text:signalBar.question
                horizontalAlignment:Text.AlignHCenter
                font.pixelSize:signalBar.responding ? 17 : 16
                font.weight:Font.DemiBold
                color:signalBar.responding ? "#32223a" : Theme.text
                fontSizeMode:Text.HorizontalFit
                minimumPixelSize:cue.narrow ? 10 : 12
                elide:Text.ElideRight
            }
            HoverHandler {id:hover}
            ToolTip.visible:hover.hovered
            ToolTip.text:signalBar.description
        }
        UiButton {
            id:resumeButton
            objectName:"expandGallery"
            anchors.fill:parent
            visible:cue.resume
            primary:true
            font.pixelSize:cue.narrow ? 14 : 17
            leftPadding:3;rightPadding:3
            text:"继续选卡"+(!cue.narrow && controller.selected.length ? "   "+controller.selected.length+" / "+controller.request.max : "")
            property int pressedSerial:-1
            onPressed:pressedSerial=controller.request.serial
            onClicked:if(cue.resume && pressedSerial===controller.request.serial)controller.gallery.open()
        }
        Row {
            id:actions
            x:cue.narrow ? (parent.width-width)/2 : parent.width-width-cue.inset
            y:cue.narrow ? parent.height-height-3 : (parent.height-height)/2
            spacing:cue.narrow ? 2 : 4
            readonly property bool pair:signalBar.responding ? controller.hiddenChoices && !!controller.declineOption
                : controller.request.cancelable===true && controller.canConfirm
            component TimingButton: UiButton {
                id:button
                height:cue.narrow ? 26 : 32
                width:cue.narrow ? (cue.width-8)/(actions.pair?2:1) : Math.ceil(implicitContentWidth)+leftPadding+rightPadding
                font.pixelSize:cue.narrow && actions.pair ? 11 : 14
                leftPadding:cue.narrow ? 1 : 8;rightPadding:leftPadding
                property int pressedSerial:-1
                signal accepted()
                onPressed:pressedSerial=controller.request.serial
                onClicked:if(pressedSerial===controller.request.serial)accepted()
                background: Rectangle {
                    color:signalBar.responding ? (button.hovered ? "#473655" : "#241e33")
                        : button.primary ? button.down ? Qt.darker(signalBar.ink,1.25)
                        : button.hovered ? Qt.lighter(signalBar.ink,1.15) : signalBar.ink
                        : button.hovered ? Theme.buttonHover : Theme.input
                    border.color:Qt.alpha(signalBar.ink,0.48)
                    radius:8
                }
            }
            TimingButton {
                objectName:"hiddenChainChoices";text:"选卡"
                visible:signalBar.responding && controller.hiddenChoices
                onAccepted:controller.showChoices()
            }
            TimingButton {
                objectName:"chainNo"
                text:signalBar.emptyResponse ? "继续" : cue.narrow && actions.pair ? "跳过" : signalBar.chain && !signalBar.trigger ? "不连锁" : "不发动"
                visible:signalBar.responding && !!controller.declineOption
                onAccepted:controller.declineChain()
                ToolTip.visible:hovered;ToolTip.text:"右键也可跳过"
            }
            TimingButton {
                objectName:"directCancel"
                text:controller.request.finishable ? "完成" : "取消"
                visible:signalBar.direct && controller.request.cancelable===true
                primary:controller.request.finishable===true
                onAccepted:controller.session.cancelRequest(controller.request.serial)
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
