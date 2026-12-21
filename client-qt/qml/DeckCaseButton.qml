import QtQuick
import QtQuick.Controls
import "Theme.js" as Theme

AbstractButton {
    id:control
    property bool compact:false
    property bool current:false
    property string deckName:""
    property string modified:""
    property int deckIndex:0
    property string boxKind:"normal"
    // 保留卡面类型色；用低反差的漫反射明暗表现哑光，不靠压暗底色制造厚度。
    readonly property color faceColor:({fusion:"#aa82c5",ritual:"#6b9fca",synchro:"#dcded8",xyz:"#303138",link:"#397eb6",pendulum:"#c28b58",effect:"#c28b58",spell:"#399c8b",trap:"#b76c97",normal:"#d8bd73"})[boxKind] || "#d8bd73"
    readonly property bool highlighted:enabled && (hovered || visualFocus)
    property real halfDepthRatio:0
    property real lift:highlighted?1:0
    Behavior on lift {NumberAnimation {duration:control.highlighted?174:159;easing.type:Easing.OutCubic}}
    // 俯视时只沿高度轴提半盒。盒面和贴纸共用中心，按钮和底光留在原分格。
    readonly property real faceScale:1/(1-halfDepthRatio*lift)
    readonly property color ink:"#34464c"
    objectName:"practiceDeckChoice-"+deckIndex
    Accessible.name:"使用卡组 "+deckName
    hoverEnabled:true
    HoverHandler {cursorShape:Qt.PointingHandCursor}
    padding:0
    topPadding:6
    bottomPadding:1
    background:Item {
        Rectangle {
            x:1;y:8;width:parent.width-2;height:parent.height-8;radius:4
            color:Qt.darker(control.faceColor,1.72)
            border.color:"#ad08101c"
        }
        Repeater {
            model:4
            Rectangle {
                required property int index
                anchors.centerIn:body;anchors.verticalCenterOffset:4*control.lift
                width:body.width*control.faceScale+index*3;height:body.height*control.faceScale+index*3
                radius:4+index*1.5;color:"#101626";opacity:control.lift*(0.22-index*0.05)
            }
        }
        Image {
            id:underlight
            objectName:"deckActiveLight-"+control.deckIndex
            visible:control.current
            source:control.current?"art/deck-underlight.png":""
            // 纹理中间 202 × 282 是盒面遮光区，四周保留透光与前沿的漫反射。
            anchors.centerIn:parent;anchors.verticalCenterOffset:(control.topPadding-control.bottomPadding)/2
            width:body.width*380/202;height:body.height*510/282
            scale:control.faceScale
            opacity:0.94
            SequentialAnimation on opacity {
                running:underlight.visible
                loops:Animation.Infinite
                NumberAnimation {from:0.88;to:1;duration:1310;easing.type:Easing.InOutSine}
                NumberAnimation {from:1;to:0.88;duration:1310;easing.type:Easing.InOutSine}
            }
        }
        Rectangle {
            id:body
            objectName:"deckCaseFace-"+control.deckIndex
            scale:control.faceScale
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
                color:"transparent";border.width:1;border.color:"#ffe4ad"
            }
        }
    }
    contentItem:Item {
        scale:control.faceScale
        Rectangle {
            objectName:"deckNameSticker-"+control.deckIndex
            x:6;y:4;width:parent.width-12;height:parent.height*0.43-8
            radius:1.6;border.color:"#78695840";border.width:0.6
            gradient:Gradient {
                GradientStop {position:0;color:"#fffdf1"}
                GradientStop {position:1;color:"#e4dfce"}
            }
            DeckTitle {
                objectName:"practiceDeckTitle-"+control.deckIndex
                anchors.fill:parent;anchors.margins:3
                fullName:control.deckName;color:control.ink
                // 用固定的常规字号判断是否进入第三行，缩小后不再反向触发重排。
                TextMetrics {
                    id: normalName
                    font.family:"Microsoft YaHei UI";font.weight:Font.Medium
                    font.pixelSize:control.compact?9:13
                    text:control.deckName
                }
                font.family:normalName.font.family;font.weight:Font.Medium
                font.pixelSize:normalName.font.pixelSize-(normalName.advanceWidth>2*(width-1)?1:0)
                horizontalAlignment:Text.AlignHCenter;verticalAlignment:Text.AlignVCenter
                maximumLineCount:3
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
