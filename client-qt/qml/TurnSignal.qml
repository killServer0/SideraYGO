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
    visible: mine || theirs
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
                running:signalBar.visible && (signalBar.Window.window?.appearance?.light ?? true)
                loops:Animation.Infinite
                NumberAnimation {from:0;to:rail.width*0.82;duration:1800;easing.type:Easing.InOutSine}
                NumberAnimation {to:0;duration:1800;easing.type:Easing.InOutSine}
            }
        }
    }
    Row {
        x:signalBar.theirs?signalBar.controller.signalInset+16:12;y:signalBar.theirs?9:parent.height-height-11;spacing:8
        Rectangle {
            width:34;height:34;radius:17
            color:Qt.alpha(signalBar.ink,0.13);border.color:Qt.alpha(signalBar.ink,0.5)
            Text {
                anchors.centerIn:parent;color:signalBar.ink
                text:signalBar.theirs?"•••":signalBar.responding?"∞":signalBar.choosing?"◎":"✦"
                font.pixelSize:signalBar.theirs?14:24
            }
            HoverHandler {id:hover}
            ToolTip.visible:hover.hovered;ToolTip.text:signalBar.description
        }
        UiButton {
            objectName:"chainNo";text:"不连锁";height:34
            visible:signalBar.responding && !!controller.declineOption
            property int pressedSerial:-1
            onPressed:pressedSerial=controller.request.serial
            onClicked:if(pressedSerial===controller.request.serial)controller.declineChain()
            background:Rectangle {
                radius:10;color:parent.hovered?"#604526":"#302a2c";border.color:signalBar.ink
            }
            ToolTip.visible:hovered;ToolTip.text:"右键也可跳过"
        }
        UiButton {
            objectName:"hiddenChainChoices";text:"选卡";height:34
            visible:signalBar.responding && controller.hiddenChoices
            onClicked:controller.showChoices()
        }
    }
}
