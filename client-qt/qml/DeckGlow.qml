import QtQuick

Canvas {
    required property color tone
    onToneChanged: requestPaint()
    onPaint: {
        if (width <= 0 || height <= 0) return
        const ctx = getContext("2d")
        ctx.reset()
        ctx.scale(width / 100, height / 100)
        const glow = ctx.createRadialGradient(50, 50, 0, 50, 50, 50)
        glow.addColorStop(0, tone)
        glow.addColorStop(0.48, Qt.alpha(tone, 0.46))
        glow.addColorStop(0.82, Qt.alpha(tone, 0.09))
        glow.addColorStop(1, Qt.alpha(tone, 0))
        ctx.fillStyle = glow
        ctx.fillRect(0, 0, 100, 100)
    }
}
