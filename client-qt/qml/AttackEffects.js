.pragma library

function glow(c, radius, core, tint, edge) {
    const light=c.createRadialGradient(0,0,0,0,0,radius)
    light.addColorStop(0,core)
    light.addColorStop(0.32,tint)
    light.addColorStop(1,edge)
    c.fillStyle=light
    c.fillRect(-radius,-radius,2*radius,2*radius)
}

function flare(c,w,h,core,tint,edge) {
    c.save()
    c.scale(w,h)
    glow(c,1,core,tint,edge)
    c.restore()
}

function line(c,x,y,X,Y,w,color) {
    c.beginPath();c.moveTo(x,y);c.lineTo(X,Y)
    c.lineWidth=w;c.strokeStyle=color;c.stroke()
}
function pulse(c,width,height,alpha) {
    c.globalAlpha=alpha
    flare(c,width,height,"#ffffff","#cc91d9ff","#002569dd")
    flare(c,width,2,"#ffffff","#eccefcff","#005ab8ff")
}

// 固定的弧形指向带，尖端留在目标卡内，直攻则停在桌沿内侧。
function declaration(c,span,direct) {
    const start=Math.min(32,span*0.18), tip=span-(direct?18:10)
    const length=tip-start, size=Math.min(1,length/115)
    if(size<=0)return
    const bow=Math.min(26,length*0.08), neck=length-35*size
    function path(x){return -4*bow*(x/length)*(1-x/length)}
    c.translate(start,0)
    const g=c.createLinearGradient(0,0,length,0)
    g.addColorStop(0,"#003fceff")
    g.addColorStop(0.14,"#9047c8ff")
    g.addColorStop(0.82,"#db58d8ff")
    g.addColorStop(1,"#f4eeffff")
    c.beginPath()
    for(const side of [-1,1]) {
        if(side===1)c.lineTo(neck,path(neck)+23*size)
        for(let i=0;i<=24;i++) {
            const u=side===1 ? 1-i/24 : i/24
            const x=neck*u, y=path(x)+side*size*(5+6*u)
            if(!i && side<0)c.moveTo(x,y)
            else c.lineTo(x,y)
        }
        if(side<0) {
            c.lineTo(neck,path(neck)-23*size)
            c.lineTo(length,0)
        }
    }
    c.closePath()
    c.lineJoin="round"
    c.lineWidth=5*size;c.strokeStyle="#ac061b36";c.stroke()
    c.lineWidth=2*size;c.strokeStyle="#c6faff";c.stroke()
    c.fillStyle=g;c.fill()
    c.beginPath()
    c.moveTo(0,0);c.quadraticCurveTo(length/2,-2*bow,length,0)
    c.lineTo(neck,path(neck)+23*size)
    c.lineTo(neck,path(neck)+11*size)
    c.quadraticCurveTo(neck/2,-2*bow*neck/length+8*size,0,5*size)
    c.closePath()
    c.fillStyle="#614d84db";c.fill()
    for(let i=1;i<=2;++i) {
        const x=neck-(i*16)*size
        for(const side of [-1,1])
            line(c,x-7*size,path(x-7*size)+side*8*size,x,path(x),2.5*size,"#e2fcff")
    }
}

function directImpact(c,t) {
    const fade=(1-t)**1.6, p=1-(1-t)**3
    for(const side of [-1,1]){
        c.save();c.scale(side,1)
        for(let i=0;i<12;i++){
            const u=(t-i*0.012)/(1-i*0.012)
            if(u<=0)continue
            const v=1-(1-u)**4
            c.save()
            c.rotate(0.006*i*i)
            c.translate((80+122*Math.cos(i*1.53)**2)*v,0)
            pulse(c,132*(1-u),i%3===0?14:3,(1-u)**1.4*(1-i/16))
            c.restore()
        }
        c.restore()
    }
    pulse(c,128+172*p,28,fade)
    flare(c,88,65,"#ffffff","#dd97e7ff","#002966bc")
}

function impact(c,t,rotation,direct) {
    if(t<=0 || t>=1)return
    const angle=rotation*Math.PI/180
    c.rotate((direct && angle>0 ? Math.PI : 0)-angle)
    c.globalAlpha=(1-t)**1.35
    flare(c,146,117,"#b7e8fcff","#775583bd","#00001739")
    if(direct) {
        directImpact(c,t)
        return
    }
    // 怪兽受击时，以目标卡为中心依次展开三层折射面。
    c.rotate(0.16)
    for(let i=0;i<3;i++) {
        const u=(t-i*0.083)/(1-i*0.083)
        if(u<=0)continue
        const v=1-(1-u)**3
        c.save()
        c.translate((i-1)*v*11,(i-1)*v*21)
        c.rotate((i-1)*0.14+0.085*v)
        const w=31+v*74,h=40+v*69
        c.globalAlpha=(1-u)**1.55
        const g=c.createLinearGradient(-w,-h,w,h)
        g.addColorStop(0,"#899ae6ff");g.addColorStop(0.23,"#115cc6ff")
        g.addColorStop(0.52,"#0017346e");g.addColorStop(1,"#5558b9ff")
        c.fillStyle=g;c.fillRect(-w,-h,2*w,2*h)
        for(const side of [-1,1]) {
            c.save()
            if(side<0)c.rotate(Math.PI)
            for(let k=0;k<2;k++){
                const l=k?h:w, y=k?w:h
                c.save()
                if(k)c.rotate(Math.PI/2)
                c.translate(0,-y)
                const e=c.createLinearGradient(-l,0,l,0)
                e.addColorStop(0,"#ffffffff");e.addColorStop(0.24,"#9c82ceff")
                e.addColorStop(0.60,"#105acaff");e.addColorStop(1,"#e297fcff")
                line(c,-l,0,l,0,7,"#3057c2ff")
                line(c,-l,0,l,0,1.6,e)
                line(c,-l+4,3,-l+18,3,0.7,"#d5f5ff")
                c.translate(-l,0)
                flare(c,24,5,"#ffffff","#a779deff","#003086cc")
                c.restore()
            }
            c.restore()
        }
        c.restore()
    }
    pulse(c,124,24,(1-t)**2.5)
    flare(c,53,47,"#ffffff","#eea3efff","#003574c2")
}
