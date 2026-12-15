.pragma library

// 对局宣言的选项可能只有部分属性，始终按属性位取色和字形。
const palette = {
    1:  { rim: "#f5ae7e", base: "#352020", ink: "#ffd1ac" },
    2:  { rim: "#68b7ff", base: "#091e3c", ink: "#a9e2ff" },
    4:  { rim: "#ff7567", base: "#3c1321", ink: "#ffb6ac" },
    8:  { rim: "#4edf9f", base: "#062b25", ink: "#97fcd5" },
    16: { rim: "#fce671", base: "#39300c", ink: "#fff6ac" },
    32: { rim: "#c989ff", base: "#27143c", ink: "#e4c2ff" },
    64: { rim: "#ffbd54", base: "#412310", ink: "#ffda8a" }
}

function paint(c, attribute, size) {
    c.reset()
    const colors = palette[attribute]
    if (!colors || size <= 0) return
    c.scale(size / 100, size / 100)
    function disc(radius, color) {
        c.beginPath()
        c.arc(50, 50, radius, 0, 2 * Math.PI)
        c.fillStyle = color
        c.fill()
    }
    // 100 格画布包含圆外留白，选中圈单独绘制。闇的横画密，留稍大的字面。
    disc(41.17, colors.rim)
    disc(38.37, colors.base)
    const scale = attribute === 32 ? 0.7654 : 0.78875
    c.translate(50, 50)
    c.scale(scale, scale)
    c.translate(-50, -50)
    c.strokeStyle = colors.ink
    c.fillStyle = colors.ink
    c.lineCap = "round"
    c.lineJoin = "round"
    glyph(c, attribute)
}

function glyph(c, attribute) {
    function line(points, weight = 6) {
        c.lineWidth = weight
        c.beginPath()
        c.moveTo(points[0], points[1])
        for (let i = 2; i < points.length; i += 2) c.lineTo(points[i], points[i+1])
        c.stroke()
    }
    function curve(x, y, x1, y1, x2, y2, endX, endY, weight = 6) {
        c.lineWidth = weight
        c.beginPath()
        c.moveTo(x, y)
        c.bezierCurveTo(x1, y1, x2, y2, endX, endY)
        c.stroke()
    }
    function dot(x, y, r) {
        c.beginPath()
        c.moveTo(x, y-r)
        c.lineTo(x+0.81*r, y)
        c.lineTo(x, y+r)
        c.lineTo(x-0.81*r, y)
        c.closePath()
        c.fill()
    }
    switch (attribute) {
    case 1: // 地
        line([29,30,29,62])
        line([21,42,36,42])
        line([20.5,66,36,59])
        line([37,47,73,33,73,52,69,55])
        line([45,31,45,66,50,71,72,71,77,64])
        line([59,23,59,59])
        break
    case 2: // 水
        line([50,23,50,69])
        curve(50,69,50,75,48,75,40,73)
        line([23,40,38,40])
        curve(38,40,35,54,28,62,20,66)
        curve(51,33,56,48,64,60,78,67)
        line([74,33,60,46])
        break
    case 4: // 炎
        curve(50,23,50,36,43,40,29,46)
        curve(50,30,53,38,61,42,71,46)
        line([32,27,37,34])
        line([69,27,63,34])
        curve(50,46,50,62,42,69,26,74)
        curve(50,52,53,63,60,69,74,74)
        line([29,54,35,60])
        line([71,54,65,60])
        break
    case 8: // 風
        curve(27,25.5,27,50,28,62,21,72,5.4)
        line([27,25.5,70.5,25.5],5.4)
        curve(70.5,25.5,70.5,52,70,65,76,71,5.4)
        line([76,71,80,64],4.45)
        line([37,37.5,60,34],4.2)
        line([36.5,46,61,46,61,57,36.5,57,36.5,46],4.45)
        line([49,36.5,49,69],4.45)
        line([33.5,71,62,68],4.45)
        line([59,63.5,65,73],4.45)
        break
    case 16: // 光
        line([50,21,50,47])
        line([29,29,36,38])
        line([71,29,64,38])
        line([22,48,78,48])
        curve(43,49,42,63,37,69,26,74)
        line([57,50,57,68,61,72,72,72,76,65])
        break
    case 32: // 闇
        line([23,77,23,23,42,23,42,39.5,23,39.5],5)
        line([23,31.25,42,31.25],4.25)
        line([77,39.5,58,39.5,58,23,77,23,77,77,72,77],5)
        line([58,31.25,77,31.25],4.25)
        dot(50,36.5,4.6)
        line([35,43.75,65,43.75],4.6)
        line([41,44,43,52],4.6)
        line([59,44,57,52],4.6)
        line([32,52,68,52],4.6)
        line([36,60.4,64,60.4,64,77,36,77,36,60.4],4.6)
        line([36,68.75,64,68.75],4.4)
        break
    case 64: // 神
        dot(31,26,5.3)
        line([21,36,39,36,22,56],5.45)
        line([31,47,31,72],5.45)
        line([32,47,39,54],5.45)
        line([46,34,75,34,75,62,46,62,46,34],5.45)
        line([46,48,75,48],5.45)
        line([60,23,60,76])
        break
    }
}
