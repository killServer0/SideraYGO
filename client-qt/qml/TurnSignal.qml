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
            if(emptyResponse)return "当前无可发动效果"
            if(!controller.declineOption)return "请选择必须发动的效果"
            if(trigger)return "是否发动诱发效果？"
            return chain ? "是否连锁？" : "是否发动效果？"
        }
        if(direct) {
            if(request.message===26)return "点选或撤回卡片"
            const progress=request.max>1 ? "  "+controller.selected.length+" / "+request.max : ""
            if(controller.placeRequest)return "选择区域"+progress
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
            font.pixelSize:12
        }
        Text {
            objectName:"timingEvent"
            width:parent.width
            text:signalBar.timing
            color:signalBar.responding || signalBar.effect ? Theme.gold : signalBar.ink
            font.pixelSize:17;font.weight:Font.DemiBold
            fontSizeMode:Text.HorizontalFit;minimumPixelSize:13
            maximumLineCount:2;wrapMode:Text.WrapAnywhere;elide:Text.ElideRight
            HoverHandler {id:eventHover}
            ToolTip.visible:eventHover.hovered && truncated
            ToolTip.text:text
        }
    }
    Rectangle {
        id: cue
        objectName:"timingCue"
        visible:signalBar.responding || signalBar.theirs || controller.commandRequest || signalBar.direct
        anchors.horizontalCenter:parent.horizontalCenter
        y:6
        readonly property bool interactive:signalBar.responding || signalBar.direct
        width: Math.min(parent.width-2*controller.signalInset-38, interactive ? 340 : 148)
        height:interactive ? 46 : 36
        radius:12
        border.color:Qt.alpha(signalBar.ink,interactive?0.84:0.38)
        color:signalBar.responding ? "#ffda86" : "#f212223c"
        Rectangle {
            anchors.fill:parent;radius:parent.radius
            gradient:Gradient {
                orientation:Gradient.Horizontal
                GradientStop {position:0;color:Qt.alpha(signalBar.ink,0.18)}
                GradientStop {position:0.85;color:"transparent"}
            }
        }
        Rectangle {
            anchors.verticalCenter:parent.verticalCenter
            x:14;width:8;height:8;rotation:45;radius:1
            color:signalBar.responding ? "#95591a" : signalBar.ink
        }
        Column {
            anchors.verticalCenter:parent.verticalCenter
            x:32
            width:actions.x-x-4
            Text {
                width:parent.width
                visible:text.length>0 && cue.interactive
                text: signalBar.context
                color:signalBar.ink
                font.pixelSize:12
                elide:Text.ElideLeft
            }
            Text {
                width:parent.width
                objectName:"timingQuestion"
                text:signalBar.question
                font.pixelSize:signalBar.responding ? 20 : cue.interactive ? 17 : 15
                font.weight:Font.DemiBold
                color:signalBar.responding ? "#32223a" : cue.interactive ? Theme.text : signalBar.ink
                fontSizeMode:Text.HorizontalFit
                minimumPixelSize:12
                elide:Text.ElideRight
            }
            HoverHandler {id:hover}
            ToolTip.visible:hover.hovered
            ToolTip.text:signalBar.description
        }
        Row {
            id:actions
            anchors.right:parent.right;anchors.rightMargin:7
            anchors.verticalCenter:parent.verticalCenter
            spacing:4
            component TimingButton: UiButton {
                id:button
                height:32;leftPadding:9;rightPadding:9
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
                text:signalBar.emptyResponse ? "继续" : signalBar.chain && !signalBar.trigger ? "不连锁" : "不发动"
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
