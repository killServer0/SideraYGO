.pragma library

// 按 YGOMobile 的 EMOTICON_KEYS 排列，中文名对应实际图案。
function face(code, name) {
    return {code, name, source: "art/emotes/" + code + ".png"}
}

var all = [
    face("laugh", "大笑"), face("ridiculous", "滑稽"), face("stick_tongue", "吐舌"), face("reluctant", "勉强"),
    face("sweat", "流汗"), face("confused", "疑问"), face("surprised", "惊讶"), face("bawl", "大哭"),
    face("angry", "生气"), face("rage", "坏笑"), face("sneaky", "发怒"), face("obedient", "喷水"),
    face("good", "点赞"), face("cool", "酷"), face("despise", "鄙视"), face("shy", "害羞")
]

// 混排时只有已识别的表情可以生成本地图片标签。
function format(text) {
    const plain = {body:text, label:text, styled:false}
    if (!text.includes("&")) return plain
    let body = "", label = "", styled = false
    for (let i = 0; i < text.length;) {
        const ch = text[i]
        const match = ch === "&" && all.find(e => text.startsWith("&" + e.code, i))
        if (match) {
            const size = text.length === match.code.length + 1 ? 44 : 24
            body += '<img src="' + match.source + '" width="' + size + '" height="' + size + '" align="middle"/>'
            label += "[" + match.name + "]"
            styled = true
            i += match.code.length + 1
        } else {
            body += ch === "&" ? "&amp;" : ch === "<" ? "&lt;" : ch === ">" ? "&gt;" : ch === "\n" ? "<br>" : ch
            label += ch
            ++i
        }
    }
    return styled ? {body, label, styled} : plain
}
