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
        const w = width / 2, h = height / 2
        c.translate(w,h)
        if (ribbon) {
            const shade = c.createLinearGradient(-w,0,w,0)
            shade.addColorStop(0,"#00051124")
            shade.addColorStop(0.27,"#ee051124")
            shade.addColorStop(0.5,"#fc0b1931")
            shade.addColorStop(0.73,"#ee051124")
            shade.addColorStop(1,"#00051124")
            c.fillStyle = shade
            c.fillRect(-w,-h,width,height)
        } else {
            c.beginPath()
            c.roundedRect(0.5-w,0.5-h,width-1,height-1,15,15)
            const base = c.createLinearGradient(0,-h,0,h)
            base.addColorStop(0,"#fb1c3252")
            base.addColorStop(0.55,"#fc0f203b")
            base.addColorStop(1,"#fa091529")
            c.fillStyle = base
            c.fill()
            c.strokeStyle = Qt.alpha(accent,0.46)
            c.stroke()
            c.clip()
        }
        // 上沿一道弧光，星尘留在边缘，避开正文和卡片。
        c.save()
        c.translate(0,-h)
        c.scale(w,Math.min(112,h*1.6))
        const halo = c.createRadialGradient(0,0,0,0,0,1)
        halo.addColorStop(0,Qt.alpha(accent,compact ? 0.14 : 0.24))
        halo.addColorStop(1,Qt.alpha(accent,0))
        c.fillStyle = halo
        c.fillRect(-1,0,2,1)
        c.restore()
        const reach = ribbon ? Math.max(0,w-(compact ? 34 : 58)) : w*0.72
        for (const sign of [-1,1]) {
            c.save()
            c.scale(sign,1)
            const beam = c.createLinearGradient(0,0,w,0)
            beam.addColorStop(0,Qt.alpha(accent,0.8))
            beam.addColorStop(reach/w,accent)
            beam.addColorStop(1,Qt.alpha(accent,0))
            c.strokeStyle = beam
            for (const edge of [-1,1]) {
                c.save()
                c.scale(1,edge)
                c.beginPath()
                c.moveTo(0,h-1)
                c.lineTo(reach*0.68,h-1)
                c.quadraticCurveTo(reach,h-1,w,ribbon ? h*0.38 : h-13)
                c.globalAlpha = edge>0 ? 0.55 : 0.94
                c.stroke()
                c.restore()
            }
            const y = ribbon ? 0 : -h+6
            const x = ribbon ? reach+4 : reach
            c.translate(x,y)
            const r = !ribbon ? 4 : compact ? 5 : 8
            const shine = c.createRadialGradient(0,0,0,0,0,r*2.6)
            shine.addColorStop(0,Qt.alpha(accent,0.72))
            shine.addColorStop(0.42,Qt.alpha(accent,0.23))
            shine.addColorStop(1,Qt.alpha(accent,0))
            c.fillStyle = shine
            c.fillRect(-3*r,-3*r,6*r,6*r)
            c.fillStyle = accent
            c.beginPath()
            c.moveTo(-r*1.7,0)
            c.quadraticCurveTo(-1,-1,0,-r)
            c.quadraticCurveTo(1,-1,r*1.7,0)
            c.quadraticCurveTo(1,1,0,r)
            c.quadraticCurveTo(-1,1,-r*1.7,0)
            c.fill()
            c.fillStyle = "#ffffff"
            c.fillRect(-1,-1,2,2)
            if (ribbon && !compact) {
                c.rotate(-0.28)
                c.beginPath()
                c.ellipse(-15,-4,30,8)
                c.strokeStyle = Qt.alpha(accent,0.75)
                c.stroke()
            }
            for (let i=0; i<(compact ? 9 : 25); ++i) {
                const dx = (w-x-2)*((i*17+3)%29)/29
                const dy = ((i*13)%23-11)*(ribbon ? h/17 : 0.45)
                c.globalAlpha = 0.28+(i%5)*0.13
                const size = i%4===0 ? 1.7 : 1
                c.fillRect(dx,dy,size,size)
            }
            c.restore()
        }
    }
}
