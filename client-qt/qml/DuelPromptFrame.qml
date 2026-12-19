import QtQuick

// 场上时点询问按实际文字宽度预留两翼，悬停时只改变底色透明度。
Canvas {
    property color accent: "#8edfff"
    required property real fadeWidth
    enabled: false
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onAccentChanged: requestPaint()
    onFadeWidthChanged: requestPaint()
    onPaint: {
        if (width < 2 || height < 2) return
        const c = getContext("2d")
        c.reset()
        const w = width, h = height
        // 渐隐区在文字外侧，长卡名的两端也有足够的底色。
        const stop = Math.min(0.5, fadeWidth / w)
        function band(y, thickness, color, edgeAlpha, centerAlpha) {
            const g = c.createLinearGradient(0,0,w,0)
            g.addColorStop(0,Qt.alpha(color,0))
            g.addColorStop(stop,Qt.alpha(color,edgeAlpha))
            g.addColorStop(0.5,Qt.alpha(color,centerAlpha))
            g.addColorStop(1-stop,Qt.alpha(color,edgeAlpha))
            g.addColorStop(1,Qt.alpha(color,0))
            c.fillStyle = g
            c.fillRect(0,y,w,thickness)
        }
        band(0,h,"#081427",0.88,0.97)
        const sheen = c.createLinearGradient(0,0,0,h)
        sheen.addColorStop(0,"#304f79a8")
        sheen.addColorStop(0.7,"#004f79a8")
        c.globalCompositeOperation = "source-atop"
        c.fillStyle = sheen
        c.fillRect(0,0,w,h)
        c.globalCompositeOperation = "source-over"
        band(0,1.5,accent,0.22,0.92)
        band(h-1,1,accent,0.10,0.52)
    }
}
