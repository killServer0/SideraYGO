.pragma library

function glow(c, radius, core, tint, edge) {
    const light=c.createRadialGradient(0,0,0,0,0,radius)
    light.addColorStop(0,core)
    light.addColorStop(0.32,tint)
    light.addColorStop(1,edge)
    c.fillStyle=light
    c.fillRect(-radius,-radius,2*radius,2*radius)
}

function point(c, length, width, color) {
    c.beginPath()
    c.moveTo(-length*0.16,0)
    c.lineTo(0,-width)
    c.lineTo(length,0)
    c.lineTo(0,width)
    c.closePath()
    c.fillStyle=color
    c.fill()
}

// 宣言只预告方向。收束的双轨沿弧线滑过，光锋在目标处淡出。
function declaration(c, a) {
    const end=a.head, start=Math.max(a.tail,end-0.54), unit=a.unit
    c.globalAlpha=Math.min(1,a.flow*7,(1-a.flow)/0.32)
    function ribbon(thickness,offset,color) {
        c.beginPath()
        for(const side of [1,-1]) {
            for(let i=0;i<=16;i++) {
                const u=side===1 ? i/16 : 1-i/16
                const t=start+(end-start)*u
                const swell=Math.sin(Math.PI*u)*unit
                const y=a.pathY(t)+swell*(offset+side*thickness*u)
                if(i===0 && side===1)c.moveTo(t*a.span,y)
                else c.lineTo(t*a.span,y)
            }
        }
        c.closePath()
        c.fillStyle=color
        c.fill()
    }
    ribbon(16,0,"#432dafff")
    ribbon(5,0,"#ce65ddff")
    ribbon(1.9,0,"#edffff")
    for(const side of [-1,1])ribbon(1.4,side*7,"#ab8febff")
    c.translate(end*a.span,a.pathY(end))
    c.rotate(Math.atan2(4*a.bow*(2*end-1),a.span))
    c.scale(unit,unit)
    glow(c,24,"#ffffff","#9941daff","#002688ff")
    for(const side of [-1,1]) {
        c.beginPath()
        c.moveTo(4,0);c.lineTo(-24,side*15);c.lineTo(-6,0)
        c.closePath()
        c.fillStyle="#e2fcff"
        c.fill()
    }
}

// 方框沿屏幕轻微偏转，避免斜攻和反向攻击时竖起来。四角亮度先于边线衰减。
function shockFrame(c,t,rotation) {
    c.save()
    c.rotate(-rotation*Math.PI/180+0.24-0.23*t)
    const size=1-Math.pow(1-t,4)
    const w=51+size*77, h=34+size*53
    for(const [width,color] of [[14,"#292c80ff"],[7,"#6b36bfff"],[3.5,"#6ee7ff"],[1.4,"#f8ffff"]]) {
        c.strokeStyle=color
        c.lineWidth=width
        c.strokeRect(-w,-h,2*w,2*h)
    }
    c.globalAlpha*=1-t
    for(const x of [-1,1])for(const y of [-1,1]) {
        c.save()
        c.translate(x*w,y*h)
        c.rotate(Math.atan2(y*h,x*w))
        point(c,28,3,"#d1f7ff")
        c.rotate(Math.PI/2)
        point(c,9,2,"#ffffff")
        c.restore()
    }
    c.restore()
}

// 每条碎光的方向和速度固定，逐帧回放与录像导出保持一致。
function impact(c,t,rotation) {
    if(t<=0)return
    const spread=1-(1-t)*(1-t)
    c.globalAlpha=1-t*t
    shockFrame(c,t,rotation)
    c.globalAlpha=1-t
    glow(c,78,"#fffce4","#adffb452","#00ff7825")
    for(let i=0;i<18;++i) {
        const speed=((i*7)%17)/17
        c.save()
        c.rotate(i*2.4+0.22)
        c.translate(9+spread*(54+speed*76),0)
        point(c,(12+speed*36)*(1-t),1.3+speed*1.7,i%3 ? "#ffe095" : "#9fecff")
        c.restore()
    }
    c.globalAlpha=Math.pow(1-t,2)
    c.rotate(0.36)
    for(let i=0;i<4;++i) {
        const length=(i%2 ? 60 : 108)*(1-0.6*t)
        point(c,length,8,"#adffb544")
        point(c,length,3.5,"#ffffff")
        c.rotate(Math.PI/2)
    }
}
