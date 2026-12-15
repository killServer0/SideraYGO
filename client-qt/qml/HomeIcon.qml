import QtQuick
Item {
    id:icon
    required property int glyph
    property color ink:"#a2e4ff"
    property color paper:"#14243c"
    height:width
    onInkChanged: art.requestPaint()
    onGlyphChanged: art.requestPaint()
    Canvas {
        id: art
        anchors.centerIn: parent
        width: Math.max(icon.glyph===8 ? 96 : 1, Math.round(parent.width * Screen.devicePixelRatio * (Window.window?.uiScale || 1)))
        height: width; scale: parent.width / width
        antialiasing: true; smooth: true
        onPaint:{
            const c=getContext("2d")
            c.reset();c.scale(width/48,height/48);c.lineWidth=2.55;c.lineJoin="round";c.lineCap="round";c.strokeStyle=ink
            function fill(a){c.fillStyle=Qt.alpha(ink,a);c.fill()}
            function path(s){c.beginPath();c.moveTo(s[0],s[1]);for(let i=2;i<s.length;i+=2)c.lineTo(s[i],s[i+1])}
            function line(...s){path(s);c.stroke()}
            function dot(x,y,r,a=1){c.beginPath();c.arc(x,y,r,0,2*Math.PI);fill(a)}
            function card(x,y,r,w,h){
                c.save();c.translate(x,y);c.rotate(r)
                c.beginPath();c.roundedRect(-w/2,-h/2,w,h,2.5,2.5);c.fillStyle=paper;c.fill();fill(.12);c.stroke();c.restore()
            }
            if(glyph===0){
                card(14,25,-.36,17,26);card(23,22,0,17,26);card(32,26,.30,18,27)
                c.translate(32,26);c.rotate(.30)
                dot(-3,-5,1.85);dot(0,0,1.85);dot(3,5,1.85)
            }else if(glyph===1){
                card(17,25,-.25,20,29);card(29,22,.16,21,31)
                c.lineWidth=3.5;line(23,22,27,27,35,18)
            }else if(glyph===2){
                const pts=[[24,9],[9,35],[39,35]]
                c.lineWidth=2.4;line(20,16,13,28);line(28,16,35,28);line(17,35,31,35)
                for(const p of pts){dot(p[0],p[1],6.5,.17);c.stroke();dot(p[0],p[1],2.1)}
            }else if(glyph===3){
                c.beginPath();c.moveTo(13,7);c.lineTo(35,7);c.lineTo(35,17);c.bezierCurveTo(35,34,13,34,13,17);c.closePath();fill(.16);c.stroke()
                c.beginPath();c.moveTo(13,11);c.lineTo(5,11);c.quadraticCurveTo(5,23,14,23);c.moveTo(35,11);c.lineTo(43,11);c.quadraticCurveTo(43,23,34,23);c.stroke()
                line(24,30,24,37);line(17,37,31,37);line(14,41,34,41)
                line(21,15,24,12,24,22);line(21,22,27,22)
            }else if(glyph===4){
                c.lineWidth=3;card(19,24,-.22,23,32);card(29,23,.13,23,32)
                c.translate(29,23);c.rotate(.13);line(-5,-6,5,-6);line(-5,1,2,1)
            }else if(glyph===5){
                c.lineWidth=3;dot(24,24,18,.08);c.stroke();path([19,15,33,24,19,33]);c.closePath();fill(1)
            }else if(glyph===6){
                c.translate(24,24);c.beginPath()
                for(let i=0;i<8;++i){
                    if(i===0)c.moveTo(-6,-14)
                    c.lineTo(-4,-14);c.lineTo(-3,-20);c.lineTo(3,-20);c.lineTo(4,-14)
                    c.lineTo(6,-14);c.rotate(Math.PI/4)
                }
                c.closePath();fill(.1);c.stroke();dot(0,0,6.5,.08);c.stroke()
            }else if(glyph===7){
                c.lineWidth=3.5;dot(20,20,14,.08);c.stroke();line(30,30,42,42)
            }else if(glyph===8){
                // 亮星疏落分布在渐细的两道弧线上。
                const compact=icon.width<40
                function spark(x,y,r){
                    c.save();c.translate(x,y);c.fillStyle=ink
                    const half=compact ? 0.86:.64
                    for(let i=0;i<3;++i){
                        const length=i===0?r:r*.68
                        c.beginPath();c.moveTo(-half,0);c.lineTo(0,-length)
                        c.lineTo(half,0);c.lineTo(0,length);c.closePath();c.fill()
                        c.rotate(Math.PI/3)
                    }
                    c.restore();dot(x,y,r*(compact ? 0.27:.235))
                }
                c.beginPath();c.moveTo(2,35)
                c.bezierCurveTo(16,33,36,20,44,8)
                c.bezierCurveTo(37,22,15,compact?35:34,2,35);fill(.9)
                c.beginPath();c.moveTo(10,40)
                c.bezierCurveTo(21,36,31,29,35,22)
                c.bezierCurveTo(32,29,23,compact?37:36,10,40);fill(.58)
                spark(10,33,5);spark(26,25,8.5);spark(39,14.5,4.2)
                spark(18,15,4.8)
                dot(8,22,1.05,.8);dot(30,11,1.1);dot(36,33,1.35)
                dot(18,25,.85);dot(27,38,.82,.7);dot(34,18,.78,.85)
                dot(13,26,.64,.6);dot(20,20,.58,.65);dot(34,29,.51,.6)
            }
        }
    }
}
