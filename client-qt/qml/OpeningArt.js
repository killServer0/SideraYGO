.pragma library

// 卡面和碰拳共用同一套剪影。每种配色只生成固定的 SVG，动画只操作 Qt Quick 图层。
const shapes = [
    { outline: "M23 49Q18 49 17 55L17 65C17 80 28 92 46 93L57 93Q78 93 82 74L85 61Q86 51 76 52Q74 42 64 44L78 15C82 5 69 0 64 10L48 42L33 10C28 1 15 6 19 16L33 49Z",
      folds: "M26 48L31 49L51 55Q62 60 54 68Q51 71 45 69L34 66 M64 44Q59 43 56 55 M76 52L72 68Q69 78 57 71 M72 68Q79 74 85 70" },
    { outline: "M12 53L12 36C12 25 24 22 30 28C30 16 42 13 49 20C54 11 68 13 69 25C77 19 87 24 87 34V59Q87 88 57 91H43Q12 89 12 60Z",
      folds: "M12 51Q14 48 18 48H48C62 48 62 65 48 65H32 M30 28V47 M49 20V48 M69 25V50Q69 61 86 57 M69 51Q68 56 59 57" },
    { outline: "M27 77L7 52C1 44 10 39 16 44L31 56L22 20C20 10 33 8 35 17L43 42L41 12C40 2 54 1 55 11L57 40L62 14C64 5 76 7 75 16L72 45L81 26C85 18 96 23 93 31L83 66Q76 92 56 93Q38 94 27 77Z",
      folds: "M31 56Q48 61 49 77" }
]

function svg(viewBox, content) {
    return "data:image/svg+xml;utf8," + encodeURIComponent(
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="' + viewBox + '">' + content + '</svg>')
}

function hand(index, fill, line) {
    const shape = shapes[index]
    return '<path d="' + shape.outline + '" fill="' + fill + '"/>' +
           '<path d="' + shape.folds + '" stroke="' + line + '" fill="none" stroke-width="4.4" stroke-linecap="round" stroke-linejoin="round"/>'
}

function gesture(move, color) {
    return move ? svg("0 0 100 100", hand(move - 1, color, "#11273f")) : ""
}

function card(index, lit) {
    const rose = lit && index === 4
    const edge = !lit ? "#85acca" : rose ? "#ffb5ca" : "#89edff"
    const stops = !lit ? ["#32506b", "#213954", "#112438"]
                       : rose ? ["#764357", "#532c48", "#352339"] : ["#366e86", "#154261", "#102e48"]
    const symbol = index < 3 ? '<g transform="translate(47.5 67.5) scale(1.25)">' +
        hand(index, "url(#silk)", lit ? "#184562" : "#203d5a") + '</g>' : ""
    return svg("0 0 220 316", `
        <defs>
            <linearGradient id="b" x1="0" y1="0" x2="0" y2="1">
                <stop offset="0" stop-color="${stops[0]}"/>
                <stop offset="0.5" stop-color="${stops[1]}"/>
                <stop offset="1" stop-color="${stops[2]}"/>
            </linearGradient>
            <linearGradient id="silk" x1="0" y1="0" x2="0" y2="1">
                <stop offset="0" stop-color="#ffffff"/>
                <stop offset="1" stop-color="${lit ? "#a4efff" : "#c1deed"}"/>
            </linearGradient>
        </defs>
        <rect x="1.8" y="1.8" width="216.4" height="312.4" rx="16" fill="url(#b)"
              opacity="${lit ? 0.95 : 0.88}" stroke="${edge}" stroke-width="${lit ? 3.1 : 1.5}"/>
        <path opacity="0.075" d="M4 111V16Q4 4 16 4H204Q215 4 216 16V36Z" fill="#fff"/>
        <path opacity="0.03" d="M4 119L216 44V75L4 150Z" fill="#fff"/>
        ${symbol}
        <rect x="${lit ? 62 : 95}" y="291" width="${lit ? 96 : 30}" height="${lit ? 4 : 3}" rx="2" fill="${edge}"/>
        <path opacity="0.75" d="M17 49V28Q17 17 28 17H64 M203 267V288Q203 299 192 299H156"
              fill="none" stroke="${edge}" stroke-width="1.7" stroke-linecap="round"/>`)
}
