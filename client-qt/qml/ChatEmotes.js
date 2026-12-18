.pragma library

// 对应 YGOMobile 的 EMOTICON_KEYS。图案仅由本地路径生成，收发时只传 &编码。
function face(code, name, features, top = "#fff394", bottom = "#ffad42") {
    const svg = '<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 64 64">'
        + '<defs><linearGradient id="sun" x2="0" y2="1"><stop stop-color="' + top
        + '"/><stop offset="1" stop-color="' + bottom + '"/></linearGradient></defs>'
        + '<circle cx="32" cy="33" r="28" fill="#c76a38"/>'
        + '<circle cx="32" cy="31" r="28" fill="url(#sun)"/>'
        + '<path d="M14 17Q21 8 32 8" fill="none" stroke="#fff" stroke-opacity=".6" stroke-width="3" stroke-linecap="round"/>'
        + '<g stroke="#482636" stroke-width="3.6" stroke-linecap="round" stroke-linejoin="round" fill="none">'
        + features + '</g></svg>'
    return {code, name, source:"data:image/svg+xml;base64," + Qt.btoa(svg)}
}

const eyes = '<path d="M21 24v5m22-5v5" stroke-width="6"/>'
const happy = '<path d="M14 28q6-11 12 0m12 0q6-11 12 0"/>'
const smile = '<path d="M19 38q13 16 26 0"/>'
const laugh = '<path d="M16 35h32q-3 17-16 17T16 35" fill="#542639"/>'
    + '<path d="M22 46q10-6 20 0-10 11-20 0" fill="#ff8191" stroke="none"/>'
const blush = '<path d="M12 35h7m26 0h7" stroke-width="6" stroke="#ff8070"/>'
const frown = '<path d="M22 44q10-9 20 0"/>'
const brows = '<path d="M13 19l13 5m25-5-13 5"/>'
const sparkle = '<path d="M52 3l3 9 8 3-8 3-3 9-3-9-8-3 8-3z" fill="#fff" stroke="#ffcf64" stroke-width="1"/>'
var all = [
    face("laugh","大笑", happy + laugh),
    face("ridiculous","滑稽", blush + '<path d="M12 28q6-9 15-3m10 0q8-6 15 3M14 38q19 23 36-3"/><path d="M17 26h.1m24-1h.1" stroke-width="7"/>'),
    face("stick_tongue","吐舌", '<path d="M15 21l10 5-10 5m28-8v6M17 36q15 9 30 0"/><path d="M26 40v5q1 16 13 7 3-3 2-13z" fill="#ff7788" stroke-width="2.4"/>'),
    face("reluctant","勉强", '<path d="M14 24l11-4m14 0 11 4M20 27v3m24-3v3"/><rect x="18" y="37" width="28" height="9" rx="4" fill="#fff" stroke-width="3"/>'),
    face("sweat","流汗", eyes + frown + '<path d="M52 7q-14 20 0 21 14-1 0-21" fill="#7dddff" stroke="#e3faff" stroke-width="2"/>'),
    face("confused","疑问", '<path d="M15 24l10-4m-5 9v2m19-5v2M25 43l11-3"/><path d="M45 12c0-12 20-9 13 1-3 4-7 3-7 9m0 6v.4" stroke="#a564ee" stroke-width="5"/>'),
    face("surprised","惊讶", eyes + '<path d="M15 17l8-3m18 0 8 3"/><ellipse cx="32" cy="43" rx="7" ry="9" fill="#482636"/>'),
    face("bawl","大哭", '<path d="M17 28v24m30-24v24" stroke="#5dcafb" stroke-width="9"/>' + happy + '<path d="M23 46q9-25 18 0z" fill="#482636"/>'),
    face("angry","生气", brows + eyes + frown, "#ff996a", "#ffce53"),
    face("rage","发怒", brows + eyes + '<path d="M20 46q12-21 24 0z" fill="#fff"/><path d="M43 6v6h-6m21 0h-6V6m0 18v-6h6" stroke="#fff"/>', "#ff5362", "#ff9a49"),
    face("sneaky","坏笑", brows + eyes + '<path d="M23 44q16 5 23-9"/>', "#c8a3ff","#9978ec"),
    face("obedient","喷水", happy + '<path d="M28 37q7-4 9 2t-8 4"/><path d="M34 41l23 1-8 5 13 10-18-5 2 10z" stroke="#e1fcff" stroke-width="2" fill="#5bd1ff"/>'),
    face("good","点赞", happy + smile + '<path d="M40 46q6-4 9-15 7-1 5 11h6q4 1-1 14-2 5-19 2z" fill="#ffe487" stroke-width="2.6"/>'),
    face("cool","酷", '<path d="M9 22h46l-3 10q-10 6-16-1l-4-7-4 7q-6 7-16 1z" fill="#292842"/><path d="M15 29l4-4m21 4 4-4" stroke="white" stroke-width="2"/><path d="M25 43q10 5 18-3"/>' + sparkle),
    face("despise","鄙视", '<path d="M12 24h15m10 0h15M22 25v4m25-4v4M24 43l15-4"/>'),
    face("shy","害羞", blush + '<path d="M15 26q5 7 10 0m14 0q5 7 10 0M26 40q6 7 12 0"/>', "#ffda8b", "#ff9779")
]

// 普通文本保持 PlainText。混排时仅允许本地生成的图片标签。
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
