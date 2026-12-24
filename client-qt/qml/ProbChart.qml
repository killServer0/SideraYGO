import QtQuick
import ".." as Root

// 轻量折线图：横轴为投入张数，纵轴 0..100%，叠加目标虚线。无外部依赖。
Item {
    id: chart
    property var series: []            // [{label, percent}]
    property real target: -1
    property string axisTitle: "投入数量"
    property string lineLabel: ""
    Canvas {
        id: canvas
        anchors.fill: parent
        antialiasing: true
        onPaint: {
            const ctx = getContext("2d")
            const w = width, h = height
            ctx.reset()
            ctx.clearRect(0, 0, w, h)
            ctx.font = "12px sans-serif"
            const left = 46, right = 18, top = 18, bottom = 34
            const plotW = Math.max(10, w - left - right), plotH = Math.max(10, h - top - bottom)
            const yOf = v => top + plotH * (1 - Math.max(0, Math.min(100, v)) / 100)
            // 网格与 Y 轴刻度
            ctx.lineWidth = 1
            ctx.strokeStyle = "rgba(157,178,207,0.22)"
            ctx.fillStyle = "#9db2cf"
            ctx.textAlign = "right"; ctx.textBaseline = "middle"
            for (let v = 0; v <= 100; v += 25) {
                const y = yOf(v)
                ctx.beginPath(); ctx.moveTo(left, y); ctx.lineTo(left + plotW, y); ctx.stroke()
                ctx.fillText(v + "%", left - 8, y)
            }
            // 目标线
            if (target > 0) {
                const ty = yOf(target)
                ctx.strokeStyle = "#ffbd61"; ctx.setLineDash([6, 4]); ctx.lineWidth = 1.5
                ctx.beginPath(); ctx.moveTo(left, ty); ctx.lineTo(left + plotW, ty); ctx.stroke()
                ctx.setLineDash([])
                ctx.fillStyle = "#ffbd61"; ctx.textAlign = "left"; ctx.textBaseline = "bottom"
                ctx.fillText("目标 " + target + "%", left + 6, ty - 3)
            }
            const n = series.length
            if (n === 0) return
            const xOf = i => left + (n === 1 ? plotW / 2 : plotW * i / (n - 1))
            // 填充区域
            ctx.beginPath()
            ctx.moveTo(xOf(0), yOf(series[0].percent))
            for (let i = 1; i < n; ++i) ctx.lineTo(xOf(i), yOf(series[i].percent))
            ctx.lineTo(xOf(n - 1), yOf(0)); ctx.lineTo(xOf(0), yOf(0)); ctx.closePath()
            ctx.fillStyle = "rgba(157,234,250,0.13)"; ctx.fill()
            // 折线
            ctx.beginPath()
            ctx.moveTo(xOf(0), yOf(series[0].percent))
            for (let i = 1; i < n; ++i) ctx.lineTo(xOf(i), yOf(series[i].percent))
            ctx.strokeStyle = "#9deafa"; ctx.lineWidth = 2.2; ctx.lineJoin = "round"; ctx.stroke()
            // 点与 X 标签
            const step = Math.max(1, Math.ceil(n / Math.max(1, Math.floor(plotW / 44))))
            ctx.fillStyle = "#9deafa"; ctx.strokeStyle = "#9deafa"; ctx.textAlign = "center"; ctx.textBaseline = "top"
            for (let i = 0; i < n; ++i) {
                const x = xOf(i), y = yOf(series[i].percent)
                ctx.beginPath(); ctx.arc(x, y, 3.2, 0, Math.PI * 2); ctx.fill()
                if (i % step === 0 || i === n - 1) {
                    ctx.fillStyle = "#9db2cf"; ctx.fillText(series[i].label, x, top + plotH + 8); ctx.fillStyle = "#9deafa"
                }
            }
            ctx.fillStyle = "#9db2cf"; ctx.textAlign = "center"; ctx.textBaseline = "bottom"
            ctx.fillText(axisTitle, left + plotW / 2, h - 2)
            if (lineLabel) { ctx.textAlign = "left"; ctx.textBaseline = "top"; ctx.fillStyle = "#c3d4ed"; ctx.fillText(lineLabel, left + 6, 2) }
        }
        Connections {
            target: chart
            function onSeriesChanged() { canvas.requestPaint() }
            function onTargetChanged() { canvas.requestPaint() }
            function onWidthChanged() { canvas.requestPaint() }
            function onHeightChanged() { canvas.requestPaint() }
        }
    }
}
