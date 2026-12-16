import QtQuick

// 只在尺寸和色调变化时重绘。短提示用渐隐两翼，需阅读的长问题用实底。
Canvas {
    property color accent: "#8edfff"
    property bool ribbon: false
    property bool compact: false
    enabled: false
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onAccentChanged: requestPaint()
    onCompactChanged: requestPaint()
    onRibbonChanged: requestPaint()
    onPaint: {
        if (width < 2 || height < 2) return
        const c = getContext("2d")
        c.reset()
        const w = width, h = height
        const cut = compact ? 7 : 12
        const inset = ribbon ? (compact ? 10 : 32) : 1
        // 直线切角保留完整的正文区。上下沿只在进入和退出文字区时提亮。
        c.beginPath()
        c.moveTo(inset+cut,1)
        c.lineTo(w-inset,1)
        c.lineTo(w-inset,h-cut)
        c.lineTo(w-inset-cut,h-1)
        c.lineTo(inset,h-1)
        c.lineTo(inset,cut)
        c.closePath()
        const base = c.createLinearGradient(0,0,0,h)
        base.addColorStop(0,ribbon ? "#f2192d46" : "#fc1a2c44")
        base.addColorStop(1,"#fa071322")
        c.fillStyle=base
        c.fill()
        c.strokeStyle=Qt.alpha(accent,ribbon ? 0.32 : 0.55)
        c.stroke()
        for (let i=0;i<2;++i) {
            c.save()
            if (i) { c.translate(w,h); c.rotate(Math.PI) }
            const edge = c.createLinearGradient(0,0,w*0.68,0)
            edge.addColorStop(0,accent)
            edge.addColorStop(1,Qt.alpha(accent,0))
            c.strokeStyle=edge
            c.lineWidth=compact ? 1.5 : 2
            c.beginPath()
            c.moveTo(inset,cut)
            c.lineTo(inset+cut,1)
            c.lineTo(w*0.68,1)
            c.stroke()
            if (ribbon && !compact) {
                // 阶段字标用横向光束和斜切面表现速度，询问期间保持静止。
                const ray = c.createLinearGradient(0,0,inset+20,0)
                ray.addColorStop(0,Qt.alpha(accent,0))
                ray.addColorStop(0.75,accent)
                ray.addColorStop(1,Qt.alpha(accent,0))
                c.fillStyle=ray
                c.fillRect(0,h*0.5-1,inset+20,2)
                c.fillStyle=accent
                c.beginPath()
                c.moveTo(inset-10,h*0.72)
                c.lineTo(inset+3,h*0.28)
                c.lineTo(inset+8,h*0.28)
                c.lineTo(inset-5,h*0.72)
                c.fill()
            }
            c.restore()
        }
    }
}
