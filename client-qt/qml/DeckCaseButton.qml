import QtQuick
import QtQuick.Controls
import "Theme.js" as Theme

AbstractButton {
    id:control
    property bool compact:false
    property string deckName:""
    property string modified:""
    property int deckIndex:0
    property string boxKind:"normal"
    // 保留卡面类型色；用低反差的漫反射明暗表现哑光，不靠压暗底色制造厚度。
    readonly property color faceColor:({fusion:"#aa82c5",ritual:"#6b9fca",synchro:"#dcded8",xyz:"#303138",link:"#397eb6",pendulum:"#c28b58",effect:"#c28b58",spell:"#399c8b",trap:"#b76c97",normal:"#d8bd73"})[boxKind] || "#d8bd73"
    readonly property bool highlighted:enabled && (hovered || visualFocus)
    property real lift:down?0.35:highlighted?1:0
    Behavior on lift {NumberAnimation {duration:95;easing.type:Easing.OutCubic}}
    readonly property color ink:"#34464c"
    objectName:"practiceDeckChoice-"+deckIndex
    hoverEnabled:true
    padding:0
    topPadding:6-5*lift
    bottomPadding:7-topPadding
    // 盒面相对分格抬起，鼠标命中范围和标签布局不变。
    background:Item {
        Rectangle {
            x:1;y:8;width:parent.width-2;height:parent.height-8;radius:4
            color:Qt.darker(control.faceColor,1.72)
            border.color:"#ad08101c"
            Rectangle {anchors.fill:parent;radius:4;color:"#101626";opacity:control.lift*0.6}
        }
        Rectangle {
            id:body
            x:1;y:control.topPadding;width:parent.width-2;height:parent.height-7;radius:4;antialiasing:true
            readonly property color base:control.boxKind==="pendulum"?"#399c8b":control.faceColor
            gradient:Gradient {
                orientation:Gradient.Horizontal
                GradientStop {position:0;color:Qt.darker(body.base,1.45)}
                GradientStop {position:0.055;color:Qt.lighter(body.base,1.12)}
                GradientStop {position:0.19;color:Qt.lighter(body.base,1.04)}
                GradientStop {position:0.88;color:body.base}
                GradientStop {position:1;color:Qt.darker(body.base,1.42)}
            }
            border.color:"#730e1727"
            Rectangle {
                anchors.fill:parent;anchors.margins:3;radius:2;color:"transparent"
                border.color:"#40101b2b";border.width:0.6
            }
            Rectangle {
                x:1;y:parent.height*0.43;width:parent.width-2;height:6
                gradient:Gradient {GradientStop {position:0;color:"#80121b28"} GradientStop {position:1;color:"transparent"}}
            }
            Rectangle {
                width:parent.width;height:parent.height*0.43;radius:3;antialiasing:true
                gradient:Gradient {
                    GradientStop {position:0;color:Qt.lighter(control.faceColor,1.26)}
                    GradientStop {position:0.08;color:Qt.lighter(control.faceColor,1.08)}
                    GradientStop {position:0.91;color:control.faceColor}
                    GradientStop {position:1;color:Qt.darker(control.faceColor,1.3)}
                }
                border.color:"#76142435";border.width:0.6
                Rectangle {x:3;y:1;width:parent.width-6;height:0.7;color:"#88ffffff"}
            }
            // 固定分布的磨砂细点只绘制一次，不随悬停逐帧重画。
            Canvas {
                anchors.fill:parent;anchors.margins:2
                onPaint:{
                    const c=getContext("2d")
                    c.reset()
                    let seed=53
                    function random(){seed=seed*16807%2147483647;return seed/2147483647}
                    for(let i=0;i<850;++i){
                        c.fillStyle=i%2?"#20ffffff":"#1a172137"
                        c.fillRect(random()*width,random()*height,0.6,0.6)
                    }
                }
            }
            Rectangle {
                anchors.fill:parent;radius:4;antialiasing:true;opacity:control.lift
                color:"#1fffebbf";border.width:1.7;border.color:"#ffe3a1"
                Rectangle {anchors.fill:parent;anchors.margins:1.8;radius:2;color:"transparent";border.width:0.7;border.color:"#a04a341c"}
            }
        }
    }
    contentItem:Item {
        Rectangle {
            objectName:"deckNameSticker-"+control.deckIndex
            x:6;y:4;width:parent.width-12;height:parent.height*0.43-8
            radius:1.6;border.color:"#78695840";border.width:0.6
            gradient:Gradient {
                GradientStop {position:0;color:"#fffdf1"}
                GradientStop {position:1;color:"#e4dfce"}
            }
            Text {
                objectName:"practiceDeckTitle-"+control.deckIndex
                anchors.fill:parent;anchors.margins:3
                text:control.deckName;textFormat:Text.PlainText;color:control.ink
                font.family:"Microsoft YaHei UI";font.pixelSize:control.compact?9:13;font.weight:Font.Medium
                horizontalAlignment:Text.AlignHCenter;verticalAlignment:Text.AlignVCenter
                wrapMode:Text.WrapAnywhere;maximumLineCount:3;elide:Text.ElideRight
            }
        }
        Item {
            anchors.horizontalCenter:parent.horizontalCenter
            y:parent.height*0.58-height/2;width:44;height:15
            Canvas {
                width:parent.width*4;height:parent.height*4;scale:0.25;transformOrigin:Item.TopLeft
                opacity:1-control.lift
                onPaint:{
                    const c=getContext("2d")
                    c.reset();c.scale(4,4)
                    for(let i=0;i<2;++i){
                        c.fillStyle=i?"#67101b2c":"#65ffffff"
                        const y=8-i*0.65
                        c.fillRect(1,y,13,0.6);c.fillRect(30,y,13,0.6)
                        c.beginPath();c.moveTo(22,y-6);c.lineTo(23.3,y-1.2);c.lineTo(28,y)
                        c.lineTo(23.3,y+1.2);c.lineTo(22,y+6);c.lineTo(20.7,y+1.2)
                        c.lineTo(16,y);c.lineTo(20.7,y-1.2);c.closePath();c.fill()
                    }
                }
            }
            Rectangle {
                objectName:"deckPreviewMark-"+control.deckIndex
                anchors.fill:parent;radius:7.5;antialiasing:true;color:"#11233c";border.color:"#ffe3a1";border.width:0.75
                opacity:control.lift;visible:opacity>0
                Row {
                    anchors.centerIn:parent;spacing:3
                    Item {
                        width:10;height:8;anchors.verticalCenter:parent.verticalCenter
                        Canvas {
                            width:40;height:32;scale:0.25;transformOrigin:Item.TopLeft
                            onPaint:{
                                const c=getContext("2d");c.reset();c.scale(4,4)
                                c.strokeStyle="#ffe3a1";c.lineWidth=1
                                c.beginPath();c.moveTo(0.6,4);c.quadraticCurveTo(5,-2,9.4,4)
                                c.quadraticCurveTo(5,10,0.6,4);c.closePath();c.stroke()
                                c.fillStyle="#ffe3a1";c.beginPath();c.arc(5,4,1.5,0,Math.PI*2);c.fill()
                            }
                        }
                    }
                    Text {text:"预览";font.pixelSize:8;font.weight:Font.DemiBold;color:"#ffe3a1"}
                }
            }
        }
        Rectangle {
            x:8;y:parent.height*0.72;width:parent.width-16;height:control.compact?18:30
            radius:1.5;color:"#f0ebdc";border.color:"#70695840";border.width:0.5
            Text {
                anchors.centerIn:parent
                objectName:"deckDateText-"+control.deckIndex
                text:control.modified.split(" ")[0];textFormat:Text.PlainText;color:control.ink
                font.family:"Microsoft YaHei UI";font.pixelSize:control.compact?7:10
            }
        }
    }
    ToolTip {
        id:caseTip;objectName:"deckCaseTooltip-"+control.deckIndex
        parent:Overlay.overlay
        visible:control.hovered && control.enabled
        delay:450
        text:control.deckName+"\n"+control.modified
        width:Math.min(280,implicitWidth,parent?parent.width-16:280)
        contentItem:Text {text:caseTip.text;wrapMode:Text.Wrap;color:Theme.text;font.family:"Microsoft YaHei UI";font.pixelSize:13}
        background:Rectangle {color:Theme.panelRaised;radius:5;border.color:Theme.borderSoft}
        onAboutToShow:{
            if(!parent)return
            const points=[[0,0],[control.width,0],[control.width,control.height],[0,control.height]].map(p=>control.mapToItem(parent,p[0],p[1]))
            const left=Math.min(...points.map(p=>p.x)),right=Math.max(...points.map(p=>p.x)),top=Math.min(...points.map(p=>p.y)),bottom=Math.max(...points.map(p=>p.y))
            x=Math.max(8,Math.min(parent.width-width-8,(left+right-width)/2))
            y=top>=height+14?top-height-6:Math.max(8,Math.min(parent.height-height-8,bottom+6))
        }
    }
}
