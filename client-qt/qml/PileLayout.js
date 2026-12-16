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
    if (location === 16 && count > 1 && available(0)/(count-1) < (player ? 21 : 27)) {
        let best = -Infinity
        for (let rows=2; rows<=Math.min(small ? 6 : 8,count); ++rows) {
            const dy = Math.min(49,(small ? (count>30 ? 68 : 94) : 151)/(rows-1))
            const spans = Array.from({length:rows},(_,j)=>available(dy*j)-(j ? bypass : 0))
            if (Math.min(...spans)<2) continue
            const sizes = spans.map(()=>1)
            for (let i=rows; i<count; ++i) {
                let largest=0
                spans.forEach((s,j)=>{ if (s/sizes[j]>spans[largest]/sizes[largest]) largest=j })
                sizes[largest]++
            }
            const dx = Math.min(...spans.map((s,j)=>s/Math.max(1,sizes[j]-1)))
            const score = Math.min(dx,dy*.78)+Math.min(dx,45)*.24+dy*.035
            if (score>best) { best=score; lengths=sizes; line=dy }
        }
    }
    const slots = []
    lengths.forEach((n,row)=>{
        const v=row*line, start=row ? bypass : 0
        const step=Math.min(61,(available(v)-start)/Math.max(1,n-1))
        for (let col=0; col<n; ++col) {
            const ratio=col/Math.max(1,n-1)
            const clearTurn=!row && small && count>=40 ? Math.min(19,available(v)*.16)*Math.min(1,ratio*5)*(1-ratio) : 0
            slots.push({u:start+step*col+clearTurn,v,row,col,step,line})
        }
    })
    return {slots,travel:Math.max(1,...slots.map(s=>s.u)),bypass,side,direction,x,y,cameraY,cameraZ,
            base:covered*depth,turn:location===32,angle:player ? Math.PI : 0,
            duration:location===32 ? 196 : Math.min(194,128+count*3.1)}
}

// 底面与各支撑面的高度差在重叠矩形上是线性的，按斜率取极值角即可避免互穿。
function support(placed,u,v,a,b,base,settle) {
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
    if (base && u<2*half) z=Math.max(z,base+a*(u-half))
    return z + depth*Math.hypot(1,a,b)
}

function frame(plan, progress) {
    if (!plan) return []
    const t=Math.min(progress*196,plan.duration)
    // 等墓地顶牌离开再旋转除外，避免转过的角扫到厚牌叠。
    const angle=plan.angle-(plan.turn ? Math.PI/2*(1-ease((t-58)/50)) : 0)
    const c=Math.cos(angle), s=Math.sin(angle)
    const stage=plan.turn ? clamp((t-108)/88) : t/plan.duration
    const front=plan.travel*(1-Math.pow(1-stage,1.85))
    const rowPhase=ease((front-plan.bypass)/Math.max(1,plan.travel-plan.bypass))
    const stack=[]
    for (const dest of plan.slots) {
        const i=stack.length, prev=stack[i-1]
        const u=Math.min(dest.u,front), v=dest.v*rowPhase
        const tip=dest.col ? ease((u-prev.u)/Math.max(1,dest.step)) : 0
        const slope=Math.min(plan.base && i===1 ? .2 : .046,(depth+(i===1 ? plan.base : 0))/Math.max(1,dest.step))
        const a=dest.row ? -slope*ease(front/plan.bypass) : dest.col ? prev.a*(1-tip)-slope*tip : 0
        const b=dest.row ? -Math.min(.032,depth/dest.line)*rowPhase : 0
        const z=support(stack,u,v,a,b,plan.base,Math.min(26,(1-stage)*130))
        const corner=(dx,dy)=>{
            const x=c*dx-s*dy, y=s*dx+c*dy
            const lift=plan.cameraZ/(plan.cameraZ-z-a*x*plan.side-b*y*plan.direction)
            return Qt.point(500+(plan.x+plan.side*u+x-500)*lift,
                            plan.cameraY+(plan.y+plan.direction*v+y-plan.cameraY)*lift)
        }
        stack.push({u,v,a,b,z,corners:[corner(-half,-56.5),corner(half,-56.5),corner(half,56.5),corner(-half,56.5)]})
    }
    return stack
}
