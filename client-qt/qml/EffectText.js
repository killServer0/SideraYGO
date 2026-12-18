// 只分析可静态确认的注册和处理函数。脚本来自资源包，始终作为文本读取。
function registrations(source, code, summon = false) {
    const variables = Object.create(null), operations = Object.create(null), result = []
    const lines = source.replace(/(?:--)?\[(=*)\[[\s\S]*?\]\1\]|--[^\n]*|"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'/g, " ").split("\n")
    let fn = ""
    for (let raw of lines) {
        const line = raw.trim()
        let m = /^(?:local\s+)?function\s+([\w.]+)/.exec(line)
        if (m) {
            fn = m[1]
            operations[fn] = ""
            for (let name in variables) delete variables[name]
        }
        if (fn) operations[fn] += "\n" + line
        m = /^(?:local\s+)?(\w+)\s*=\s*(?:Effect\.CreateEffect|(\w+):Clone)\s*\(/.exec(line)
        if (m) {
            variables[m[1]] = Object.assign({}, m[2] ? variables[m[2]] : {})
            continue
        }
        m = /^(\w+):Set(Description|Type|Category|Range|Operation|Code|Cost|Target|CountLimit|Property)\((.*)\)\s*;?$/.exec(line)
        if (m && variables[m[1]]) {
            variables[m[1]][m[2]] = m[3].trim()
            continue
        }
        m = /^(?:\w+:|Duel\.)RegisterEffect\(\s*(\w+)\s*[,)]/.exec(line)
        if (!m || !variables[m[1]]) continue
        const e = Object.assign({}, variables[m[1]])
        if (summon ? e.Code !== "EFFECT_SPSUMMON_PROC"
                   : !/\bEFFECT_TYPE_(ACTIVATE|IGNITION|QUICK_[OF]|TRIGGER_[OF]|FLIP)\b/.test(e.Type)) continue
        const expr = e.Description || "0"
        const id = /^(?:aux|Auxiliary)\.Stringid\(\s*(id|\d+)\s*,\s*(\d+)\s*\)$/.exec(expr)
        e.id = id && Number(id[2]) < 16
            ? (id[1] === "id" ? code : Number(id[1])) * 16 + Number(id[2])
            : /^\d+$/.test(expr) ? Number(expr) : -1
        result.push(e)
    }
    for (let effect of result) {
        effect.body = operations[effect.Operation] || ""
        effect.target = operations[effect.Target] || ""
        effect.cost = (operations[effect.Cost] || "") + " " + effect.target
    }
    return result
}

const effectNumber = /^(\s*[①-⑳]\s*)[：:]/

// 偏移使用 Qt 文本编辑器的 UTF-16 坐标，换行统一为 LF。
function segments(text) {
    const parts = []
    let start = 0, zone = "", parent = null
    for (let line of text.split("\n")) {
        const end = start + line.length
        if (/^(?:←\d+\s*)?【灵摆(?:效果)?】/.test(line)) {
            zone = "pendulum"
            parent = null
        } else if (/^【怪兽(?:效果|描述)】/.test(line)) {
            zone = "monster"
            parent = null
        } else if (effectNumber.test(line)) {
            parent = {start, end, zone, text:line, grants:/(得到|获得).*以下效果/.test(line)}
            parts.push(parent)
        } else if (parent && parent.grants && /^\s*●/.test(line)) {
            parts.push({start, end, zone, text:line})
        } else if (parent) {
            const last = parts[parts.length - 1]
            last.end = end
            last.text += "\n" + line
        }
        start = end + 1
    }
    return parts
}

// 类别、实际调用与提示里的同一动作只计一次。代价不作为效果处理。
const actions = [
    ["DESTROY", "Destroy", /破坏/], ["SPECIAL_SUMMON", "SpecialSummon", /特殊召唤/],
    ["NEGATE", "NegateActivation", /发动无效/], ["DISABLE", "NegateEffect", /无效/],
    ["TOGRAVE", "SendtoGrave", /送去墓地/], ["TOHAND", "SendtoHand", /加入手卡|回到.*手卡/],
    ["TODECK", "SendtoDeck", /回到.*卡组|返回.*卡组/], ["REMOVE", "Remove", /除外/],
    ["DRAW", "Draw", /抽(?:卡|\d+张|滤)/], ["EQUIP", "Equip", /装备/],
    ["DAMAGE", "Damage", /伤害/], ["RECOVER", "Recover", /回复/],
    ["CONTROL", "GetControl", /控制权/], ["ATKCHANGE", "", /攻击力|攻守/],
    ["TOKEN", "CreateToken", /衍生物/], ["COUNTER", "", /指示物/],
    ["XYZ", "XyzSummon", /超量召唤/], ["SYNCHRO", "SynchroSummon", /同调召唤/],
    ["HANDES", "DiscardHand", /丢弃/], ["SSET", "SSet", /盖放/],
    ["FUSION_SUMMON", "", /融合召唤/]
]
const events = {
    EVENT_BE_MATERIAL: /素材/,
    EVENT_SPSUMMON_SUCCESS: /(?:特殊|融合|同调|超量|连接|灵摆|仪式)召唤/,
    EVENT_SUMMON_SUCCESS: /召唤/, EVENT_CHAINING: /发动时|发动的场合/,
    EVENT_DESTROYED: /被.*破坏/, EVENT_TO_GRAVE: /送去墓地|丢弃去墓地/, EVENT_REMOVE: /除外/,
    EVENT_DRAW: /抽卡|抽\d+张/,
    EVENT_LEAVE_FIELD: /从场上离开/, EVENT_ATTACK_ANNOUNCE: /攻击宣言/,
    PHASE_END: /结束阶段/, PHASE_BATTLE: /战斗阶段/, PHASE_STANDBY: /准备阶段/
}

function score(e, part, hint) {
    if ((part.zone === "monster" && e.Range === "LOCATION_PZONE")
        || (part.zone === "pendulum" && e.Range === "LOCATION_MZONE")) return 0
    const trigger = /(?:才能|也能|可以|必须|，|：|时|场合|阶段|对象|1个)发动[。（，]|发动这个效果/.exec(part.text)
    // 通常魔法等的卡片发动可直接写处理内容，没有「才能发动」。
    if (!trigger && (e.Type !== "EFFECT_TYPE_ACTIVATE" || !e.Operation || !/^①[：:]/.test(part.text))) return 0
    const before = trigger ? part.text.slice(0, trigger.index + trigger[0].length) : ""
    const after = part.text.slice(before.length)
    if ((e.Type.indexOf("IGNITION") >= 0 || e.Code === "EVENT_FREE_CHAIN")
        && /发动时|发动的场合|被破坏的场合|准备阶段|结束阶段/.test(before)) return 0
    let points = 0
    for (let event of (e.Code || "").split(/\W+/)) {
        if (Object.prototype.hasOwnProperty.call(events, event)) {
            const condition = event === "EVENT_SUMMON_SUCCESS"
                ? before.replace(/(?:特殊|融合|同调|超量|连接|反转|灵摆|仪式)召唤/g, "") : before
            if (!events[event].test(condition)) return 0
            points += 3
        }
    }
    const categories = (e.Category || "").split(/\W+/)
    for (let rule of actions) {
        if (!rule[2].test(after)) continue
        if (rule[1] && e.body.indexOf("Duel." + rule[1] + "(") >= 0) points += 4
        else if (categories.indexOf("CATEGORY_" + rule[0]) >= 0) points += 3
        else if (hint && rule[2].test(hint)) points += 1
    }
    if (e.Range === "LOCATION_GRAVE" && /墓地的这张卡|这张卡在墓地/.test(before)) points += 2
    if (e.Range === "LOCATION_HAND" && /手卡的这张卡|这张卡从手卡|这张卡在手卡/.test(before)) points += 2
    if (/EFFECT_CHANGE_ATTRIBUTE/.test(e.body) && /属性/.test(after)) points += 3
    if (/EFFECT_UPDATE_ATTACK/.test(e.body) && /攻击力|攻守/.test(after)) points += 3
    if (/EFFECT_UPDATE_LEVEL/.test(e.body) && /等级/.test(after)) points += 3
    if (/EFFECT_TO_GRAVE_REDIRECT/.test(e.body) && /墓地.*除外/.test(after)) points += 3
    if (/:AddCounter\(/.test(e.body) && /指示物/.test(after)) points += 3
    if (/:GetOperation\(/.test(e.body) && /变成.*效果/.test(after)) points += 3
    if (/Duel\.PayLPCost\(/.test(e.cost) && /支付.*基本分/.test(before)) points += 2
    return points
}

// 从发动时的完整候选表还原原文顺序。实际提示可能只包含当时能选的几项。
function choiceIndex(target, code, selected, count) {
    // 先折叠 Stringid 调用，再严格检查每项，跳过含动态参数的表。
    const strings = /(?:aux|Auxiliary)\.Stringid\s*\(\s*(id|\d+)\s*,\s*(\d+)\s*\)/g
    const source = target.replace(strings, (_, card, slot) =>
        (card === "id" || Number(card) === code) && Number(slot) < 16 ? "@" + slot : "?")
    const calls = /((?:aux|Auxiliary)\.SelectFromOptions|Duel\.SelectOption)\s*\(\s*tp\s*,\s*([^()]*)\)/g
    let call, index = -1
    while ((call = calls.exec(source))) {
        const direct = call[1] === "Duel.SelectOption"
        const list = call[2].trim()
        if (!direct && !(list.startsWith("{") && list.endsWith("}"))) return -1
        const rows = direct ? list.split(",") : list.slice(1, -1).split(/\}\s*,\s*\{/)
        if (rows.length < count) continue
        if (rows.length !== count || index !== -1) return -1
        const ids = []
        const pattern = direct ? /^@(\d+)$/ : /^[^,{}]+,\s*@(\d+)(?:\s*,\s*\d+)?$/
        for (let row of rows) {
            const m = pattern.exec(row.trim())
            if (!m) return -1
            const id = code * 16 + Number(m[1])
            if (ids.indexOf(id) !== -1) return -1
            ids.push(id)
        }
        index = ids.indexOf(selected)
        if (index < 0) return -1
    }
    return index
}

function isChoice(part) {
    return /选择(?:其中)?1个发动/.test(part.text.split("\n")[0]) && /\n\s*●/.test(part.text)
}

function selectedBranch(part, matches, code, selected) {
    if (!selected || Math.floor(selected / 16) !== code) return null
    const branches = part.text.split(/\n(?=[ \t]*●)/)
    let index = -1
    for (let e of matches) {
        const current = choiceIndex(e.target, code, selected, branches.length - 1)
        if (current < 0 || (index !== -1 && index !== current)) return null
        index = current
    }
    const start = part.start + branches.slice(0, index + 1).join("\n").length + 1
    const text = branches[index + 1]
    return {start, end:start + text.length, text, zone:part.zone}
}

// 只认单一发动注册与独占一行的旧卡文，材料说明和召唤条件不随之变暗。
function legacyPart(text, effects) {
    if (effects.length !== 1 || !/^1(?:\s*,|$)/.test(effects[0].CountLimit || "")) return null
    const lines = text.split("\n")
    const line = lines.pop()
    if (!/^1回合1次[，、]/.test(line) || !/才能发动/.test(line)
        || /此外，|另外，|●|①/.test(line) || lines.some(s => !/[＋×]/.test(s) || /。|发动/.test(s))) return null
    return {start:text.length-line.length, end:text.length, text:line}
}

// 脚本匹配保留原始行首位置，排版只隐藏完整的灵摆分区标题。
function paragraphs(text, pendulum) {
    const rows = []
    let source = 0, section = 0, sawNumber = false, split = false
    for (const line of text.split("\n")) {
        const start = source
        source += line.length + 1
        if (pendulum && /^\s*(?:←\d+\s*)?【灵摆(?:效果)?】(?:\s*\d+→)?\s*$/.test(line)) {
            section = rows.length
            sawNumber = false
            continue
        }
        if (pendulum && /^\s*【怪兽(?:效果|描述)】\s*$/.test(line)) {
            split = rows.slice(section).some(row => row.line.trim())
            section = rows.length
            sawNumber = false
            continue
        }
        const numbered = effectNumber.test(line)
        if (numbered && !sawNumber) {
            // 只在同一区段确有编号时区分前置说明，旧版无编号效果照常显示。
            for (let i = section; i < rows.length; ++i) rows[i].intro = true
            sawNumber = true
        }
        rows.push({line, start, numbered, split:split && !!line.trim()})
        if (line.trim()) split = false
    }
    return rows
}

// positions 把原文行首映射到可见文档，分隔线、发动标记和自动滚动共用。
function layout(text, active, used, pixelSize = 16, series = [], cards = {}, pendulum = false, reading = false) {
    const escape = s => s.replace(/&/g,"&amp;").replace(/</g,"&lt;").replace(/>/g,"&gt;")
    // 链接只包含数字，保留原文字符和效果颜色。
    const links = series.map(escape)
    const targets = Object.create(null)
    const names = Object.keys(cards)
    for (const name of names) targets[escape(name)] = cards[name]
    const positions = {}, dividers = []
    let position = 0
    const html = paragraphs(text, pendulum).map((row, index, rows) => {
        const {line, start, numbered, split, intro} = row
        positions[start] = position
        position += line.length + 1
        const current = active && active.start <= start && start < active.end
        const span = current ? active : used.find(s => s.start <= start && start < s.end)
        const first = span && span.start === start
        const bullet = line.startsWith("●")
        const replace = first && (bullet || (!current && /^[①-⑳]/.test(line)))
        if (!line) {
            return '<p style="margin:0;-qt-paragraph-type:empty"><br/></p>'
        }
        // 段距只加在原文换行处。选项续行与 ● 后的文字对齐，不插入空格或空行。
        const previous = rows[index-1]
        const rule = split || (numbered && previous?.intro && !!previous.line.trim())
        const gap = rule ? Math.round(pixelSize * (split ? 1.1 : reading ? 1 : 0.8))
            : !previous?.line.trim() ? 0
            : Math.round(pixelSize * (bullet ? (reading ? 0.48 : 0.35) : numbered || line.startsWith("【") ? (reading ? 0.85 : 0.5) : 0.2))
        if (rule) dividers.push({start, split, gap})
        const hanging = bullet ? pixelSize : 0
        const indent = first && !replace ? pixelSize : -hanging
        let content = replace ? '<span style="color:transparent">' + line[0] + '</span>' : ""
        const size = reading && intro ? "font-size:" + Math.round(pixelSize*0.85) + "px;" : ""
        const style = current ? (reading ? "color:#ffda78" : "color:#ffda78;font-weight:bold") : span ? "color:#95a9c6"
            : intro ? "color:#c4d5ea" : "color:#edf4ff"
        // 用半个字宽的空白替换编号冒号，保留原有字符偏移及正文里的标点。
        const display = numbered ? line.replace(effectNumber, "$1\u2002") : line
        let body = escape(display.slice(replace ? 1 : 0))
        if (links.length || names.length) body = body.replace(/[「“"]([^「」“”"]+)[」”"]/g, (quote, name, offset) => {
            const id = links.indexOf(name)
            const code = targets[name]
            if (id < 0 && !code) return quote
            // 「融合」指单卡，「融合」魔法卡指系列。同一行里也能分别出现。
            const suffix = body.slice(offset + quote.length)
            const group = id >= 0 && (!code || /^(?:卡|魔法|陷阱|系列|(?:通常|效果|融合|同调|超量|连接|仪式|灵摆)?怪兽)/.test(suffix))
            const href = group ? "series:" + id : "card:" + code
            const color = current ? "#ffda78" : span ? "#95a9c6" : group ? "#9deafa" : "#ffbf9f"
            return quote[0] + '<a href="' + href + '" style="text-decoration:underline;color:' + color + '">' + name + '</a>' + quote[quote.length-1]
        })
        if (numbered && !span)
            body = body.replace(/^\s*[①-⑳]/, '<span style="color:#94dcff;font-weight:bold">$&</span>')
        content += '<span style="' + size + style + '">' + body + '</span>'
        const leading = reading ? "line-height:115%;" : ""
        return '<p style="' + leading + 'margin:0;margin-top:' + gap + 'px;margin-left:' + hanging
            + 'px;white-space:pre-wrap;text-indent:' + indent + 'px">' + content + '</p>'
    }).join("")
    return {html, positions, dividers}
}

// 只用连锁记录的发动地点。支付代价后卡可能已经离场，不能按当前位置判断。
const activationZones = {
    LOCATION_DECK:1, LOCATION_HAND:2, LOCATION_MZONE:4, LOCATION_SZONE:8,
    LOCATION_GRAVE:16, LOCATION_REMOVED:32, LOCATION_EXTRA:64
}

function summonPart(text, parts, effects, origins) {
    const label = /(?:这个卡名|「[^」\n]+」)的([①-⑳])的方法的特殊召唤1回合只能有1次/.exec(text)
    if (!label || effects.length !== 1 || !/^1\s*,\s*(?:id\b|\d+\b)/.test(effects[0].CountLimit || "")) return null
    const zones = (effects[0].Range || "").split(/\s*[+|]\s*/)
    if (zones.some(z => z !== "LOCATION_HAND" && z !== "LOCATION_GRAVE")
        || !zones.some(z => activationZones[z] & origins)) return null
    // 「从手卡往那个纵列的自己场上特殊召唤」等写法由编号和脚本范围共同确认。
    const candidates = parts.filter(part => part.text.startsWith(label[1]) && /特殊召唤/.test(part.text)
        && (!/从手卡/.test(part.text) || zones.includes("LOCATION_HAND"))
        && (!/从墓地/.test(part.text) || zones.includes("LOCATION_GRAVE")))
    return candidates.length === 1 ? candidates[0] : null
}

// 客户端提示的编号与发动编号不同，只认该效果自身在发动时注册的表侧期间提示。
function hasFaceUpHint(e, code, hint) {
    if (!/\bEFFECT_FLAG_NO_TURN_RESET\b/.test(e.Property) || e.Range !== "LOCATION_MZONE") return false
    const flag = /:RegisterFlagEffect\([^\n]*\bRESETS_STANDARD\b[^\n]*\bEFFECT_FLAG_CLIENT_HINT\b[^\n]*\b(?:aux|Auxiliary)\.Stringid\(\s*(id|\d+)\s*,\s*(\d+)\s*\)/.exec(e.target)
    return !!flag && (flag[1] === "id" || Number(flag[1]) === code) && code * 16 + Number(flag[2]) === hint
}

// 中央询问和卡文高亮使用同一段落；描述编号的低位并不等于卡文序号。
// 用本地脚本和中文卡文定位，再按分区、编号映射。英文无编号时不猜测段落。
function translatedSpan(part, source, text) {
    if (!part || source === text) return part
    const original = segments(source).find(p => p.start <= part.start && p.end >= part.end)
    const number = original && effectNumber.exec(original.text)?.[1].trim()
    if (!number) return null
    const candidates = segments(text).filter(p => p.zone === original.zone &&
        effectNumber.exec(p.text)?.[1].trim() === number)
    if (candidates.length !== 1) return null
    const target = candidates[0]
    if (part.start === original.start && part.end === original.end) return target
    const bullets = p => {
        const pattern = /^●.*$/gm, result = []
        let bullet
        while ((bullet = pattern.exec(p.text))) result.push(bullet)
        return result
    }
    const a = bullets(original), b = bullets(target)
    const i = a.findIndex(m => original.start + m.index === part.start)
    if (i < 0 || a.length !== b.length) return null
    const start = target.start + b[i].index
    return {start, end:start+b[i][0].length, text:b[i][0]}
}

function linkHighlight(client, text, link) {
    if (!link?.code || !(link.description >= 0) || link.solved || link.negated) return null
    const context = Object.assign({location:link.location || 0}, client.effectContext(link.code,link.description))
    return locate(text, context, link.description, link.selectedOption || 0)
}

function locate(text, context, description, selectedOption, use) {
    if (!context.source || !text || (description && Math.floor(description / 16) !== context.code)) return null
    const parts = segments(text)
    const effects = registrations(context.source, context.code, !!use?.summonOrigins)
    if (use?.summonOrigins) return summonPart(text, parts, effects, use.summonOrigins)
    if (use?.faceUpHint) {
        const hinted = effects.filter(e => hasFaceUpHint(e, context.code, description))
        const part = hinted.length === 1 && bestPart(parts, hinted, "")
        return part && /只在这张卡表侧表示存在才有1次/.test(part.text) ? part : null
    }
    let matches = effects.filter(e => e.id === description)
    if (!matches.length) return null
    if (!description && parts.length > 1) {
        // 无描述号时，其他候选的范围缺失或动态生成也不能排除它们。
        if (!context.location || effects.some(e => e.id < 0)
            || matches.some(e => !Object.prototype.hasOwnProperty.call(activationZones,e.Range))) return null
        matches = matches.filter(e => activationZones[e.Range] === context.location)
        if (matches.length !== 1) return null
    }
    const part = !parts.length ? legacyPart(text, effects)
        : parts.length === 1 && isChoice(parts[0]) ? parts[0] : bestPart(parts, matches, context.hint)
    if (!part) return null
    const choice = isChoice(part)
    if (use) {
        // 「使用」与「发动」次数的处理不同。发动被无效时只保留明确消耗的使用次数。
        if (use.activationNegated && !/1回合[^。\n]*使用1次/.test(text)) return null
        // 各选项独立计次时只标记选中的 ●，否则整个注册共用一次机会。
        if (choice && /以下效果1回合各能选择1次/.test(part.text.split("\n")[0]))
            return selectedBranch(part, matches, context.code, selectedOption)
        if (!matches.every(e => /^1(?:\s*,|$)/.test(e.CountLimit || "") && !/DUEL|CHAIN/.test(e.CountLimit))) return null
        if (!use.sameInstance && !matches.every(e =>
            /^1\s*,\s*(?:id\b|\d+\b)/.test(e.CountLimit) && !/SINGLE/.test(e.CountLimit))) return null
        return part
    }
    return choice ? selectedBranch(part, matches, context.code, selectedOption) : part
}

function bestPart(parts, matches, hint) {
    let result = null
    for (let e of matches) {
        let best = 0, second = 0, target = null
        for (let part of parts) {
            const points = score(e, part, hint)
            if (points > best) {
                second = best
                best = points
                target = part
            } else second = Math.max(second, points)
        }
        // 无实质证据、近似并列、共享描述号指向不同段落时保留普通正文。
        if (best < 3 || best - second < 2 || (result && result !== target)) return null
        result = target
    }
    return result
}
