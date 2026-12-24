.import "ReviewedEffects.js" as Reviewed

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
        m = /^(\w+):Set(Description|Type|Category|Range|Operation|Code|Condition|Cost|Target|CountLimit|Property)\((.*)\)\s*;?$/.exec(line)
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
        effect.condition = operations[effect.Condition] || ""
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
            parent = {start, end, zone, text:line, grants:/(得到|获得|持有(?!者)).*以下效果|各自效果1回合各能发动1次/.test(line)}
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
    PHASE_END: /结束阶段/, PHASE_BATTLE: /战斗阶段/, PHASE_STANDBY: /准备阶段/,
    PHASE_BATTLE_START: /战斗阶段开始/, PHASE_DRAW: /抽卡阶段/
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
    if (/^EVENT_PHASE/.test(effects[0].Code)) return null
    const lines = text.split("\n")
    const line = lines.pop()
    if (/此外，|另外，|●|①/.test(line) || lines.some(s => !/[＋×]/.test(s) || /。|发动/.test(s))) return null
    const once = /^1回合1次[，、]/.test(line) && (/才能发动/.test(line) || /^1回合1次，可以[^。]+。?$/.test(line))
    const spell = effects[0].Type === "EFFECT_TYPE_ACTIVATE" && /」在1回合只能发动1张。$/.test(line)
    const named = /^(?:[^。]+发动。)?[^。]+。(?:「[^」]+」的)?(?:这个)?效果1回合只能使用1次。$/.test(line)
    if (!once && !spell && !named) return null
    return {start:text.length-line.length, end:text.length, text:line}
}

// 动作相近的多个段落，另核对脚本明确给出的时点、代价、处理及提示。
// 仅用于原定位未命中且已确认次数限制的注册；没有证据时仍不作选择。
const triggerCues = {
    EVENT_BE_MATERIAL:/作为.*素材/,
    EVENT_MOVE:/向其他的怪兽区域移动|移动到.*区域/,
    EVENT_RELEASE:/被解放/,
    EVENT_BATTLE_DESTROYING:/(?:战斗|攻击)破坏.*怪兽/,
    EVENT_BATTLE_DESTROYED:/被战斗破坏/,
    EVENT_BE_BATTLE_TARGET:/成为攻击.*对象|被选择作为攻击对象/,
    EVENT_BECOME_TARGET:/成为.*效果.*对象/,
    EVENT_BATTLE_DAMAGE:/战斗伤害/,
    EVENT_DAMAGE:/受到.*伤害/,
    EVENT_PRE_DAMAGE_CALCULATE:/伤害计算前/,
    EVENT_ATTACK_ANNOUNCE:/攻击宣言/,
    EVENT_FLIP:/这张卡反转/,
    EVENT_CHANGE_POS:/表示形式.*变更|变更.*表示形式/,
    EVENT_DRAW:/抽卡|抽到/,
    EVENT_CHAINING:/效果发动时|卡发动时|发动的场合/,
    PHASE_BATTLE_START:/战斗阶段开始/,
    PHASE_DRAW:/抽卡阶段/,
    PHASE_END:/结束阶段/,
    PHASE_STANDBY:/准备阶段/
}

// 旧卡的阶段诱发多半没有编号或次数声明。只认该阶段唯一的时点句，
// 「直到结束阶段」等持续时间不算发动时点。
function legacyPhase(text,e,effects) {
    const phase = /^EVENT_PHASE\s*\+\s*(PHASE_\w+)$/.exec(e.Code)?.[1]
    if (!phase || !Object.prototype.hasOwnProperty.call(events,phase)
        || effects.some(x => x !== e && x.Code === e.Code)) return null
    const candidates = []
    const sentence = /[^。\n]+。?/g
    let m
    while ((m=sentence.exec(text))) {
        const line = m[0], at = events[phase].exec(line)
        if (!at || /直到|到下|变成|跳过|不能进行|才可以进行/.test(line.slice(0,at.index))) continue
        if (!/^(?:结束|开始)?(?:时|，|只有1次|才能发动|发动|可以|：)/.test(line.slice(at.index+at[0].length))) continue
        if (phase === "PHASE_BATTLE" && !/战斗阶段结束/.test(line)) continue
        if (/战斗阶段开始/.test(line) && phase !== "PHASE_BATTLE_START") continue
        if (/^(?:那个|然后|那之后|这个效果|用这个效果|这个回合)/.test(line)) continue
        let end = sentence.lastIndex
        const rest = text.slice(end)
        if (/发动(?:1次)?。$/.test(line)) {
            const result = /^[^。\n]+。/.exec(rest)
            if (!result || /^(?:此外|另外)/.test(result[0])) continue
            end += result[0].length
        }
        const follow = /^(?:(?:这个效果在|这个效果持续|那之后，|这个时候，|然后，)[^。\n]+。)+/.exec(text.slice(end))
        if (follow) end += follow[0].length
        candidates.push({start:m.index,end,text:text.slice(m.index,end)})
    }
    return candidates.length === 1 ? candidates[0] : null
}

// 无编号卡文中的次数可能只限制某一句。先找明文边界，禁止把同一行的
// 装备加成、召唤手续或下一个独立效果一起算入。
function legacyLimit(text, effects, matches, hint) {
    const e = matches[0], scope = limitScope(e)
    if (!scope || !matches.every(x => x === e || sameTrigger(e,x))) return null
    if (/^EVENT_PHASE/.test(e.Code)) return legacyPhase(text,e,effects)
    const peers = effects.filter(x => limitScope(x) === scope && x !== e && !sameTrigger(e,x)
        && !/^EVENT_PHASE/.test(x.Code))
    if (e.Type === "EFFECT_TYPE_ACTIVATE" && e.Operation && effects.length === 1
        && /(?:「[^」]+」在|这张卡)1回合只能(?:发动|使用)1张[，。]/.test(text) && !text.includes("\n"))
        return {start:0,end:text.length,text}
    if (effects.length === 1 && e.Type === "EFFECT_TYPE_ACTIVATE" && e.Operation
        && /在1回合只能发动1张。(?:\n●[^\n]+)+$/.test(text)) return {start:0,end:text.length,text}
    if (/(?:每个|以下|以上)效果1回合各能使用1次/.test(text)) {
        // 部分卡按行或圆点分段，冒号之前是时点，分号之前是条件和代价。
        const lines = [], bullets = /以下效果1回合各能使用1次/.test(text)
        let start = 0
        for (const line of text.split("\n")) {
            if (bullets ? line.startsWith("●") : /[：；]|才能发动/.test(line)
                || (e.Type === "EFFECT_TYPE_ACTIVATE" && !start && /。$/.test(line)))
                lines.push({start,end:start+line.length,text:line})
            start += line.length+1
        }
        if (e.Type === "EFFECT_TYPE_ACTIVATE" && !bullets && lines[0]?.start === 0 && e.Operation)
            return lines[0]
        const normalized = lines.map(p => {
            const cut = Math.max(p.text.indexOf("；"),p.text.indexOf("："))
            return cut < 0 ? p : {start:p.start,text:p.text.slice(0,cut)+"才能发动。"+p.text.slice(cut+1)}
        })
        const part = bestPart(normalized,matches,hint)
        if (part) return lines[normalized.indexOf(part)]
    }
    const candidates = []
    const add = (start, end) => {
        if (end > start) candidates.push({start,end,text:text.slice(start,end),zone:""})
    }
    const prefix = /(?:^|。|\n|）)(?:此外，|另外，)?((?:●(?:[^。\n：]{1,15}：)?)?(?:[^。\n]*?的场合，|这张卡)?1回合(?:只有)?1次(?:[，、]|(?=选择|可以)))/g
    let m
    while (scope === "instance" && (m = prefix.exec(text))) {
        const start = prefix.lastIndex-m[1].length
        const sentences = text.slice(start).split("\n")[0].match(/[^。]+。?/g) || []
        if (!sentences.length) continue
        if (effects.length === 1 && /(?:此外|另外)，可以|^这张卡不会被/.test(sentences.slice(1).join(""))) continue
        let consumed = 1
        if (/发动。$/.test(sentences[0]) && sentences.length > 1) {
            if (/^(?:此外|另外)，/.test(sentences[1])) continue
            consumed++
        }
        let end = start+sentences.slice(0,consumed).join("").length
        for (const line of sentences.slice(consumed)) {
            if (/结束阶段时/.test(line) && effects.some(x => /PHASE_END$/.test(x.Code))) break
            if (!/^(?:那之后，|然后，|这个效果(?:特殊召唤|除外|发动|适用|使用)|这个回合，|用这个效果|这个效果在对方回合)/.test(line)) break
            end += line.length
        }
        add(start,end)
    }
    if (!candidates.length) {
        const suffix = /(?:「[^」\n]+」的)?(?:这个|此)?效果1个?回合(?:(?:只能|可以)(?:使用|发动)1次|只有1次在自己的主要阶段1?才能(?:使用|发动))(?:。|，这个效果发动的回合，[^。]+。)/g
        while ((m = suffix.exec(text))) {
            const left = text.slice(0,m.index)
            if (scope === "instance" && m[0].startsWith("「")) continue
            const start = left.length-left.split(/\n|此外，|另外，/).pop().length
            const line = left.slice(start)
            if (!line || !line.endsWith("。") || /1回合/.test(line) || line.slice(1).includes("●")) continue
            const sentences = line.match(/[^。]+。/g)
            if (!sentences) continue
            // 去掉独立的出场条件与永续说明，保留发动条件、代价和处理。
            let first = 0
            while (first+1 < sentences.length && /不能通常召唤|才能特殊召唤|只能通过|不会被|不能作为|^只要|^这张卡不能/.test(sentences[first])) first++
            const body = sentences.slice(first)
            if (body.length > 1 && !/发动。$|支付|丢弃|除外|解放/.test(body[0])
                && !/^(?:那之后|这个效果|然后|这次|这个回合)/.test(body[1])) {
                if (/^这张卡.*(?:时|场合)[，：]/.test(body[1])) first++
                else continue
            }
            if (body.length > 2 && body.slice(2).some(x => !/^(?:那之后|这个效果|这个时候|然后|这个回合)/.test(x))) continue
            add(start+sentences.slice(0,first).join("").length,suffix.lastIndex)
        }
    }
    if (candidates.length === 1 && !peers.length) return candidates[0]
    if (candidates.length && peers.length) {
        const triggers = Object.prototype.hasOwnProperty.call(triggerCues,e.Code)
            ? candidates.filter(p => triggerCues[e.Code].test(p.text.split(/才能发动|可以发动|发动。/)[0])) : []
        if (triggers.length === 1 && peers.every(x => x.Code !== e.Code)) return triggers[0]
    }
    if (e.Type === "EFFECT_TYPE_IGNITION" && candidates.length > 1
        && !effects.some(x=>x!==e && x.Type===e.Type && limitScope(x)===scope)) {
        const active = candidates.filter(p => /才能发动。/.test(p.text) && score(e,p,hint)>=3)
        if (active.length === 1 && peers.every(x=>/TRIGGER/.test(x.Type))) return active[0]
    }
    const part = bestPart(candidates,matches,hint)
    return part && !peers.some(x => bestPart(candidates,[x],"") === part) ? part : null
}

function paragraphs(text, pendulum, spans = []) {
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
        // 旧卡的一行可能同时写有永续和起动效果。只在显示标记时拆行，
        // 保留每一段在原文中的起点，不能让前面的永续效果一起变灰。
        const cuts = [start]
        for (const span of spans) {
            for (const edge of [span.start,span.end])
                if (edge > start && edge < start + line.length && !cuts.includes(edge)) cuts.push(edge)
        }
        cuts.sort((a,b) => a-b)
        for (let i=0;i<cuts.length;++i)
            rows.push({line:text.slice(cuts[i],cuts[i+1] ?? start+line.length),start:cuts[i],
                numbered:!i && numbered,split:!i && split && !!line.trim()})
        if (line.trim()) split = false
    }
    return rows
}

function hasCountLimit(text) {
    return /回合(?:可以使用|可以发动)?最多\d+[次张]/.test(text)
}

// 多次效果只接受固定的每回合上限。卡文负责定位，脚本负责确认次数和作用域。
// 不把「不会被破坏」「可以攻击」等非发动次数或随场面改变的上限当作发动记录。
function countPart(text, parts, e, limit) {
    // 无编号的旧卡可能带有 ● 选项，先分出同调素材等前置条件，保留其原色。
    if (!parts.some(p=>effectNumber.test(p.text))) {
        if (!text.includes("1回合可以使用最多"+limit+"次")) return null
        const start = Math.max(0,text.indexOf("自己的主要阶段时"))
        return {start,end:text.length,text:text.slice(start)}
    }
    const declared = new RegExp("([①-⑳])的(怪兽|灵摆)?效果1回合可以使用最多"+limit+"次").exec(text)
    const single = new RegExp("这个卡名的效果1回合可以使用最多"+limit+"次").test(text)
    const opening = e.Type === "EFFECT_TYPE_ACTIVATE" && new RegExp("这个卡名的卡在1回合可以发动最多"+limit+"张").test(text)
    const inline = new RegExp("(?:1|自己·对方)回合最多"+limit+"次[，、]|这个效果1回合可以使用最多"+limit+"次")
    const candidates = parts.filter(p => {
        if (p.zone==="pendulum" && e.Range!=="LOCATION_PZONE"
            || p.zone==="monster" && e.Range==="LOCATION_PZONE") return false
        if (declared) return p.text[0] === declared[1]
        if (opening || single) return parts.length===1 && p.text[0]==="①"
        return inline.test(p.text)
    })
    return candidates.length===1 ? candidates[0] : null
}

function countMatches(e,use) {
    const zone = singleTrigger(e) && e.Code==="EVENT_DAMAGE_STEP_END" ? 4 : activationZone(e)
    if (zone && use.location && !(zone & use.location)) return false
    if (use.location===8 && typeof use.cardActivation==="boolean"
        && (e.Type==="EFFECT_TYPE_ACTIVATE")!==use.cardActivation) return false
    if (use.idleActivation===true && /TRIGGER_[OF]/.test(e.Type)) return false
    if (use.idleActivation===false && e.Type==="EFFECT_TYPE_IGNITION") return false
    return possibleTiming(e,use)
}

function effectCounters(text, context, uses) {
    if (!context.source || !hasCountLimit(text)) return []
    const effects = registrations(context.source,context.code), parts = segments(text), counters = []
    for (const e of effects) {
        const m = /^(\d+)(?:\s*,\s*(.*))?$/.exec(e.CountLimit || "")
        if (!m || e.id<0 || /NO_TURN_RESET/.test(e.Property) || /DUEL|CHAIN/.test(m[2])) continue
        let shared = !!m[2] && !/EFFECT_COUNT_CODE_SINGLE/.test(m[2])
        if (shared && !/^(?:id\b|\d+\b)/.test(m[2])) continue
        let limit = Number(m[1])
        // 有些卡另在取对象时登记本卡名整回合的总次数，单卡仍只可用一次。
        if (limit===1 && !shared) {
            const flag = /Duel\.GetFlagEffect\(tp,id\)<(\d+)\b/.exec(e.target)
            if (flag && e.target.includes("Duel.RegisterFlagEffect(tp,id,RESET_PHASE+PHASE_END,0,1)")) {
                limit = Number(flag[1])
                shared = true
            }
        }
        if (limit<2) continue
        const part = countPart(text,parts,e,limit)
        if (!part || counters.some(s=>s.start===part.start)) continue
        // 同一效果能响应多个事件，多个注册也只能给同一环记一次。
        const peers = effects.filter(x => x.id===e.id && x!==e && !sameTrigger(x,e))
        let count = 0, unknown = false
        for (const use of uses) {
            if (use.description!==e.id || use.faceUpHint || use.summonOrigins
                || (!shared && (!use.sameInstance || use.fieldReset))
                || (use.activationNegated && /OATH/.test(e.CountLimit))) continue
            if (!countMatches(e,use)) continue
            if (peers.some(x=>countMatches(x,use))) { unknown=true; break }
            ++count
        }
        if (!unknown) counters.push(Object.assign({},part,{count:Math.min(limit,count),limit}))
    }
    return counters
}

// positions 把原文行首映射到可见文档，分隔线、发动标记和自动滚动共用。
function layout(text, active, used, pixelSize = 16, series = [], cards = {}, pendulum = false, reading = false, counters = []) {
    const escape = s => s.replace(/&/g,"&amp;").replace(/</g,"&lt;").replace(/>/g,"&gt;")
    // 链接只包含数字，保留原文字符和效果颜色。
    const links = series.map(escape)
    const targets = Object.create(null)
    const names = Object.keys(cards)
    for (const name of names) targets[escape(name)] = cards[name]
    const positions = {}, dividers = []
    let position = 0
    const spans = used.concat(counters)
    if (active) spans.push(active)
    const html = paragraphs(text, pendulum, spans).map((row, index, rows) => {
        const {line, start, numbered, split, intro} = row
        positions[start] = position
        position += line.length + 1
        const current = active && active.start <= start && start < active.end
        const counter = counters.find(s => s.start<=start && start<s.end)
        const span = current ? active : counter ? (counter.count===counter.limit ? counter : null)
            : used.find(s => s.start <= start && start < s.end)
        const first = span && span.start === start
        const bullet = line.startsWith("●")
        const badge = counter && counter.start===start
        const replace = badge ? numbered : first && (bullet || (!current && /^[①-⑳]/.test(line)))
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
        const indent = badge ? Math.round(pixelSize * (numbered ? 2.25 : 2.45)) + (current ? pixelSize : 0)
            : first && !replace ? pixelSize : -hanging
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
    if (e.Range === undefined && /\bEFFECT_TYPE_FLIP\b/.test(e.Type)) return 4
    // 魔陷从手卡发动时，核心先放入魔陷区，再记录这次卡片发动的位置。
    if (e.Range === undefined && e.Type === "EFFECT_TYPE_ACTIVATE") return activationZones.LOCATION_SZONE
    if (e.Range === undefined && singleTrigger(e)) {
        if (selfSummonTrigger(e)) return activationZones.LOCATION_MZONE
        if (/^EVENT_(?:BATTLE_DESTROYING|BATTLE_START|BATTLE_DAMAGE|BATTLED|BE_BATTLE_TARGET|ATTACK_ANNOUNCE|EQUIP)$/.test(e.Code))
            return activationZones.LOCATION_MZONE
        if (e.Code === "EVENT_TO_GRAVE") return activationZones.LOCATION_GRAVE
        if (e.Code === "EVENT_REMOVE") return activationZones.LOCATION_REMOVED
        if (e.Code === "EVENT_TO_HAND") return activationZones.LOCATION_HAND
        // 破坏、解放后可能改送除外区或额外卡组，不能只按墓地处理。
        if (/^EVENT_(?:DESTROYED|RELEASE|LEAVE_FIELD|BATTLE_DESTROYED|BE_MATERIAL)$/.test(e.Code))
            return 1 | 2 | 16 | 32 | 64
    }
    let mask = 0
    for (const zone of (e.Range || "").split(/\s*[+|]\s*/)) {
        if (!Object.prototype.hasOwnProperty.call(activationZones,zone)) return 0
        mask |= activationZones[zone]
    }
    return mask
}

// 同一处理可以在多个时点分别注册，也可在满足条件时从起动变为快速效果。
// 保留每个注册，后续仍需核对是否指向同一段。
function sameTrigger(a, b) {
    if (!a.Operation || a.Operation !== b.Operation || a.CountLimit !== b.CountLimit || a.id !== b.id
        || a.Range !== b.Range || a.Cost !== b.Cost || a.Category !== b.Category) return false
    if (a.Target !== b.Target && !([a.Code,b.Code].includes("EVENT_BECOME_TARGET")
        && [a.Code,b.Code].includes("EVENT_BE_BATTLE_TARGET"))) return false
    if (a.Type === b.Type) return a.Code && b.Code && a.Code !== b.Code
    const quick = e => e.Type === "EFFECT_TYPE_QUICK_O" && e.Code === "EVENT_FREE_CHAIN"
    return (quick(a) && b.Type === "EFFECT_TYPE_IGNITION") || (quick(b) && a.Type === "EFFECT_TYPE_IGNITION")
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
    if (!/\bEFFECT_FLAG_NO_TURN_RESET\b/.test(e.Property) || !/^LOCATION_(?:MZONE|SZONE|FZONE|PZONE)$/.test(e.Range)) return false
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
    const context = Object.assign({location:link.location || 0, phase:link.phase, chain:link.number,
        cardActivation:link.cardActivation,idleActivation:link.idleActivation}, client.effectContext(link.code,link.description))
    return locate(text, context, link.description, link.selectedOption || 0)
}

// 部分脚本明确注册了公共提示号或复用其他卡的提示号。只给已核对的
// 已用记录读取本卡脚本，不能用外部提示号去读取另一张卡的脚本。
function usageDescription(code, description) {
    return Reviewed.cards[code] && Math.floor(description / 16) !== code ? 0 : description
}

// 只用于核过脚本版本的补充定位。事件限制可以排除不可能的候选，
// 例如主要阶段绝不可能发动伤害步骤限定的效果，反过来则不能推断。
function reviewedCandidate(e, location, use) {
    if (use.earlierSummon && selfSummonTrigger(e)) return false
    if (use.unchangedSinceSummon && e.Code === "EVENT_CHANGE_POS") return false
    if (use.targeted && !/EFFECT_FLAG_CARD_TARGET/.test(e.Property)) return false
    if (use.turnCounter && /GetTurnCounter\(\)==[12]\b/.test(e.condition)
        && !e.condition.includes("GetTurnCounter()=="+use.turnCounter)) return false
    if (e.Code === "EVENT_TO_GRAVE" && use.previousZone && !(use.previousZone & 12)
        && e.condition.includes("IsPreviousLocation(LOCATION_ONFIELD)")) return false
    if (use.triggerType === "response") {
        // 手牌和卡组的非公开诱发、阶段处理也会出现在普通连锁询问中。
        if ((location === 4 || location === 8 || location === 16) && !/^EVENT_PHASE/.test(e.Code)
            && /\bEFFECT_TYPE_TRIGGER_[OF]\b/.test(e.Type)) return false
    } else if (use.triggerType && !e.Type.split(/\s*[+|]\s*/).includes(use.triggerType)) return false
    if (e.Code === "EVENT_ATTACK_ANNOUNCE" && typeof use.directAttack === "boolean") {
        if (e.condition.includes("Duel.GetAttackTarget()==nil") && !use.directAttack) return false
        if (use.directAttack && e.target.includes("local d=Duel.GetAttackTarget()")
            && e.target.includes("return d and a:GetControler()~=d:GetControler()")) return false
    }
    if (location && location !== 4 && /\bEFFECT_TYPE_SINGLE\b/.test(e.Type)
        && /^EVENT_(?:(?:SP|FLIP_)?SUMMON_SUCCESS|FLIP|PRE_DAMAGE_CALCULATE)$/.test(e.Code)) return false
    if (location && e.Code === "EVENT_BE_MATERIAL" && /:IsLocation\(LOCATION_GRAVE\)/.test(e.condition)
        && location !== 16) return false
    const phase = use.phase
    if (!phase) return true
    if (e.Code === "EVENT_PREDRAW" && phase !== 1) return false
    if (/^EVENT_(BATTLE_DESTROYED|BATTLE_DESTROYING|BATTLE_START|BE_BATTLE_TARGET|ATTACK_ANNOUNCE|BATTLE_DAMAGE|PRE_DAMAGE_CALCULATE)$/.test(e.Code)
        && !(phase & 0xf8)) return false
    if (/ph~=PHASE_DAMAGE or Duel.IsDamageCalculated\(\)/.test(e.condition) && phase !== 32) return false
    if (/return Duel.GetCurrentPhase\(\)==PHASE_MAIN1 or Duel.GetCurrentPhase\(\)==PHASE_MAIN2/.test(e.condition)
        && !(phase & 0x104)) return false
    if (/return ph>=PHASE_MAIN1 and ph<=PHASE_MAIN2/.test(e.condition) && (phase<4 || phase>256)) return false
    return true
}

function locate(text, context, description, selectedOption, use) {
    const part = locateByRules(text,context,description,selectedOption,use)
    if (part || !use || !text || !context.source || !Reviewed.cards[context.code]
        || use.faceUpHint || use.summonOrigins || !(description >= 0)) return part
    const effects = registrations(context.source,context.code)
    if (!description && effects.some(e => e.id < 0)) return null
    // 部分脚本把 Stringid 的两个参数写反，实际传入的仍是第一个参数 × 16 加第二个参数。
    for (const e of effects) {
        const reversed = /^aux\.Stringid\((\d+),id\)$/.exec(e.Description)
        if (reversed) e.id = Number(reversed[1])*16 + context.code
    }
    const matches = effects.filter(e => {
        if (e.id !== description || !possibleTiming(e,use) || !reviewedCandidate(e,context.location,use)) return false
        const zone = activationZone(e)
        if (zone && context.location && !(zone & context.location)) return false
        if (typeof use.cardActivation === "boolean" && context.location === 8
            && (e.Type === "EFFECT_TYPE_ACTIVATE") !== use.cardActivation) return false
        if (use.idleActivation === true && /\bEFFECT_TYPE_(TRIGGER_[OF]|FLIP)\b/.test(e.Type)) return false
        if (use.idleActivation === false && e.Type === "EFFECT_TYPE_IGNITION") return false
        return true
    })
    if (!matches.length || !matches.every(e => limitScope(e) === "named"
        || (use.sameInstance && limitScope(e) === "instance"))) return null
    if (use.activationNegated && (matches.some(e => /OATH/.test(e.CountLimit))
        || !/1回合[^。\n]*使用1次/.test(text))) return null
    return Reviewed.resolve(text,segments(text),context,matches,use)
}

function locateByRules(text, context, description, selectedOption, use) {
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
    // 永续魔陷的卡片发动与已表侧存在时的效果发动，经常都没有描述号。
    // 只有连锁前实际观察到放入或翻开这张卡时才按卡片发动处理。
    const timing = use || context
    if (!part && matches.length > 1 && context.location === 8 && typeof timing.cardActivation === "boolean"
        && matches.some(e => e.Type === "EFFECT_TYPE_ACTIVATE"))
        matches = matches.filter(e => (e.Type === "EFFECT_TYPE_ACTIVATE") === timing.cardActivation)
    if (!part && typeof timing.idleActivation === "boolean")
        matches = matches.filter(e => timing.idleActivation
            ? !/\bEFFECT_TYPE_(TRIGGER_[OF]|FLIP)\b/.test(e.Type) && e.Code !== "EVENT_CHAINING"
            : e.Type !== "EFFECT_TYPE_IGNITION")
    if (!part && description && matches.length > 1) matches = matches.filter(e => possibleTiming(e,timing))
    if (!part && description && matches.length > 1 && context.location && matches.every(e => activationZone(e)))
        matches = matches.filter(e => activationZone(e) & context.location)
    if (!matches.length) return null
    if (!part && !description && (parts.length > 1 || (!parts.length && matches.length > 1))) {
        // 无描述号时，无法确定发动区域的候选也不能排除。
        if (!context.location || effects.some(e => e.id < 0)) return null
        if (matches.length > 1) matches = matches.filter(e => possibleTiming(e,use || context))
        if (matches.some(e => !activationZone(e))) return null
        matches = matches.filter(e => activationZone(e) & context.location)
        if (!matches.length || !matches.slice(1).every(e => sameTrigger(matches[0],e))) return null
    }
    if (!part) part = !parts.length ? legacyPart(text, effects)
        : parts.length === 1 && isChoice(parts[0]) ? parts[0] : bestPart(parts, matches, context.hint)
    if (!part && matches.length > 1 && matches.every(e => sameTrigger(matches[0],e) || e === matches[0])) {
        // 一次诱发可以注册多个事件。只接受同一行明确并列写出的时点。
        const events = matches.map(e => e.Code)
        const combined = events.includes("EVENT_SUMMON_SUCCESS") && events.includes("EVENT_SPSUMMON_SUCCESS")
            ? /召唤·特殊召唤/ : events.includes("EVENT_BE_BATTLE_TARGET") && events.includes("EVENT_CHAINING")
            ? /成为攻击·效果的对象/ : null
        if (combined && events.length === 2) {
            const rows = parts.filter(p => combined.test(p.text.split("发动")[0]) && /发动/.test(p.text))
            if (rows.length === 1 && matches.some(e => score(e,rows[0],context.hint) >= 3)) part = rows[0]
        }
    }
    if (!part && parts.length && matches.every(e => e === matches[0] || sameTrigger(matches[0],e))) {
        const mapped = matches.map(e => limitedPart(text,parts,effects,e,context.hint)
            || registeredPart(parts,e,context.hint))
        if (mapped.every(p => p === mapped[0])) part = mapped[0]
    }
    if (!part && !parts.length) part = legacyLimit(text,effects,matches,context.hint)
    if (!part) return null
    const choice = isChoice(part)
    if (use) {
        // 「使用」与「发动」次数的处理不同。发动被无效时只保留明确消耗的使用次数。
        if (use.activationNegated && !/1回合[^。\n]*使用1次/.test(text)) return null
        // 各选项独立计次时只标记选中的 ●，否则整个注册共用一次机会。
        if (choice && /以下效果1回合各能(?:选择|使用)1次/.test(part.text.split("\n")[0]))
            return branch
        if (!matches.every(e => /^1(?:\s*,|$)/.test(e.CountLimit || "") && !/DUEL|CHAIN/.test(e.CountLimit))) return null
        if (/同一连锁上最多1次/.test(part.text) && !/回合1次/.test(part.text)) return null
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
    if (/^EVENT_PHASE\s*\+\s*PHASE_BATTLE$/.test(e.Code)) return link.phase === 0x80
    if (/^EVENT_PHASE\s*\+\s*PHASE_BATTLE_START$/.test(e.Code)) return link.phase === 8
    if (/^EVENT_PHASE\s*\+\s*PHASE_DRAW$/.test(e.Code)) return link.phase === 1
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
    if (/墓地的这张卡|这张卡在墓地|把这张卡从墓地|包含这张卡的自己墓地/.test(before)) return 16
    if (/除外状态的这张卡|除外的这张卡/.test(before)) return 32
    return 0
}

function limitedPart(text, parts, effects, effect, hint) {
    const scope = limitScope(effect)
    if (!scope) return null
    const named = []
    if (scope === "named" && effects.length === 1 && parts.length === 1
        && /这个卡名的效果1回合只能使用1次/.test(text) && /才能发动/.test(parts[0].text)
        && !effect.fusionSummon && !isChoice(parts[0])) return parts[0]
    const pattern = /(?:^|[的，。])([①-⑳]+)的(?:怪兽|灵摆)?效果1回合(?:只能使用1次|各能使用1次|只能有1次使用其中任意1个)/g
    let m
    while ((m = pattern.exec(text))) named.push(...m[1].split(""))
    const activation = effect.Type === "EFFECT_TYPE_ACTIVATE" && !!effect.Operation
        && (/1回合只能发动1张/.test(text) || named.includes("①"))
    const activatedFirst = named.includes("①") && effects.some(x => x.Type === "EFFECT_TYPE_ACTIVATE"
        && x.Operation && limitScope(x)==="named")
    const candidates = parts.filter(p => {
        const line = p.text
        if (p.zone === "pendulum" && effect.Range !== "LOCATION_PZONE"
            || p.zone === "monster" && effect.Range === "LOCATION_PZONE") return false
        if (activation) return /^①[：:]/.test(line)
        if (activatedFirst && line[0]==="①" && effect.Range==="LOCATION_GRAVE") return false
        if (!/发动/.test(line) || isChoice(p)) return false
        if (scope === "instance") return /^(?:[①-⑳][：:]|●(?:[^：。]+：)?)1回合1次[，、]/.test(line)
        return named.includes(line[0]) && !/^[①-⑳][：:]1回合1次/.test(line)
    })
    const zone = activationZone(effect)
    const compatible = candidates.filter(p => {
        const origin = explicitOrigin(p.text)
        return !origin || !!(origin & zone)
    })
    if (!compatible.length) return null
    if (compatible.length > 1 && /:RemoveOverlayCard\(/.test(effect.cost)) {
        const cost = compatible.filter(p => /超量素材.*取除/.test(p.text.split("发动")[0]))
        if (cost.length === 1) return cost[0]
    }
    if (compatible.length > 1 && effect.Cost) {
        const costs = compatible.filter(p => {
            const before = p.text.split("发动")[0]
            if (/:GetMutualLinkedGroupCount\(\)\s*==\s*0/.test(effect.cost)) return /不在互相连接状态/.test(before)
            if (/:GetMutualLinkedGroupCount\(\)\s*>\s*0/.test(effect.cost)) return /把互相连接状态/.test(before)
            if (/Card\.IsDiscardable|Duel\.DiscardHand\(/.test(effect.cost)) return /丢弃1张手卡/.test(before)
            if (/:IsAbleToGraveAsCost\(/.test(effect.cost)) return /这张卡送去墓地/.test(before)
            return false
        })
        if (costs.length === 1) return costs[0]
    }
    const others = effects.filter(e => e !== effect && !sameTrigger(effect,e) && limitScope(e) === scope
        && !(effect.Range === "LOCATION_MZONE" && e.Range === "LOCATION_PZONE")
        && !(e.Type === "EFFECT_TYPE_ACTIVATE" && (/1回合只能发动1张/.test(text)
            || activatedFirst && effect.Range==="LOCATION_GRAVE")))
    if (zone === 4 && effect.Type === "EFFECT_TYPE_IGNITION" && others.every(e => e.Type !== effect.Type
        || activationZone(e) && zone && !(zone & activationZone(e)))) {
        const main = compatible.filter(p=>/自己主要阶段/.test(p.text.split("发动")[0]))
        if (main.length === 1 && !effect.fusionSummon) return main[0]
    }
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
        if (other && rest.length === 1) {
            if (score(effect,rest[0],hint) >= 3) return rest[0]
            const before = rest[0].text.split("发动")[0]
            if (effect.Type === "EFFECT_TYPE_IGNITION" && /TRIGGER/.test(others[0].Type)
                && /(?:时|的场合|阶段)[，才发]/.test(other.text.split("。")[0])
                && !/时[，才]|的场合才|阶段|对方回合/.test(before) && /才能$/.test(before)
                && !effect.fusionSummon && !parts.some(p => p.grants || isChoice(p))) return rest[0]
        }
    }
    if (compatible.length !== 1) return null
    const part = compatible[0]
    // 归属唯一，或同名多个效果分别在不同位置发动。未声明区域的注册也保留为候选。
    if (!others.length || activation) return part
    // 根据装备怪兽等条件分开的脚本共用一个编号和次数，整段一起计次。
    if (scope === "named" && /以下效果发动。\n●/.test(part.text)
        && others.some(e => e.CountLimit === effect.CountLimit && e.Type === effect.Type)
        && others.every(e => e.CountLimit === effect.CountLimit || (zone && activationZone(e) && !(zone & activationZone(e))))) return part
    const origin = explicitOrigin(part.text)
    if (origin && others.every(e => activationZone(e) && !(origin & activationZone(e)))) return part
    return null
}

const treatmentCues = [
    [/\bCATEGORY_SUMMON\b|\bDuel\.Summon\(/, /怪兽的?召唤|上级召唤|进行1次召唤/],
    [/\bCATEGORY_POSITION\b|\bDuel\.ChangePosition\(/, /表示形式|变成(?:表侧|里侧|攻击|守备)|改成(?:表侧|里侧)/],
    [/\bDuel\.MoveToField\(/, /放置/],
    [/\bDuel\.MoveSequence\(/, /移动/],
    [/\bDuel\.SwapSequence\(/, /交换位置/],
    [/:CopyEffect\(/, /得到.*效果/],
    [/\bDuel\.Overlay\(/, /超量素材/],
    [/\bDuel\.AnnounceType\(/, /宣言卡的种类/],
    [/\bDuel\.AnnounceRace\(/, /宣言.*种族/],
    [/\bDuel\.DiscardDeck\(|\bCATEGORY_DECKDES\b/, /卡组上面.*送去墓地/],
    [/\bEFFECT_(?:EXTRA_ATTACK(?:_MONSTER)?|ATTACK_ALL)\b/, /攻击/],
    [/\bEFFECT_(?:SWAP_AD|SET_ATTACK_FINAL|SET_DEFENSE_FINAL)\b/, /攻击力|攻守/],
    [/\bEFFECT_(?:INDESTRUCTABLE_EFFECT|INDESTRUCTABLE_BATTLE)\b/, /不会被.*破坏/],
    [/\bEFFECT_CANNOT_BE_EFFECT_TARGET\b/, /不会成为.*对象/],
    [/\bEFFECT_IMMUNE_EFFECT\b/, /不受.*效果/],
    [/\bEFFECT_CANNOT_ACTIVATE\b/, /不能.*发动/],
    [/\bEFFECT_ADD_TYPE\b/, /当作.*使用/],
    [/\bEFFECT_CHANGE_RACE\b/, /种族/],
    [/\bEFFECT_CHANGE_CODE\b/, /卡名/]
]

function registeredPart(parts, e, hint) {
    const scope = limitScope(e)
    if (!scope || (e.fusionSummon && e.Operation)) return null
    const zone = activationZone(e)
    const trigger = /\bEFFECT_TYPE_FLIP\b/.test(e.Type) ? "EVENT_FLIP"
        : (e.Code || "").split(/\W+/).find(key => Object.prototype.hasOwnProperty.call(triggerCues,key))
    const pool = parts.filter(p => {
        if (isChoice(p) || (p.zone === "pendulum" && !(zone & 8))
            || (p.zone === "monster" && e.Range === "LOCATION_PZONE")) return false
        const before = p.text.split(/发动[。（，]|发动1次/)[0]
        if (before === p.text && e.Type !== "EFFECT_TYPE_ACTIVATE" && !/^●/.test(p.text)) return false
        if (e.Type === "EFFECT_TYPE_IGNITION" && /^●攻击表示：/.test(p.text) && /\bIsDefensePos\(/.test(e.condition)) return false
        if (e.Type === "EFFECT_TYPE_IGNITION" && /^●守备表示：/.test(p.text) && /\bIsAttackPos\(/.test(e.condition)) return false
        const origin = explicitOrigin(p.text)
        if (origin && zone && !(origin & zone)) return false
        if (e.Type === "EFFECT_TYPE_IGNITION" && !/自己主要阶段/.test(before)
            && /对方回合|发动时|召唤.*(?:时|的场合)|被.*(?:破坏|送去墓地)的场合|结束阶段|准备阶段|移动的场合/.test(before)) return false
        return !trigger || triggerCues[trigger].test(before)
    })
    if (!pool.length) return null
    const unique = tests => {
        const found = pool.filter(tests)
        return found.length === 1 ? found[0] : null
    }
    if (e.Type === "EFFECT_TYPE_ACTIVATE" && (e.Operation || e.Target))
        return unique(p => /^①[：:](?:作为)?这张卡(?:的发动时|发动后)/.test(p.text))
    if (zone === 4 || zone === 16) {
        const byZone = unique(p => /在哪里存在.*以下效果发动.*以下效果1回合各能使用1次/.test(p.text))
        if (byZone) {
            const rows = byZone.text.split("\n")
            const branch = rows.findIndex(x => x.startsWith(zone === 4 ? "●场上：" : "●墓地："))
            if (branch > 0) return branchAt(byZone,rows,branch-1)
        }
    }
    if (e.Code === "EVENT_TO_HAND" && singleTrigger(e)) {
        const deck = /:IsPreviousLocation\(LOCATION_DECK\)/.test(e.condition)
        const grave = /:IsPreviousLocation\(LOCATION_GRAVE\)/.test(e.condition)
        if (deck !== grave && !/\bnot\s+\S+:IsPreviousLocation/.test(e.condition))
            return unique(p => (deck ? /从(?:自己)?卡组加入手卡/ : /从(?:自己)?墓地加入手卡/).test(p.text.split("发动")[0]))
    }
    if (/:(?:IsAttackPos|IsDefensePos)\(/.test(e.condition)) {
        const stance = unique(p => /^●(?:攻击|守备)表示：/.test(p.text) && score(e,p,hint) >= 3)
        if (stance) return stance
    }
    if (singleTrigger(e)) {
        const own = unique(p => {
            const before = p.text.split("发动")[0]
            if (e.Code === "EVENT_DESTROYED") return /这张卡被[^，。]*破坏/.test(before)
            if (e.Code === "EVENT_TO_GRAVE") return /这张卡(?:被|从|作为|送去)[^，。]*墓地的场合/.test(before)
            if (selfSummonTrigger(e)) return /这张卡(?:从[^，。]{1,8})?(?:特殊|融合|反转|连接|同调|超量|仪式|召唤·特殊)?召唤(?:成功)?(?:时|的场合)/.test(before)
            return false
        })
        if (own) return own
    }
    if (trigger && pool.length === 1) return pool[0]
    if (scope === "instance") {
        const once = unique(p => /(?:对方|自己)回合1次，|才能发动1次|阶段1次，/.test(p.text))
        if (once) return once
    }
    const result = p => {
        const i = p.text.search(/发动[。（，]|发动1次/)
        return i >= 0 ? p.text.slice(i+2) : /^●/.test(p.text) ? p.text : ""
    }
    const evidence = treatmentCues.filter(rule => rule[0].test((e.Category || "")+" "+e.body))
    const action = unique(p => evidence.some(rule => rule[1].test(result(p))))
    if (action) return action
    if (hint && hint.length >= 4) {
        const race = hint.match(/[一-龥]{1,4}族(?=·)/)?.[0]?.replace(/^把/,"")
        const exact = unique(p => result(p).includes(hint) || race && result(p).includes(race) && /特殊召唤/.test(result(p)))
        if (exact) return exact
    }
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
