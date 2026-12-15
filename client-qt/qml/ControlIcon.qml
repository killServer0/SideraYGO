import QtQuick

// 统一使用 24 单位画布，缩放时保持图标线条和轮廓一致。
Canvas {
    id: icon
    property string kind: "available"
    property color ink: "white"
    antialiasing: true
    onKindChanged: requestPaint()
    onInkChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onPaint: {
        const ctx=getContext("2d")
        ctx.reset();ctx.clearRect(0,0,width,height);ctx.scale(width/24,height/24)
        ctx.strokeStyle=ink;ctx.fillStyle=ink;ctx.lineWidth=1.7
        ctx.lineCap="round";ctx.lineJoin="round"
        if(kind==="undo") {
            ctx.beginPath();ctx.moveTo(9,4);ctx.lineTo(4,9);ctx.lineTo(9,14)
            ctx.moveTo(4,9);ctx.lineTo(14,9);ctx.bezierCurveTo(22,9,22,20,14,20);ctx.lineTo(10,20);ctx.stroke()
        } else if(kind==="sort") {
            ctx.beginPath()
            for(let i=0;i<3;++i){ctx.moveTo(3,5+i*6);ctx.lineTo(14-3*i,5+i*6)}
            ctx.moveTo(18,4);ctx.lineTo(18,20)
            ctx.moveTo(14,16);ctx.lineTo(18,20);ctx.lineTo(22,16);ctx.stroke()
        } else if(kind==="reset") {
            ctx.beginPath();ctx.arc(12,12,8.5,-Math.PI*0.85,Math.PI*0.87);ctx.stroke()
            ctx.beginPath();ctx.moveTo(3.5,3);ctx.lineTo(3.5,9);ctx.lineTo(9.5,9);ctx.stroke()
        } else if(kind==="view") {
            ctx.beginPath();ctx.moveTo(1.5,12);ctx.bezierCurveTo(7,2.5,17,2.5,22.5,12)
            ctx.bezierCurveTo(17,21.5,7,21.5,1.5,12);ctx.closePath();ctx.stroke()
            ctx.beginPath();ctx.arc(12,12,3.2,0,2*Math.PI);ctx.stroke()
        } else if(kind==="confirm") {
            ctx.lineWidth=2.4;ctx.beginPath();ctx.moveTo(4,12);ctx.lineTo(9.5,17.5);ctx.lineTo(20,6.5);ctx.stroke()
        } else if(kind==="waiting") {
            ctx.beginPath();ctx.arc(12,12,9,0,2*Math.PI);ctx.stroke()
            ctx.beginPath();ctx.moveTo(12,6.5);ctx.lineTo(12,12);ctx.lineTo(16,14.5);ctx.stroke()
        } else if(kind==="pause") {
            ctx.fillRect(5,4,5,16);ctx.fillRect(14,4,5,16)
        } else if(kind==="play" || kind==="previous" || kind==="next") {
            if(kind==="previous"){ctx.translate(24,0);ctx.scale(-1,1)}
            if(kind!=="play")ctx.fillRect(18,4,2.5,16)
            ctx.beginPath()
            ctx.moveTo(kind==="play"?6:4,3);ctx.lineTo(kind==="play"?21:17,12)
            ctx.lineTo(kind==="play"?6:4,21);ctx.closePath();ctx.fill()
        } else if(kind==="film") {
            ctx.strokeRect(2,4,20,16)
            for(let x=5;x<22;x+=5){ctx.fillRect(x-1,6,2,2);ctx.fillRect(x-1,16,2,2)}
            ctx.beginPath();ctx.moveTo(10,8);ctx.lineTo(16,12);ctx.lineTo(10,16);ctx.closePath();ctx.fill()
        } else if(kind==="replay-save") {
            ctx.strokeRect(3,3,18,16)
            for(let x=6;x<=18;x+=6){ctx.beginPath();ctx.moveTo(x,3);ctx.lineTo(x,6);ctx.stroke()}
            ctx.beginPath();ctx.moveTo(12,9);ctx.lineTo(12,16);ctx.moveTo(8,12);ctx.lineTo(12,16);ctx.lineTo(16,12);ctx.stroke()
        } else if(kind==="exit-practice") {
            ctx.beginPath();ctx.moveTo(10,3);ctx.lineTo(4,3);ctx.lineTo(4,21);ctx.lineTo(10,21)
            ctx.moveTo(10,12);ctx.lineTo(21,12);ctx.moveTo(16,7);ctx.lineTo(21,12);ctx.lineTo(16,17);ctx.stroke()
        } else if(kind==="surrender") {
            ctx.beginPath();ctx.moveTo(6,21);ctx.lineTo(6,3);ctx.stroke()
            ctx.beginPath();ctx.moveTo(6,4);ctx.bezierCurveTo(11,1,14,7,20,4)
            ctx.lineTo(20,14);ctx.bezierCurveTo(14,17,11,11,6,14);ctx.closePath();ctx.fill()
        } else if(kind==="shuffle") {
            ctx.beginPath()
            ctx.moveTo(3,18);ctx.lineTo(6,18);ctx.bezierCurveTo(11,18,13,6,18,6);ctx.lineTo(21,6)
            ctx.moveTo(17.5,2.5);ctx.lineTo(21,6);ctx.lineTo(17.5,9.5)
            ctx.moveTo(3,6);ctx.lineTo(6,6);ctx.quadraticCurveTo(8,6,10,9)
            ctx.moveTo(14,15);ctx.quadraticCurveTo(16,18,18,18);ctx.lineTo(21,18)
            ctx.moveTo(17.5,14.5);ctx.lineTo(21,18);ctx.lineTo(17.5,21.5);ctx.stroke()
        } else if(kind==="available") {
            ctx.beginPath();ctx.moveTo(14,3);ctx.lineTo(5,14);ctx.lineTo(11,14)
            ctx.lineTo(10,21);ctx.lineTo(19,10);ctx.lineTo(13,10);ctx.closePath();ctx.fill()
        } else {
            ctx.beginPath();ctx.moveTo(6,16);ctx.lineTo(7.5,13);ctx.lineTo(7.5,10)
            ctx.bezierCurveTo(7.5,4,16.5,4,16.5,10);ctx.lineTo(16.5,13);ctx.lineTo(18,16)
            ctx.closePath();ctx.stroke()
            ctx.beginPath();ctx.arc(12,17,2,0,Math.PI);ctx.stroke()
            ctx.beginPath();ctx.moveTo(12,3.5);ctx.lineTo(12,5.5);ctx.stroke()
            if(kind==="ignore") {
                ctx.beginPath();ctx.moveTo(3,3);ctx.lineTo(21,21);ctx.stroke()
            } else {
                ctx.beginPath();ctx.moveTo(4,6);ctx.quadraticCurveTo(1,10,4,13)
                ctx.moveTo(20,6);ctx.quadraticCurveTo(23,10,20,13);ctx.stroke()
            }
        }
    }
}
