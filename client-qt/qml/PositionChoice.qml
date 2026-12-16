import QtQuick

// 直接挂在 128 × 128 的怪兽格内。画面和点击都使用格内坐标，跟随牌桌透视。
Item {
    id: split
    objectName: "diagonalChoice"
    required property var controller
    readonly property int hoveredSide: !area.containsMouse || (area.pressed && area.pressedSide<0)
        ? -1 : sideAt(area.mouseX,area.mouseY)

    function sideAt(x,y) {
        const offset=x+y-128
        return Math.abs(offset)<=4 ? -1 : offset<0 ? 0 : 1
    }

    onHoveredSideChanged: background.requestPaint()
    Canvas {
        id: background
        // 提高细斜线在大窗口的采样精度。只有悬停跨区才重绘。
        width: 384; height: 384
        scale: 1/3; transformOrigin: Item.TopLeft
        onPaint: {
            const c=getContext("2d")
            c.reset()
            c.scale(3,3)
            c.fillStyle="#112744"
            c.fillRect(0,0,128,128)
            function stroke(x1,y1,x2,y2,width,color) {
                c.beginPath()
                c.moveTo(x1,y1)
                c.lineTo(x2,y2)
                c.strokeStyle=color
                c.lineWidth=width
                c.stroke()
            }
            for(let i=0;i<2;++i) {
                const lit=split.hoveredSide===i
                const tint=i===0 ? "255,203,117" : "101,218,255"
                const color=alpha=>"rgba("+tint+","+alpha+")"
                c.save()
                if(i===1) {
                    c.translate(128,128)
                    c.rotate(Math.PI)
                }
                c.beginPath()
                c.moveTo(0,0)
                c.lineTo(128,0)
                c.lineTo(0,128)
                c.closePath()
                c.clip()
                const glow=c.createLinearGradient(0,0,64,64)
                glow.addColorStop(0,color(lit ? 0.48 : 0.24))
                glow.addColorStop(0.78,color(lit ? 0.15 : 0.025))
                glow.addColorStop(1,color(lit ? 0.06 : 0.01))
                c.fillStyle=glow
                c.fillRect(0,0,128,128)
                const fade=c.createLinearGradient(0,0,110,0)
                fade.addColorStop(0,color(0.95))
                fade.addColorStop(1,color(lit ? 0.75 : 0.04))
                stroke(0,1,127,1,2,fade)
                c.transform(0,1,1,0,0,0)
                stroke(0,1,127,1,2,fade)
                if(lit)stroke(1,127,127,1,10,color(0.09))
                c.restore()
            }
            const line=c.createLinearGradient(0,128,128,0)
            line.addColorStop(0,"rgba(181,223,255,0.08)")
            line.addColorStop(0.35,"rgba(214,236,255,0.7)")
            line.addColorStop(0.65,"rgba(214,236,255,0.7)")
            line.addColorStop(1,"rgba(181,223,255,0.08)")
            stroke(0,128,128,0,3.5,"rgba(130,211,255,0.065)")
            stroke(0,128,128,0,1.45,line)
        }
    }
    Repeater {
        model: split.controller.splitPositions || []
        delegate: Item {
            id: piece
            required property int index
            required property var modelData
            readonly property bool attack: index===0
            readonly property bool lit: split.hoveredSide===index
            readonly property color ink: attack ? "#ffdb96" : "#9eecff"
            anchors.fill: parent
            opacity: split.hoveredSide>=0 && !lit ? 0.5 : 1
            Behavior on opacity { NumberAnimation { duration: 85 } }
            Item {
                width: 41; height: width*254/177
                x: (piece.attack ? 29 : 89)-width/2
                y: (piece.attack ? 39 : 99)-height/2
                rotation: piece.attack ? 0 : -90
                scale: piece.lit ? 1.075 : 1
                Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutQuad } }
                Accessible.role: Accessible.Button
                Accessible.name: piece.modelData.label
                Accessible.onPressAction: split.controller.choosePosition(piece.modelData.index,split.controller.request.serial)
                Rectangle {
                    anchors.fill: parent; anchors.margins: -2
                    radius: 3; color: "#50101a2e"
                    border.width: 1.3
                    border.color: piece.lit ? piece.ink : "#37060c18"
                }
                CardTile {
                    objectName: "sliceArt-"+piece.modelData.position
                    anchors.fill: parent
                    compact: true; enabled: false; showName: false
                    cardData: split.controller.positionCard(piece.modelData)
                }
            }
            Text {
                text: piece.attack ? "攻" : "守"
                x: (piece.attack ? 70 : 105)-width/2
                y: (piece.attack ? 22 : 58)-height/2
                font.pixelSize: 26; font.weight: Font.DemiBold
                color: piece.ink
            }
        }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        property int pressedSide: -1
        property int pressedSerial: -1
        onPressed: mouse=>{
            pressedSide=split.sideAt(mouse.x,mouse.y)
            pressedSerial=split.controller.request.serial
        }
        // 斜线上按下或按住跨到另一侧后，本次点击失效，拖回来也不提交。
        onPositionChanged: mouse=>{
            if(!pressed || pressedSide<0)return
            const side=split.sideAt(mouse.x,mouse.y)
            if(side>=0 && side!==pressedSide)pressedSide=-1
        }
        // 选区后可能立即收到攻守询问，不能用选区双击的第二下确认落牌。
        onDoubleClicked: pressedSide=-1
        onCanceled: pressedSide=-1
        onClicked: mouse=>{
            if(pressedSide<0 || pressedSide!==split.sideAt(mouse.x,mouse.y))return
            const option=split.controller.splitPositions?.[pressedSide]
            if(option)split.controller.choosePosition(option.index,pressedSerial)
        }
    }
}
