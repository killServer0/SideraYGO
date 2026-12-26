import QtQuick

Item {
    id: mark
    required property int glyph
    required property color tone
    onToneChanged: art.requestPaint()
    onGlyphChanged: art.requestPaint()

    // 同一套线稿用于数量栏和换备标题，固定画布避免随窗口尺寸反复栅格化。
    Canvas {
        id: art
        anchors.centerIn: parent
        width: 92; height: 92
        scale: mark.width / width
        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            ctx.scale(width / 32, height / 32)
            ctx.strokeStyle = mark.tone
            ctx.fillStyle = mark.tone
            ctx.lineWidth = 1.65
            ctx.lineCap = "round"
            ctx.lineJoin = "round"
            function path(points, fill = false) {
                ctx.beginPath()
                ctx.moveTo(points[0], points[1])
                for (let i = 2; i < points.length; i += 2) ctx.lineTo(points[i], points[i+1])
                if (fill) ctx.fill()
                else ctx.stroke()
            }
            function card(x, y, w, h, angle) {
                ctx.save()
                ctx.translate(x, y)
                ctx.rotate(angle)
                ctx.fillStyle = Qt.alpha(mark.tone, 0.13)
                ctx.beginPath()
                ctx.roundedRect(-w/2, -h/2, w, h, 1.6, 1.6)
                ctx.fill()
                ctx.stroke()
                ctx.restore()
            }
            function glint(x, y, r) {
                path([x-r,y, x-1,y-1, x,y-r*1.24, x+1,y-1, x+r,y, x+1,y+1, x,y+r*1.24, x-1,y+1], true)
            }
            switch (mark.glyph) {
            case 0:
                path([4,21, 1.6,9, 8.6,7.4])
                path([8.8,24, 7.5,5.6, 14,5])
                card(20, 16.5, 15, 21, 0.15)
                glint(20, 16.5, 4)
                break
            case 1:
                path([2.5,15.5, 16,8.5, 29.5,15.5, 16,22.5, 2.5,15.5])
                path([3,21, 16,28, 29,21])
                glint(23, 5, 3.7)
                break
            case 2:
                card(15.5, 16, 13, 19, 0)
                path([8,3, 3,3, 3,10, 6,7])
                path([23,29, 28,29, 28,22, 25,25])
                path([12,16, 19,16])
                break
            case 3:
                path([3,12, 3,6, 21,6, 17.8,2.8])
                path([29,20, 29,26, 11,26, 14.2,29.2])
                card(9.5, 17.7, 10.8, 14.8, -0.17)
                card(22.7, 14.4, 10.8, 14.8, 0.17)
                break
            }
        }
    }
}
