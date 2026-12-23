.pragma library

// 手牌正常展开时的卡间距，额外卡组弹窗也沿用这个值。
var handGap = 8

// 卡位只用稳定的索引，卡片内容独立更新。一次增删整段，避免重复触发布局。
function syncDeckSlots(slots, count) {
    if (slots.count > count) slots.remove(count, slots.count - count)
    else if (slots.count < count) {
        const added = []
        for (let i = slots.count; i < count; ++i) added.push({position: i})
        slots.append(added)
    }
}

// 换备时允许临时超量，继续缩短横向步长，避免增加行数或藏住最后一张卡。
function deckColumns(count, main, exchanging) {
    const columns = Math.max(10, main ? Math.ceil(count / 4) : count)
    return exchanging ? columns : Math.min(15, columns)
}

function deckRows(count, main) {
    return Math.ceil(count / deckColumns(count, main))
}

// 两端的卡边固定，列数增加时先吃掉留白，再由右卡覆盖左卡。
function deckStep(span, width, columns) {
    return (span - width) / (columns - 1)
}

// 侧栏横纵共用同一叠放比例，每张卡沿两个方向都露出四分之三。
var sideColumns = 6
var sideStep = 0.75
var sideRowSpan = 1 + (sideColumns - 1) * sideStep
var sidePadding = 7

// 用户实测带卡套尺寸：65 × 93 mm，40 张共厚 30 mm。
function sleeveAspectRatio() { return 65 / 93 }
function stackDepth(count, cardHeight) {
    // 保留单张贴场地的绘制方式；成堆后按实测总厚度换算为场地单位。
    return count > 1 ? count * (30 / 40) * cardHeight / 93 : 0
}
// 将抬高的牌面沿相机射线投回场地平面，再交给场地矩阵统一投影。
// 相机在场心后方 D*sin(倾角)、上方 D*cos(倾角)，不另设厚度专用消失点。
function stackLift(depth, centerX, centerY, tiltDegrees, cameraDistance) {
    const angle = tiltDegrees * Math.PI / 180
    const cameraHeight = cameraDistance * Math.cos(angle)
    const cameraY = 360 + cameraDistance * Math.sin(angle)
    const scale = 1 / (1 - depth / cameraHeight)
    return {scale: scale, x: (centerX - 500) * (scale - 1), y: (centerY - cameraY) * (scale - 1)}
}
// 在卡片自己的桌面坐标中，右边贴桌，左边绕它划半圆。
// 先抬边再把支点滑回左侧，起落时支点速度均为零，最后正好回到原卡位。
function openingFrame(t, rotation, camera, width, height, clearance) {
    const angle = t * Math.PI
    const slide = t*t*t*(4-3*t)
    // 空中翻牌绕卡心转动，clearance 是较低一边离桌面的高度。
    const pivot = clearance===undefined ? width * (1-slide) : width/2 * (1+Math.cos(angle))
    const free = pivot - width * Math.cos(angle)
    const base = clearance || 0, z = base + width * Math.sin(angle)
    const yaw = rotation * Math.PI / 180, c = Math.cos(yaw), s = Math.sin(yaw)
    const eyeX = width/2 + camera.x*c + camera.y*s
    const eyeY = height/2 - camera.x*s + camera.y*c
    // 把抬起的长边沿视线投回桌面。相机偏离卡位时，看到正面的时刻也会偏离中点。
    function edge(x, depth) {
        const lift = depth / (camera.z-depth)
        const px = x + (x-eyeX)*lift
        return [{x:px,y:-eyeY*lift},{x:px,y:height+(height-eyeY)*lift}]
    }
    const [top,bottom] = edge(free,z), [a,b] = edge(pivot,base)
    const faceUp = top.x > a.x
    // 从左上方照向桌面，投影与支点相接，随卡片转向保持光源方向。
    const lx = 0.25*c+0.35*s, ly = 0.35*c-0.25*s
    const x0 = pivot+base*lx, x1 = free+z*lx
    return {pivot:pivot, free:free, z:z, base:base, faceUp:faceUp,
            edgeX:a.x, edgeWidth:Math.abs(top.x-a.x), edgeTop:Math.min(a.y,top.y), edgeBottom:Math.max(b.y,bottom.y),
            corners:faceUp ? [a,top,bottom,b] : [top,a,b,bottom],
            shadow:[{x:x0,y:base*ly},{x:x1,y:z*ly},{x:x1,y:height+z*ly},{x:x0,y:height+base*ly}]}
}
function pose(corners, rotation) {
    const center = {x: 0, y: 0}
    for(const point of corners) { center.x += point.x / 4; center.y += point.y / 4 }
    return {corners: corners, center: center, rotation: rotation || 0}
}
function rectangle(x, y, width, height, rotation) {
    const cx = x + width / 2, cy = y + height / 2, a = (rotation || 0) * Math.PI / 180
    return pose([[-width/2,-height/2],[width/2,-height/2],[width/2,height/2],[-width/2,height/2]].map(p => ({
        x: cx + p[0]*Math.cos(a)-p[1]*Math.sin(a), y: cy+p[0]*Math.sin(a)+p[1]*Math.cos(a)})), rotation)
}
function normalized(value) {
    return value.corners ? value : rectangle(value.x,value.y,value.width,value.width*254/177,value.rotation)
}
function interpolate(source, destination, progress) {
    const from = normalized(source), to = normalized(destination)
    const delta = ((to.rotation-from.rotation+540)%360)-180
    const angle = (from.rotation+delta*progress)*Math.PI/180
    const center = {x: from.center.x+(to.center.x-from.center.x)*progress,
        y: from.center.y+(to.center.y-from.center.y)*progress}
    function unrotate(point, p) {
        const a=-p.rotation*Math.PI/180, x=point.x-p.center.x, y=point.y-p.center.y
        return {x: x*Math.cos(a)-y*Math.sin(a), y: x*Math.sin(a)+y*Math.cos(a)}
    }
    return pose(from.corners.map((point,i) => {
        const a=unrotate(point,from), b=unrotate(to.corners[i],to)
        const x=a.x+(b.x-a.x)*progress, y=a.y+(b.y-a.y)*progress
        return {x: center.x+x*Math.cos(angle)-y*Math.sin(angle), y: center.y+x*Math.sin(angle)+y*Math.cos(angle)}
    }), from.rotation+delta*progress)
}
// 单位矩形到真实四边形的单应变换；终点与场地使用相同的四角，不切换绘制比例。
function matrix(corners, width, height) {
    width = width || 177; height = height || 254
    const a=corners[0], b=corners[1], c=corners[2], d=corners[3]
    const dx1=b.x-c.x, dx2=d.x-c.x, dx3=a.x-b.x+c.x-d.x
    const dy1=b.y-c.y, dy2=d.y-c.y, dy3=a.y-b.y+c.y-d.y
    const determinant=dx1*dy2-dx2*dy1
    const g=Math.abs(determinant)>0.00001 ? (dx3*dy2-dx2*dy3)/determinant : 0
    const h=Math.abs(determinant)>0.00001 ? (dx1*dy3-dx3*dy1)/determinant : 0
    return Qt.matrix4x4((b.x-a.x+g*b.x)/width,(d.x-a.x+h*d.x)/height,0,a.x,
                       (b.y-a.y+g*b.y)/width,(d.y-a.y+h*d.y)/height,0,a.y,
                       0,0,1,0, g/width,h/height,0,1)
}
