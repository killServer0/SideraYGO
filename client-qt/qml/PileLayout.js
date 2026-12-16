.pragma library
.import "CardGeometry.js" as Geometry

// 在透视变换前的牌桌坐标中计算，u 朝外，v 沿续排方向，z 垂直桌面。
var height = 113
var half = height * Geometry.sleeveAspectRatio() / 2
var depth = Geometry.stackDepth(40, height) / 40
function clamp(v) { return Math.max(0, Math.min(1, v)) }
function ease(v) { const t = clamp(v); return t*t*(3-2*t) }

function layout(field, player, location, count, covered, x, y) {
    if (!count) return null
    const side = x > 500 ? 1 : -1
    const direction = player ? -1 : 1
    const distance = field.cameraDistance
    const angle = field.tiltDegrees * Math.PI / 180
    const cameraZ = distance * Math.cos(angle)
    const cameraY = 360 + distance * Math.sin(angle)
    const scale = Math.max(.01,field.fitScale)
    const small = field.width/(2*scale) < 610
    // 场地外框比投影容器每侧多 6，窄窗把其中 2 个设计像素用于第二排。
    const usable = (field.width/2 + (small ? 2 : -7)) / scale
    const deckCount = (player ? field.scene.opponentDeck : field.scene.ownDeck)?.length || 0
    // 顶面比底座更靠外，换排前内侧牌边须完全越过卡组的顶角。
    const deckScale = cameraZ / (cameraZ - Geometry.stackDepth(deckCount,height))
    const bypass = Math.ceil((Math.abs(x-500)+half)*deckScale - Math.abs(x-500)+half+7)
    function available(v) {
        const z = (covered + count * (small ? .91 : .4) + 2) * depth
        const k = 1-z/cameraZ
        const far = (y + direction*v + height/2 - (1-k)*cameraY) / k
        return Math.max(0,Math.floor(usable*(1+field.perspective*(1-far/720))*k - Math.abs(x-500) - half))
    }
    let lengths = [count], line = 0
    // 优先看清露出的卡名和插画。空间不够安全换排时，只在原行压紧间距。
    // 露出约三分之二张卡后，优先保留整张高度。空间不足时横向和纵向一起比较。
    const single = available(0)/Math.max(1,count-1)
    if (location === 16 && count > 1 && single < 2*half*.68) {
        let best = single<half*.5 ? -Infinity : single*1.1
        for (let rows=2; rows<=Math.min(small ? 6 : 8,count); ++rows) {
            const dy = Math.min(76,(small ? (count>30 ? 68 : 94) : 151)/(rows-1))
            const spans = Array.from({length:rows},(_,j)=>available(dy*j)-(j ? bypass : 0))
            if (Math.min(...spans)<2) continue
            const sizes = spans.map(()=>1)
            for (let i=rows; i<count; ++i) {
                let largest=0
                spans.forEach((s,j)=>{ if (s/sizes[j]>spans[largest]/sizes[largest]) largest=j })
                sizes[largest]++
            }
            const dx = Math.min(...spans.map((s,j)=>s/Math.max(1,sizes[j]-1)))
            const score = Math.min(dx,dy*.82,61)+Math.min(dx,61)*.15-1.5*(rows-1)
            if (score>best) { best=score; lengths=sizes; line=dy }
        }
    }
    // 对方表侧额外先整叠移到牌堆右边，留出顶面透视和一小段桌面间隙。
    const aside = location===64 && player===1
        ? Math.ceil(2*half+8+(Math.abs(x-500)+half)*covered*depth/(cameraZ-covered*depth)) : 0
    const slots = []
    lengths.forEach((n,row)=>{
        const v=row*line, start=row ? bypass : aside
        const step=Math.max(0,Math.min(61,(available(v)-start)/Math.max(1,n-1)))
        for (let col=0; col<n; ++col) {
            const ratio=col/Math.max(1,n-1)
            const clearTurn=!row && small && count>=40 ? Math.min(19,available(v)*.16)*Math.min(1,ratio*5)*(1-ratio) : 0
            slots.push({u:start+step*col+clearTurn,v,row,col,step,line})
        }
    })
    return {slots,travel:Math.max(1,...slots.map(s=>s.u)),bypass,side,direction,x,y,cameraY,cameraZ,
            aside,base:covered*depth,turn:location===32,angle:player ? Math.PI : 0}
}

// 底面与各支撑面的高度差在重叠矩形上是线性的，按斜率取极值角即可避免互穿。
function support(placed,u,v,a,b,settle) {
    const h=height/2
    let z=half*Math.abs(a)+h*Math.abs(b)
    for (const q of placed) {
        const du=q.u-u, dv=q.v-v
        const gap=Math.max(0,Math.abs(du)-2*half,Math.abs(dv)-height)
        if (gap>0 && gap>=settle) continue
        const da=q.a-a, db=q.b-b
        const x=da>0 ? Math.min(half,du+half) : Math.max(-half,du-half)
        const y=db>0 ? Math.min(h,dv+h) : Math.max(-h,dv-h)
        const contact=q.z-du*q.a-dv*q.b+da*x+db*y
        // 滑过支撑边缘时短暂缓降，停下后只计算实际接触。
        z=Math.max(z,gap>0 ? contact*(1-ease(gap/settle)) : contact)
    }
    return z + depth*Math.hypot(1,a,b)
}

function frame(plan, progress, previous, amount) {
    if (!plan) return []
    const t=progress
    // 等墓地顶牌离开再旋转除外，避免转过的角扫到厚牌叠。
    const angle=plan.angle-(plan.turn ? Math.PI/2*(1-ease((t-.3)/.25)) : 0)
    const c=Math.cos(angle), s=Math.sin(angle)
    const stage=plan.turn ? clamp((t-.55)/.45) : progress
    // 先越过堆边，再垂直落桌，最后从落点水平铺开。逆向沿同一路径合拢。
    const settled=plan.aside ? ease((stage-.36)/.18) : 1
    const front=plan.aside ? plan.aside*clamp(stage/.36)
        +(plan.travel-plan.aside)*clamp((stage-.54)/.46) : plan.travel*stage
    const rowPhase=ease((front-plan.bypass)/Math.max(1,plan.travel-plan.bypass))
    const stack=[]
    for (const dest of plan.slots) {
        const i=stack.length, prev=stack[i-1]
        let u=Math.min(dest.u,front), v=dest.v*rowPhase
        const old=previous?.[i]
        if (old && amount<1) {
            // 换排要绕过卡组外角，不让卡片沿对角线抄近路。
            if (old.v && u<plan.bypass) {
                v=old.v*(1-clamp(amount*2))
                u=old.u+(u-old.u)*clamp(amount*2-1)
            } else if (v && old.u<plan.bypass) {
                u=old.u+(u-old.u)*clamp(amount*2)
                v*=clamp(amount*2-1)
            } else {
                u=old.u+(u-old.u)*amount
                v=old.v+(v-old.v)*amount
            }
        }
        const tip=dest.col ? ease((u-prev.u)/Math.max(1,dest.step)) : 0
        const slope=Math.min(.046,depth/Math.max(1,dest.step))
        const a=dest.row ? -slope*ease(front/plan.bypass) : dest.col ? prev.a*(1-tip)-slope*tip : 0
        const b=dest.row ? -Math.min(.032,depth/dest.line)*rowPhase : 0
        const z=support(stack,u,v,a,b,Math.min(26,(1-stage)*130))
            +(i===0 ? plan.base*(1-settled) : 0)
        const corner=(dx,dy)=>{
            const x=c*dx-s*dy, y=s*dx+c*dy
            const lift=plan.cameraZ/(plan.cameraZ-z-a*x*plan.side-b*y*plan.direction)
            return Qt.point(500+(plan.x+plan.side*u+x-500)*lift,
                            plan.cameraY+(plan.y+plan.direction*v+y-plan.cameraY)*lift)
        }
        stack.push({u,v,a,b,z,rotation:angle*180/Math.PI,corners:[corner(-half,-56.5),corner(half,-56.5),corner(half,56.5),corner(-half,56.5)]})
    }
    return stack
}
