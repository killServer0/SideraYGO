import QtQuick
import QtQuick.Effects

Item {
    id: root
    required property var params
    required property real phase
    required property bool hardware
    readonly property color tint: params.tint

    // 沿矩形周长采样，正弦扰动沿法线移动，首尾相位保持连续。
    function point(t, offset) {
        let d = ((t % 1 + 1) % 1) * 2 * (width + height)
        if (d < width) return [d, -offset]
        d -= width
        if (d < height) return [width + offset, d]
        d -= height
        if (d < width) return [width - d, height + offset]
        return [-offset, height - (d - width)]
    }

    Canvas {
        id: ink
        anchors.fill: parent
        anchors.margins: -32
        antialiasing: true
        Connections {
            target: root
            function onPhaseChanged() { ink.requestPaint() }
            function onParamsChanged() { ink.requestPaint() }
        }
        onPaint: {
            const c = getContext("2d"), p = root.params, tint = root.tint
            c.reset()
            c.translate(32, 32)
            c.lineCap = "round"
            function stroke(a, b, size, alpha, color) {
                c.strokeStyle = Qt.rgba(color.r, color.g, color.b, Math.min(1, alpha))
                c.lineWidth = size
                c.beginPath()
                c.moveTo(a[0], a[1])
                c.lineTo(b[0], b[1])
                c.stroke()
            }
            for (let h = 0; h < 2; ++h) {
                const head = root.phase + h / 2
                let prev
                const path = []
                for (let i = 0; i <= 96; ++i) {
                    const f = i / 96, t = head - p.tail / 100 * (1 - f)
                    const wobble = p.wave * Math.sin(32 * Math.PI * t + 12 * Math.PI * root.phase) * (1 - f)
                    const next = root.point(t, 4 + wobble)
                    path.push(next)
                    if (i && !root.hardware && p.halo) {
                        for (let j = 1; j <= 4; ++j)
                            stroke(prev, next, p.core + p.halo * j / 2, f * f * p.power / 100 * .075 / (j * j), tint)
                    }
                    prev = next
                }
                for (let i = 1; i < path.length; ++i) {
                    const f = i / 96, next = path[i]
                    prev = path[i-1]
                    const a = f * f * p.power / 100
                    stroke(prev, next, p.core + 2, a * .65, tint)
                    stroke(prev, next, p.core, a, tint)
                    stroke(prev, next, p.core * .45, a * f, Qt.color("white"))
                }
                for (let n = 0; n < p.dust; ++n) {
                    const age = (root.phase * 5 + n * .618) % 1
                    const pos = root.point(head - age * .2, 4 + age * (8 + 16 * Math.sin(n * 34)))
                    c.fillStyle = Qt.rgba(tint.r, tint.g, tint.b, 1 - age)
                    c.beginPath()
                    c.arc(pos[0], pos[1], 1.8 - age, 0, 2 * Math.PI)
                    c.fill()
                }
            }
        }
    }
    Loader {
        anchors.fill: ink
        active: root.hardware && root.params.halo > 0
        sourceComponent: MultiEffect {
            source: ink
            autoPaddingEnabled: false
            blurEnabled: true
            blurMax: 24
            blur: root.params.halo / 24
            brightness: .25
        }
        z: -1
    }
}
