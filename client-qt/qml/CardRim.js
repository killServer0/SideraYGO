.pragma library

// 卡宽 80 时的设计尺寸。静态轮廓和动画分层，悬停不重启动画。
function frame(ctx, w, h, offset, color, width, alpha) {
    ctx.globalAlpha = alpha
    ctx.strokeStyle = color
    ctx.lineWidth = width
    ctx.strokeRect(-offset, -offset, w + 2 * offset, h + 2 * offset)
}

function halo(ctx, w, h, offset, color, spread, strength, scale = 1) {
    for (let i = 5; i > 0; --i)
        frame(ctx, w, h, offset, color, (0.7 + spread * i / 5) * scale, strength * (6 - i) / 15)
}

// 40% 白光和金光。悬停叠加在已有提示上时，白线收进卡边。
function hover(ctx, w, h, inset) {
    const edge = 1.1 - inset
    frame(ctx, w, h, edge, "#081225", 3, 0.495)
    halo(ctx, w, h, 1.5 - inset, "#dbeeff", 5.8, 0.224)
    frame(ctx, w, h, edge, "#ebf4fd", 1.31, 0.92)
}

function operable(ctx, w, h, gold) {
    frame(ctx, w, h, 1.65, "#081225", 3.5, 0.516)
    halo(ctx, w, h, 1.9, "#ffad24", 7.2, 0.344)
    frame(ctx, w, h, 1.65, gold, 1.85, 1)
    frame(ctx, w, h, 1.02, "#fff4b0", 0.56, 0.896)
}

// 额外卡组叠放时只让上下沿发光，侧边向卡面中段渐隐。随卡片一起被邻卡遮住。
function extra(ctx, w, h, exposed) {
    const glow = ctx.createLinearGradient(0, -6, 0, 1)
    glow.addColorStop(0, "rgba(255,165,30,0)")
    glow.addColorStop(0.7, "rgba(255,178,36,0.32)")
    glow.addColorStop(1, "rgba(255,213,91,0.62)")
    const side = ctx.createLinearGradient(0, 0, 0, 38)
    side.addColorStop(0, "#ffce50")
    side.addColorStop(1, "rgba(255,172,42,0)")
    const edge = ctx.createLinearGradient(0, 0, w, 0)
    edge.addColorStop(0, "#fff6ba")
    edge.addColorStop(0.3, "#ffcb51")
    edge.addColorStop(0.7, "#ffcb51")
    edge.addColorStop(1, "#fff6ba")
    ctx.save()
    for (let i = 0; i < 2; ++i) {
        ctx.fillStyle = glow
        ctx.fillRect(0, -6, exposed, 6)
        ctx.fillStyle = side
        ctx.fillRect(0, 0, 1.35, 38)
        ctx.fillRect(w - 1.35, 0, 1.35, 38)
        ctx.fillStyle = edge
        ctx.fillRect(0, -1, w, 1.6)
        ctx.translate(0, h)
        ctx.scale(1, -1)
    }
    ctx.restore()
}

function question(ctx, w, h) {
    const d = 1.7
    halo(ctx, w, h, 1.75, "#0ceaca", 7.8, 0.56)
    frame(ctx, w, h, d, "#061626", 2.7, 0.58)
    frame(ctx, w, h, d, "#54eee4", 1.35, 0.87)
    function corners(dx, dy, color, width, opacity) {
        ctx.beginPath()
        for (const x of [-d, w + d]) {
            for (const y of [-d, h + d]) {
                ctx.moveTo(x + (x < 0 ? dx : -dx), y)
                ctx.lineTo(x, y)
                ctx.lineTo(x, y + (y < 0 ? dy : -dy))
            }
        }
        ctx.globalAlpha = opacity
        ctx.lineWidth = width
        ctx.strokeStyle = color
        ctx.stroke()
    }
    corners(12, 24, "#042438", 5, 0.89)
    corners(12, 24, "#4cf9ea", 3.5, 1)
    corners(9, 16, "#e4fff9", 1.3, 0.98)
}

function spread(phase) { return 1.9 + 9.6 * phase }

function waves(ctx, w, h, progress, accent) {
    // 常亮金边独立于波纹。30% 柔光，两波相隔半周期，保留全行程。
    frame(ctx, w, h, 1.2, "#081225", 3.3, 0.581)
    halo(ctx, w, h, 2, "#ffb513", 6.9, 0.252)
    frame(ctx, w, h, 1.32, "#ffdc76", 1.865, 0.979)
    const weight = 0.85
    for (let i = 0; i < 2; ++i) {
        const t = (progress + i * 0.5) % 1
        const d = spread(t)
        const a = Math.min(1, Math.sin(t * Math.PI) * Math.pow(1 - t, 0.68) * 1.78)
        frame(ctx, w, h, d, "#081225", 3.5 * weight, 0.434 * a)
        halo(ctx, w, h, d, "#ffbd24", 5.72, 0.219 * a, weight)
        frame(ctx, w, h, d, "#ffdf59", 2.575 * weight, 0.838 * a)
        frame(ctx, w, h, d, accent, 0.969 * weight, 0.988 * a)
    }
}

// 光尾按四条直边分段渐变。拐角处延续同一进度，避免斜切过卡面。
function trail(ctx, w, h, offset, width, phase, span, accent) {
    halo(ctx, w, h, offset, "#1c74ff", 10, 0.64)
    frame(ctx, w, h, offset, "#09285d", 3.4, 0.88)
    frame(ctx, w, h, offset, "#438fff", 1.75, 0.94)
    ctx.translate(-offset, -offset)
    const W = w + offset * 2, H = h + offset * 2, length = 2 * (W + H)
    const ends = [W, W + H, 2 * W + H, length]
    function point(distance) {
        const d = distance % length
        if (d < W) return [d, 0]
        if (d < W + H) return [W, d - W]
        if (d < 2 * W + H) return [2 * W + H - d, H]
        return [0, length - d]
    }
    function segment(start, end, from, to) {
        const a = point(start), b = point(end)
        ctx.beginPath()
        ctx.moveTo(a[0], a[1])
        ctx.lineTo(b[0], b[1])
        function glow(r, g, blue, thickness, strength, exponent) {
            const gradient = ctx.createLinearGradient(a[0], a[1], b[0], b[1])
            for (let i = 0; i <= 5; ++i) {
                const p = from + (to - from) * i / 5
                gradient.addColorStop(i / 5, Qt.rgba(r / 255, g / 255, blue / 255, strength * Math.pow(p, exponent)))
            }
            ctx.strokeStyle = gradient
            ctx.lineWidth = thickness
            ctx.stroke()
        }
        glow(34, 113, 255, width + 5.8, 0.33, 1.9)
        glow(35, 151, 255, width + 2, 0.8, 1)
        glow(85, 213, 255, width, 0.94, 1.65)
        glow(226, 255, 255, width * 0.48, 1, 3.3)
    }
    function dot(pos, radius, color, alpha) {
        ctx.beginPath()
        ctx.arc(pos[0], pos[1], radius, 0, 2 * Math.PI)
        ctx.fillStyle = color
        ctx.globalAlpha = alpha
        ctx.fill()
    }
    ctx.globalAlpha = 1
    ctx.lineCap = "butt"
    for (let head = 0; head < 2; ++head) {
        const tip = (1 + phase + head * 0.5) * length
        const tail = tip - span * length
        let start = tail
        for (let lap = Math.floor(tail / length); lap <= Math.floor(tip / length); ++lap) {
            for (const corner of ends) {
                const end = Math.min(tip, lap * length + corner)
                if (end <= start) continue
                segment(start, end, (start - tail) / (tip - tail), (end - tail) / (tip - tail))
                start = end
            }
        }
        const pos = point(tip)
        dot(pos, width * 1.42, "#35bdff", 0.26)
        dot(pos, width * 0.98, accent, 0.48)
        dot(pos, width * 0.68, "#f5fbff", 1)
    }
}
