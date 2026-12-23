// 只分析可静态确认的注册和处理函数。脚本来自资源包，始终作为文本读取。
function scriptCode(source) {
    return source.replace(/(?:--)?\[(=*)\[[\s\S]*?\]\1\]|--[^\n]*|"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'/g, " ")
}

function registrations(source, code, summon = false) {
    const variables = Object.create(null), operations = Object.create(null), result = []
    const lines = scriptCode(source).split("\n")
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
        // 融合辅助函数返回尚未注册的效果。后续脚本可以改写描述、类型和次数。
        m = /^(?:local\s+)?(\w+)\s*=\s*FusionSpell\.CreateSummonEffect\s*\(\s*c\s*[,)]/.exec(line)
        if (m) {
            variables[m[1]] = {fusionSummon:true, Description:"1169", Type:"EFFECT_TYPE_ACTIVATE", Code:"EVENT_FREE_CHAIN"}
            continue
        }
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
    // 无编号旧卡也有独占一行的发动说明，保留前面的素材、召唤条件等原文。
    if (!parts.length && text.includes("●")) {
        const block = /^.*选择(?:其中)?1个发动.*(?:\n[ \t]*●.*){2,}/m.exec(text)
        if (block) parts.push({start:block.index, end:block.index + block[0].length, zone:"", text:block[0]})
    }
    return parts
}

// 类别、实际调用与提示里的同一动作只计一次。代价不作为效果处理。
const actions = [
    ["DESTROY", "Destroy", /破坏/], ["SPECIAL_SUMMON", "SpecialSummon", /特殊召唤/],
    ["NEGATE", "NegateActivation", /发动无效/], ["DISABLE", "NegateEffect", /无效/],
    ["TOGRAVE", "SendtoGrave", /送去墓地/], ["TOHAND", "SendtoHand", /加入手卡|回到.*手卡/],
    ["TODECK", "SendtoDeck", /回到.*卡组|返回.*卡组/], ["REMOVE", "Remove", /除外/],
    // 「抽出送去墓地的数量」是抽卡，「抽出数量×1000」和「抽出的数量」只是引用张数。
    ["DRAW", "Draw", /抽(?:卡|\d+张|滤|出(?!的|数量)[^。，；\n]+(?:数量|数目))/], ["EQUIP", "Equip", /装备/],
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
    EVENT_DESTROYED: /被.*破坏|把卡破坏/, EVENT_TO_GRAVE: /送去(?:自己|对方)?墓地|丢弃去墓地/, EVENT_REMOVE: /除外/,
    EVENT_DRAW: /抽卡|抽\d+张/,
    EVENT_LEAVE_FIELD: /从场上离开/, EVENT_ATTACK_ANNOUNCE: /攻击宣言/,
    PHASE_END: /结束阶段/, PHASE_BATTLE: /战斗阶段/, PHASE_STANDBY: /准备阶段/
}

// 只认直接特召效果持有者，或先用局部变量接收持有者再特召的写法。
function summonsHandler(operation) {
    const summon = /\bDuel\.SpecialSummon\(\s*(e:GetHandler\(\)|\w+)\s*,/.exec(operation)
    if (!summon) return false
    if (summon[1] === "e:GetHandler()") return true
    const handler = /\blocal\s+(\w+)\s*=\s*e:GetHandler\(\)/.exec(operation.slice(0, summon.index))
    if (!handler || handler[1] !== summon[1]) return false
    const between = operation.slice(handler.index + handler[0].length, summon.index)
    return !new RegExp("\\b" + handler[1] + "\\s*=(?!=)").test(between)
}

function score(e, part, hint) {
    if ((part.zone === "monster" && e.Range === "LOCATION_PZONE")
        || (part.zone === "pendulum" && e.Range === "LOCATION_MZONE")) return 0
    const trigger = /(?:才能|也能|则能|可以|必须|，|：|时|场合|阶段|对象|1个)(?:把这个效果)?发动[。（，]|发动这个效果/.exec(part.text)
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
    // 只用融合召唤作定位依据，避免把同卡的普通特召也算进来。
    const fusion = (e.fusionSummon && !e.Operation)
        || /\bDuel\.SpecialSummon\(\s*\w+\s*,\s*SUMMON_TYPE_FUSION\s*,/.test(e.body)
    if (fusion) categories.push("CATEGORY_FUSION_SUMMON")
    // 升阶时转移素材是超量召唤的一部分。吸收其他超量怪兽时，其原素材按规则送墓。
    const attaches = /\bDuel\.Overlay\(/.test(e.body) && !/\bSUMMON_TYPE_XYZ\b/.test(e.body)
    const operation = attaches ? e.body.replace(/Duel\.SendtoGrave\(\s*\w+\s*,\s*REASON_RULE\s*\)/g,"") : e.body
    for (let rule of actions) {
        if (fusion && rule[0] === "SPECIAL_SUMMON") continue
        if (!rule[2].test(after)) continue
        if (rule[1] && operation.indexOf("Duel." + rule[1] + "(") >= 0) points += 4
        else if (categories.indexOf("CATEGORY_" + rule[0]) >= 0) points += 3
        else if (hint && rule[2].test(hint)) points += 1
    }
    if (e.Range === "LOCATION_GRAVE" && /墓地的这张卡|这张卡在墓地/.test(before)) points += 2
    // 手卡发动的自我特召也会把来源写在处理句中。其他段落可能只在条件里提到特殊召唤。
    if (e.Range === "LOCATION_HAND") {
        const fromHand = /手卡的这张卡|这张卡从手卡|这张卡在手卡/.test(before)
        if (fromHand || (/^这张卡从手卡特殊召唤[。，]/.test(after) && summonsHandler(operation))) points += 2
    }
    if (/EFFECT_CHANGE_ATTRIBUTE/.test(e.body) && /属性/.test(after)) points += 3
    if (/EFFECT_UPDATE_ATTACK/.test(e.body) && /攻击力|攻守/.test(after)) points += 3
    if (/\bEFFECT_(?:UPDATE|CHANGE)_LEVEL\b/.test(e.body) && /等级/.test(after)) points += 3
    if (/\bEFFECT_DIRECT_ATTACK\b/.test(e.body) && /直接攻击/.test(after)) points += 3
    if (/\bEFFECT_EXTRA_LINK_MATERIAL\b/.test(e.body) && /作为连接素材/.test(after)) points += 3
    if (attaches && /(?:作为|变成)[^。]*超量素材/.test(after)) points += 3
    if (/EFFECT_TO_GRAVE_REDIRECT/.test(e.body) && /墓地.*除外/.test(after)) points += 3
    if (/:AddCounter\(/.test(e.body) && /指示物/.test(after)) points += 3
    if (/:GetOperation\(/.test(e.body) && /变成.*效果/.test(after)) points += 3
    if (/Duel\.PayLPCost\(/.test(e.cost) && /支付.*基本分/.test(before)) points += 2
    return points
}

// 旧脚本在每个可选条件下向同一张表追加描述。只接受从 1 开始逐项递增的写法。
function appendedOptions(source, name) {
    const ids = []
    const mentions = new RegExp("\\b" + name + "\\b")
    const first = new RegExp("\\b" + name + "\\s*\\[\\s*([a-zA-Z_]\\w*)\\s*\\]").exec(source)
    if (!first) return []
    const counter = first[1]
    const assignment = new RegExp("\\b" + counter + "\\s*=(?!=)")
    const inline = new RegExp("^if\\b.+\\bthen\\s+" + name + "\\[" + counter
        + "\\]=(@\\d+)(?:\\s+\\w+\\[" + counter + "\\]=\\d+)?\\s+" + counter + "=" + counter + "\\+1\\s+end$")
    let table = false, offset = false, pending = false
    for (const raw of source.split("\n")) {
        const line = raw.replace(/\s+/g, "").replace(/;$/, "")
        const single = inline.exec(raw)
        if (single && table && offset && !pending) {
            ids.push(single[1])
            continue
        }
        if (line === "local"+counter+"=1" || line === counter+"=1") {
            if (offset) return []
            offset = true
        } else if (line === counter+"="+counter+"+1") {
            if (!pending) return []
            pending = false
        } else if (assignment.test(raw) && (offset || line !== "local"+counter+"=0")) return []
        if (!mentions.test(raw)) continue
        const init = /^local(\w+)(?:,\w+)*=\{\}(?:,\{\})*$/.exec(line)
        if (init && init[1] === name && !table) {
            table = true
            continue
        }
        const row = /^(\w+)\[(\w+)\]=(@\d+)$/.exec(line)
        if (!table || !offset || pending || !row || row[1] !== name || row[2] !== counter) return []
        ids.push(row[3])
        pending = true
    }
    return ids
}

// 从发动时的完整候选表还原原文顺序。实际提示可能只包含当时能选的几项。
function choiceIndex(target, code, selected, count, both = false) {
    // 先折叠 Stringid 调用，再严格检查每项，跳过含动态参数的表。
    const strings = /(?:aux|Auxiliary)\.Stringid\s*\(\s*(id|\d+)\s*,\s*(\d+)\s*\)/g
    const source = target.replace(strings, (_, card, slot) =>
        (card === "id" || Number(card) === code) && Number(slot) < 16 ? "@" + slot : "?")
    const calls = /((?:aux|Auxiliary)\.SelectFromOptions|Duel\.SelectOption)\s*\(\s*tp\s*,\s*(?:table\.unpack\(\s*(\w+)\s*\)|([^()]*))\s*\)/g
    let call, complete = null
    while ((call = calls.exec(source))) {
        const direct = call[1] === "Duel.SelectOption"
        const list = (call[3] || "").trim()
        if (!direct && !(list.startsWith("{") && list.endsWith("}"))) return -1
        const rows = call[2] ? appendedOptions(source.slice(0,call.index),call[2])
            : direct ? list.split(",") : list.slice(1, -1).split(/\}\s*,\s*\{/)
        if (rows.length < count && !call[2]) continue
        if (rows.length !== count && !(both && rows.length === count + 1)) return -1
        const ids = []
        const pattern = direct ? /^@(\d+)$/ : /^[^,{}]+,\s*@(\d+)(?:\s*,\s*\d+)?$/
        for (let row of rows) {
            const m = pattern.exec(row.trim())
            if (!m) return -1
            const id = code * 16 + Number(m[1])
            if (ids.indexOf(id) !== -1) return -1
            ids.push(id)
        }
        if (complete && complete.slice(0,count).some((id,i) => id !== ids[i])) return -1
        if (!complete || complete.length < ids.length) complete = ids
        else if (ids.length > count && ids[count] !== complete[count]) return -1
    }
    if (complete) return complete.indexOf(selected)
    // 有些脚本按时点分支，每次只发送一个选项，紧邻的标签给出原始序号。
    const labeled = /:SetLabel\((\d+)\)\s*\nDuel\.SelectOption\(tp,@(\d+)\)/g
    const ids = []
    while ((call = labeled.exec(source))) {
        const id = code * 16 + Number(call[2])
        if (Number(call[1]) !== ids.length + 1 || ids.includes(id)) return -1
        ids.push(id)
    }
    return ids.length === count && (source.match(/Duel\.SelectOption\b/g) || []).length === count
        ? ids.indexOf(selected) : -1
}

function isChoice(part) {
    if (!part.text.includes("●")) return false
    const header = part.text.split("\n")[0]
    return /\n[ \t]*●/.test(part.text) && (/选择(?:其中)?1个(?:或者两方)?(?:才能(?:把这(?:个效果|张卡))?|，[^。]*)?发动/.test(header)
        || /以下数量|取除[^。]*数量的以下效果/.test(header) && /发动/.test(header) && /\n[ \t]*●\d+[个张]?[：:]/.test(part.text))
}

function branchAt(part, branches, index, both = false) {
    if (both && index === 2) {
        const start = part.start + branches[0].length + 1
        return {start, end:part.end, text:branches.slice(1).join("\n"), zone:part.zone}
    }
    if (index < 0 || index >= branches.length - 1) return null
    const start = part.start + branches.slice(0, index + 1).join("\n").length + 1
    const text = branches[index + 1]
    return {start, end:start + text.length, text, zone:part.zone}
}

function equipChoices(rows) {
    return rows.length === 3 && /当作装备卡/.test(rows[1]) && /装备的这张卡.*特殊召唤/.test(rows[2])
}

// 「神碑」等卡的每个选项分别注册。只有同组注册与原文一一对应，描述号也连续时才定位。
function registeredIndex(effects, matches, code, branches, onlyPart) {
    const first = matches[0]
    if (!first.id || effects.some(e => e.id < 0)) return -1
    const count = branches.length - 1
    // 各项的发动时点可能不同，固定的素材代价仍能直接对应原文数量。
    if (/超量素材的以下数量/.test(branches[0]) && matches.length === 1) {
        const cost = /:RemoveOverlayCard\(\s*tp\s*,\s*(\d+)\s*,\s*\1\s*,\s*REASON_COST\s*\)/.exec(first.cost)
        if (cost) {
            const index = branches.findIndex(row => /^●(\d+)个?[：:]/.exec(row)?.[1] === cost[1])
            return index - 1
        }
    }
    const equip = equipChoices(branches)
    const group = []
    for (const e of effects) {
        if (onlyPart && e.Type === "EFFECT_TYPE_ACTIVATE" && !e.Target && !e.Operation && !e.Cost) continue
        if (!onlyPart && (e.Type !== first.Type || (!equip && e.Range !== first.Range))) {
            if (e.id === first.id) return -1
            continue
        }
        if (Math.floor(e.id / 16) !== code || /SelectFromOptions|SelectOption/.test(e.cost)) return -1
        const previous = group[group.length-1]
        // 同一处理可以按召唤、反转召唤、特殊召唤等多个时点分别注册。
        if (previous && previous.id === e.id) {
            if (["Target","Operation","Cost","Type","Range","CountLimit"].some(k => e[k] !== previous[k])) return -1
            continue
        }
        if (previous && e.id !== previous.id + 1) return -1
        group.push(e)
    }
    if (group.length !== count) return -1
    if (equip && (group[0].Range !== "LOCATION_MZONE" || group[1].Range !== "LOCATION_SZONE")) return -1
    return group.indexOf(first)
}

function resolveChoice(part, effects, matches, code, selected, onlyPart) {
    const branches = part.text.split(/\n(?=[ \t]*●)/)
    const count = branches.length - 1
    if (count < 2) return null
    const tables = matches.filter(e => /SelectFromOptions|SelectOption/.test(e.cost))
    // 每项独立注册时，脚本也可能把已选的发动描述再提示一次，并没有第二组选项。
    const repeated = !tables.length && selected === matches[0].id && matches.every(e =>
        /\bDuel\.Hint\(\s*HINT_OPSELECTED\s*,[^,\n]+,\s*e:GetDescription\(\)\s*\)/.test(e.target))
    if (!selected || repeated) {
        const index = registeredIndex(effects,matches,code,branches,onlyPart)
        return index < 0 ? null : {branch:branchAt(part,branches,index),matches}
    }
    if (Math.floor(selected / 16) !== code) return null
    const both = count === 2 && /两方/.test(branches[0])
    if (!tables.length) return null
    // 代价和效果都要选时，以后面的效果表为准，避免支付代价时提前标错。
    const indices = tables.map(e => choiceIndex(/SelectFromOptions|SelectOption/.test(e.target)
        ? e.target : e.cost,code,selected,count,both))
    if (!indices.every(i => i >= 0 && i === indices[0])) return null
    return {branch:branchAt(part,branches,indices[0],both),matches:tables}
}

// 只认单一发动注册与独占一行的旧卡文，材料说明和召唤条件不随之变暗。
function legacyPart(text, effects) {
    if (effects.length !== 1 || !/^1(?:\s*,|$)/.test(effects[0].CountLimit || "")) return null
    const lines = text.split("\n")
    const line = lines.pop()
    if (/此外，|另外，|●|①/.test(line) || lines.some(s => !/[＋×]/.test(s) || /。|发动/.test(s))) return null
    const once = /^1回合1次[，、]/.test(line) && (/才能发动/.test(line) || /^1回合1次，可以[^。]+。?$/.test(line))
    const spell = effects[0].Type === "EFFECT_TYPE_ACTIVATE" && /」在1回合只能发动1张。$/.test(line)
    const named = /^(?:[^。]+发动。)?[^。]+。(?:「[^」]+」的)?(?:这个)?效果1回合只能使用1次。$/.test(line)
    if (!once && !spell && !named) return null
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
    LOCATION_GRAVE:16, LOCATION_REMOVED:32, LOCATION_EXTRA:64,
    LOCATION_FZONE:8, LOCATION_PZONE:8, LOCATION_ONFIELD:12
}

// 单体诱发可以由事件确定自身所在的区域。场上监听其他卡的效果不能这样推断。
function singleTrigger(e) {
    const types = e.Type.split(/\s*[+|]\s*/)
    return types.length === 2 && types.includes("EFFECT_TYPE_SINGLE")
        && types.some(t => /^EFFECT_TYPE_TRIGGER_[OF]$/.test(t))
}

function selfSummonTrigger(e) {
    return singleTrigger(e) && /^EVENT_(?:SP|FLIP_)?SUMMON_SUCCESS$/.test(e.Code)
}

function activationZone(e) {
    // 魔陷从手卡发动时，核心先放入魔陷区，再记录这次卡片发动的位置。
    if (e.Range === undefined && e.Type === "EFFECT_TYPE_ACTIVATE") return activationZones.LOCATION_SZONE
    if (e.Range === undefined && singleTrigger(e)) {
        if (selfSummonTrigger(e)) return activationZones.LOCATION_MZONE
        if (e.Code === "EVENT_TO_GRAVE") return activationZones.LOCATION_GRAVE
        if (e.Code === "EVENT_REMOVE") return activationZones.LOCATION_REMOVED
        if (e.Code === "EVENT_TO_HAND") return activationZones.LOCATION_HAND
        // 破坏、解放后可能改送除外区或额外卡组，不能只按墓地处理。
        if (/^EVENT_(?:DESTROYED|RELEASE|LEAVE_FIELD|BATTLE_DESTROYED)$/.test(e.Code))
            return 1 | 2 | 16 | 32 | 64
    }
    let mask = 0
    for (const zone of (e.Range || "").split(/\s*[+|]\s*/)) {
        if (!Object.prototype.hasOwnProperty.call(activationZones,zone)) return 0
        mask |= activationZones[zone]
    }
    return mask
}

// 同一效果可分别注册召唤和特殊召唤。保留两个事件，由 bestPart 再核对是否指向同一段。
function sameSummonEffect(a, b) {
    return selfSummonTrigger(a) && selfSummonTrigger(b) && a.Code !== b.Code
        && a.Operation && a.Operation === b.Operation && a.CountLimit === b.CountLimit
        && a.Type === b.Type && a.Target === b.Target && a.Cost === b.Cost && a.Category === b.Category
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
    const last = i + part.text.split(/\n(?=[ \t]*●)/).length - 1
    if (last >= b.length) return null
    const end = target.start + b[last].index + b[last][0].length
    return {start, end, text:text.slice(start,end)}
}

function linkHighlight(client, text, link) {
    if (!link?.code || !(link.description >= 0) || link.solved || link.negated) return null
    // EnableUnionAttribute 使用通用提示号。核对调用、发动区域和两条卡文后再映射。
    if (link.description === 1068 || link.description === 1152) {
        const equip = link.description === 1068
        if (link.location !== (equip ? 4 : 8)) return null
        const source = client.effectContext(link.code,0).source
        if (!source || !/^\s*(?:aux|Auxiliary)\.EnableUnionAttribute\(\s*c\s*,/m.test(scriptCode(source))) return null
        const choices = segments(text).filter(isChoice)
        if (choices.length !== 1) return null
        const rows = choices[0].text.split(/\n(?=[ \t]*●)/)
        if (!equipChoices(rows)) return null
        return branchAt(choices[0],rows,equip ? 0 : 1)
    }
    const context = Object.assign({location:link.location || 0, phase:link.phase, chain:link.number}, client.effectContext(link.code,link.description))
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
    // 选项 ID 能直接确定唯一的分支段落，即使发动本身没有描述号或类别。
    const choices = parts.filter(isChoice)
    const resolved = choices.length === 1 && resolveChoice(choices[0],effects,matches,context.code,selectedOption,parts.length === 1)
    let part = resolved ? choices[0] : null
    const branch = resolved ? resolved.branch : null
    if (resolved) matches = resolved.matches
    if (!part && description && matches.length > 1 && context.location && matches.every(e => activationZone(e)))
        matches = matches.filter(e => activationZone(e) & context.location)
    if (!matches.length) return null
    if (!part && !description && parts.length > 1) {
        // 无描述号时，无法确定发动区域的候选也不能排除。
        if (!context.location || effects.some(e => e.id < 0)) return null
        if (matches.length > 1) matches = matches.filter(e => possibleTiming(e,use || context))
        if (matches.some(e => !activationZone(e))) return null
        matches = matches.filter(e => activationZone(e) & context.location)
        if (matches.length !== 1 && !(matches.length === 2 && sameSummonEffect(matches[0],matches[1]))) return null
    }
    if (!part) part = !parts.length ? legacyPart(text, effects)
        : parts.length === 1 && isChoice(parts[0]) ? parts[0] : bestPart(parts, matches, context.hint)
    if (!part && parts.length && matches.length === 1)
        part = limitedPart(text, parts, effects, matches[0], context.hint)
    if (!part) return null
    const choice = isChoice(part)
    if (use) {
        // 「使用」与「发动」次数的处理不同。发动被无效时只保留明确消耗的使用次数。
        if (use.activationNegated && !/1回合[^。\n]*使用1次/.test(text)) return null
        // 各选项独立计次时只标记选中的 ●，否则整个注册共用一次机会。
        if (choice && /以下效果1回合各能(?:选择|使用)1次/.test(part.text.split("\n")[0]))
            return branch
        if (!matches.every(e => /^1(?:\s*,|$)/.test(e.CountLimit || "") && !/DUEL|CHAIN/.test(e.CountLimit))) return null
        if (!use.sameInstance && !matches.every(e =>
            /^1\s*,\s*(?:id\b|\d+\b)/.test(e.CountLimit) && !/SINGLE/.test(e.CountLimit))) return null
        return part
    }
    return choice ? branch : part
}

// 记录发动当时的阶段和环号，不能拿检视时的阶段排除候选。
function possibleTiming(e, link) {
    if (e.Type === "EFFECT_TYPE_IGNITION" && (link.chain > 1 || (link.phase && !(link.phase & 0x104)))) return false
    if (e.Code === "EVENT_CHAINING" && /^EFFECT_TYPE_QUICK_[OF]$/.test(e.Type) && link.chain === 1) return false
    if (!link.phase) return true
    if (/^EVENT_PHASE\s*\+\s*PHASE_END$/.test(e.Code)) return link.phase === 0x200
    if (/^EVENT_PHASE\s*\+\s*PHASE_STANDBY$/.test(e.Code)) return link.phase === 2
    return true
}

// 只在通常的动作、时点证据不足时使用。卡文声明的次数与脚本注册按作用域对应，
// 同一作用域内再用自身发动区域排除其他段落，不用注册下标猜卡文编号。
function limitScope(e) {
    const limit = e.CountLimit || ""
    if (/DUEL|CHAIN/.test(limit) || /NO_TURN_RESET/.test(e.Property)) return ""
    if (limit === "1" || /^1\s*,.*\bEFFECT_COUNT_CODE_SINGLE\b/.test(limit)) return "instance"
    return /^1\s*,\s*(?:id\b|\d+\b)/.test(limit) ? "named" : ""
}

function explicitOrigin(body) {
    const before = body.split("发动")[0]
    if (/这张卡已?在怪兽区域存在/.test(before)) return 4
    if (/这张卡已?在魔法与陷阱区域存在|这张卡是当作永续(?:魔法|陷阱)卡使用/.test(before)) return 8
    if (/^.[：:]这张卡(?:被(?:效果|破坏)|从手卡·卡组)?送去墓地的场合/.test(before)) return 16
    if (/手卡·墓地|墓地·手卡/.test(before)) return 0
    if (/手卡的这张卡|把这张卡从手卡|这张卡在手卡|从手卡把这张卡(?!以外)/.test(before)) return 2
    if (/墓地的这张卡|这张卡在墓地|把这张卡从墓地/.test(before)) return 16
    if (/除外状态的这张卡|除外的这张卡/.test(before)) return 32
    return 0
}

function limitedPart(text, parts, effects, effect, hint) {
    const scope = limitScope(effect)
    if (!scope || parts.some(p => p.grants || isChoice(p) || /持有以下效果/.test(p.text))) return null
    const named = []
    const pattern = /(?:^|[的，。])([①-⑳]+)的(?:怪兽|灵摆)?效果1回合(?:只能使用1次|各能使用1次|只能有1次使用其中任意1个)/g
    let m
    while ((m = pattern.exec(text))) named.push(...m[1].split(""))
    const activation = effect.Type === "EFFECT_TYPE_ACTIVATE" && !!effect.Operation
        && (/1回合只能发动1张/.test(text) || named.includes("①"))
    const candidates = parts.filter(p => {
        const line = p.text
        if (p.zone === "pendulum" && effect.Range !== "LOCATION_PZONE"
            || p.zone === "monster" && effect.Range === "LOCATION_PZONE") return false
        if (activation) return /^①[：:]/.test(line)
        if (!/发动/.test(line)) return false
        if (scope === "instance") return /^[①-⑳][：:]1回合1次[，、]/.test(line)
        return named.includes(line[0]) && !/^[①-⑳][：:]1回合1次/.test(line)
    })
    const zone = activationZone(effect)
    const compatible = candidates.filter(p => {
        const origin = explicitOrigin(p.text)
        return !origin || !!(origin & zone)
    })
    if (!compatible.length) return null
    const others = effects.filter(e => e !== effect && limitScope(e) === scope
        && !(e.Type === "EFFECT_TYPE_ACTIVATE" && /1回合只能发动1张/.test(text)))
    const uniqueZone = zone && others.every(e => activationZone(e) && !(zone & activationZone(e)))
    const exact = uniqueZone ? compatible.filter(p => explicitOrigin(p.text) === zone) : []
    if (exact.length === 1 && score(effect,exact[0],hint) >= 3) return exact[0]
    // 只有一个段落和一个注册能对应这个事件时，区分「以除外的卡为对象」与「被除外」等。
    const timing = {
        EVENT_REMOVE:/被(?:表侧|里侧)?除外的场合/,
        EVENT_TO_HAND:/加入手卡的场合/,
        EVENT_BATTLE_START:/伤害步骤开始时/,
        EVENT_BATTLED:/伤害计算后/,
        EVENT_BE_BATTLE_TARGET:/成为攻击对象/,
        EVENT_BATTLE_DESTROYING:/战斗破坏.*怪兽/,
        EVENT_RELEASE:/被解放/,
        EVENT_FLIP_SUMMON_SUCCESS:/反转召唤/,
        EVENT_CHAINING:/效果发动时|卡发动时/
    }
    if (Object.prototype.hasOwnProperty.call(timing,effect.Code) && others.every(e => e.Code !== effect.Code)) {
        const byEvent = compatible.filter(p => timing[effect.Code].test(p.text.split(/才能发动|可以发动|发动。/)[0]))
        if (byEvent.length === 1) return byEvent[0]
    }
    const byAction = bestPart(compatible,[effect],hint)
    if (byAction) return byAction
    // 两个独立计次的效果中，另一条有明确的时点和处理时，剩余一条仍需核实动作或区域。
    if (candidates.length === 2 && others.length === 1 && effect.CountLimit !== others[0].CountLimit) {
        const other = bestPart(candidates,others,"")
        const rest = compatible.filter(p => p !== other)
        if (other && rest.length === 1 && score(effect,rest[0],hint) >= 3) return rest[0]
    }
    if (compatible.length !== 1) return null
    const part = compatible[0]
    // 归属唯一，或同名多个效果分别在不同位置发动。未声明区域的注册也保留为候选。
    if (!others.length || activation) return part
    const origin = explicitOrigin(part.text)
    if (origin && others.every(e => activationZone(e) && !(origin & activationZone(e)))) return part
    return null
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
