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
    ribbon(12,0,"#334c99cc")
    ribbon(4,0,"#ac9deafa")
    ribbon(1.9,0,"#edffff")
    for(const side of [-1,1])ribbon(1.4,side*7,"#ab8febff")
    c.translate(end*a.span,a.pathY(end))
    c.rotate(Math.atan2(4*a.bow*(2*end-1),a.span))
    c.scale(unit,unit)
    glow(c,19,"#ffffff","#809deafa","#002688ff")
    for(const side of [-1,1]) {
        c.beginPath()
        c.moveTo(4,0);c.lineTo(-24,side*15);c.lineTo(-6,0)
        c.closePath()
        c.fillStyle="#e2fcff"
        c.fill()
    }
}


// 两条不同曲率的星轨在撞点交叉。前端先甩出，尾端追过撞点后整条消散。
function sweep(c,t,angle,radius,bend,warm) {
    const front=1-Math.pow(1-Math.min(1,t*2.5),3)
    const start=-0.56+1.47*t*t
    const end=0.34+0.66*front
    c.save()
    c.rotate(angle)
    function blade(width,offset,color) {
        c.beginPath()
        for(const side of [1,-1]) {
            for(let i=0;i<=24;++i) {
                const u=side>0 ? i/24 : 1-i/24
                const v=start+u*(end-start)
                const y=bend*v*v+Math.sin(u*Math.PI)*(side*width+offset)
                if(!i && side>0)c.moveTo(v*radius,y)
                else c.lineTo(v*radius,y)
            }
        }
        c.closePath()
        c.fillStyle=color
        c.fill()
    }
    blade(19,0,warm?"#30ff8e21":"#303e97ff")
    blade(9,0,warm?"#95ff9c32":"#9071dbff")
    blade(4,0,warm?"#fff4ab":"#c2faff")
    blade(1.7,0,"#ffffff")
    blade(1,-15,warm?"#ffffca":"#aeecff")
    blade(0.8,22,warm?"#dcffb34a":"#db68dbff")
    c.restore()
}

function star(c,length,width,color) {
    for(let k=0;k<4;++k) {
        point(c,k%2 ? length*0.58 : length,width,color)
        c.rotate(Math.PI/2)
    }
}

// 撞击方向决定碎片飞散的主轴，轨迹由进度直接计算，录像变速也不会随机跳帧。
function impact(c,t,rotation) {
    if(t<=0)return
    const spread=1-Math.pow(1-t,3)
    const fade=1-t*t
    const angle=-rotation*Math.PI/180
    c.globalAlpha=fade
    glow(c,146,"#f5162647","#a2071230","#00051531")
    glow(c,119,"#eeffffff","#ac269bff","#002c4fff")
    for(let i=0;i<32;++i) {
        const speed=((i*13)%31)/31
        const direction=i*2.4
        const reach=spread*(58+speed*116)
        c.save()
        c.rotate(direction)
        c.translate(10+reach,0)
        c.globalAlpha=fade*(0.5+speed*0.5)
        const color=i%3 ? "#ffcb66" : "#85edff"
        if(i%5===0) {
            c.rotate(angle-direction+0.25)
            star(c,6+speed*11,2.5,"#fffbe4")
        } else {
            const length=(20+speed*65)*(1-t)**2
            point(c,length,2.3+speed*3,color)
            point(c,length*0.8,1.5,"#fffdf1")
        }
        c.restore()
    }
    // 蓝白长刃向两侧扩张，金色短刃逆向划过，形成偏心的 S 形余迹。
    c.globalAlpha=fade
    const tilt=angle-0.65+0.35*spread
    sweep(c,t,tilt,193,56,false)
    sweep(c,t,tilt+Math.PI,170,48,false)
    sweep(c,t,angle+0.86-0.48*spread,141,-54,true)
    sweep(c,t,angle+Math.PI+0.86-0.48*spread,130,-40,true)
    c.globalAlpha=(1-t)**2
    glow(c,92,"#ffffffff","#fffec156","#00ff7011")
    c.rotate(angle+0.24)
    star(c,120*(1-t),15,"#ffffd3")
    star(c,146*(1-t),4,"#ffffff")
}
