// 只读当前资源。执行的是仓库中的界面定位代码，Lua 脚本始终作为字符串处理。
import { existsSync, readFileSync, readdirSync, writeFileSync, statSync } from 'node:fs'
import { join } from 'node:path'
import { DatabaseSync } from 'node:sqlite'
import { compileFunction } from 'node:vm'
import { parseArgs } from 'node:util'

const { values: args } = parseArgs({options: {
    resources: {type:'string', default:'build/sideraygo-portable/resources'},
    output: {type:'string', default:'build/effect-audit.json'},
    compare: {type:'string'}, check: {type:'boolean'}, replay: {type:'boolean'}
}})
if (args.check && !args.compare) throw Error('--check 需要指定 --compare 基线')
const read = file => readFileSync(file,'utf8').replace(/^\uFEFF/,'')
const json = file => JSON.parse(read(file))
const reviewed = compileFunction(read(new URL('../client-qt/qml/ReviewedEffects.js',import.meta.url))+
    '\nreturn {cards,resolve,matchesVersion}')()
const rules = read(new URL('../client-qt/qml/EffectText.js',import.meta.url))
    .replace(/^\.import "ReviewedEffects\.js" as Reviewed\s*/, '')
const {locate, registrations, segments, isChoice, score, effectCounters} = compileFunction(rules +
    '\nreturn {locate, registrations, segments, isChoice, score, effectCounters}', ['Reviewed'])(reviewed)

const root = args.resources
const active = json(join(root,'active.json'))
const base = join(root,'versions',active.snapshot)
const extra = join(root,'super-pre',active.superPreSnapshot,'expansions')
const folders = [join(extra,'script'),join(base,'script')]
if (args.replay) folders.unshift(join(root,'replay-scripts',active.replaySnapshot,'expansions','script'))
const scripts = new Map()
for (const folder of folders.reverse()) {
    for (const name of readdirSync(folder)) {
        if (/^c\d+\.lua$/.test(name)) scripts.set(name,join(folder,name))
    }
}
const cards = new Map()
const hints = Array.from({length:16},(_,i)=>'str'+(i+1))
const expansions = readdirSync(extra).filter(name=>name.endsWith('.cdb')).sort()
for (const path of [join(base,'cards.cdb'),...expansions.map(name=>join(extra,name))]) {
    const db = new DatabaseSync(path,{readOnly:true})
    try {
        const query = 'SELECT d.id,alias,name,desc,'+hints.join(',')+' FROM datas d JOIN texts t ON d.id=t.id'
        for (const card of db.prepare(query).iterate()) cards.set(card.id,card)
    } finally { db.close() }
}

// 默认输入只取注册可确定的信息。补充场景在 inspect 中显式指定并写入 tests，
// 变更场景后需把同一份输入交给新旧定位器复核，不能直接把新增命中数当成修复数。
function samples(e) {
    const zones = {DECK:1,HAND:2,MZONE:4,SZONE:8,FZONE:8,PZONE:8,GRAVE:16,REMOVED:32,EXTRA:64}
    const single = /\bEFFECT_TYPE_SINGLE\b/.test(e.Type)
    const event = {EVENT_TO_GRAVE:16,EVENT_TO_HAND:2,EVENT_REMOVE:32,EVENT_SUMMON_SUCCESS:4,
        EVENT_FLIP_SUMMON_SUCCESS:4,EVENT_SPSUMMON_SUCCESS:4,EVENT_DESTROYED:16,EVENT_RELEASE:16,
        EVENT_BE_MATERIAL:16,EVENT_LEAVE_FIELD:16,EVENT_BATTLE_DESTROYED:16,EVENT_BATTLE_DESTROYING:4,
        EVENT_BATTLE_START:4,EVENT_BATTLED:4,EVENT_BE_BATTLE_TARGET:4,EVENT_ATTACK_ANNOUNCE:4,
        EVENT_EQUIP:4,EVENT_BATTLE_DAMAGE:4}
    const locations = e.Range ? e.Range.split(/\s*[+|]\s*/).flatMap(z=>
        z==='LOCATION_ONFIELD' ? [4,8] : [zones[z.replace(/^LOCATION_/,'')] || 0])
        : [e.Type==='EFFECT_TYPE_ACTIVATE' ? 8 : /\bEFFECT_TYPE_FLIP\b/.test(e.Type) ? 4 : single ? event[e.Code] || 0 : 0]
    const phase = e.Type==='EFFECT_TYPE_IGNITION' ? 4 : /PHASE_END$/.test(e.Code) ? 512
        : /PHASE_STANDBY$/.test(e.Code) ? 2 : /PHASE_BATTLE$/.test(e.Code) ? 128
        : /PHASE_BATTLE_START$/.test(e.Code) ? 8 : /PHASE_DRAW$/.test(e.Code) ? 1 : 0
    const chain = e.Type==='EFFECT_TYPE_IGNITION' ? 1 : e.Code==='EVENT_CHAINING' ? 2 : 0
    return [...new Set(locations)].map(location=>({location,phase,chain,
        cardActivation:location===8 ? e.Type==='EFFECT_TYPE_ACTIVATE' : undefined}))
}

function inspect(card, source, text, effects, parts, e) {
    const code = card.id, hint = e.id > 0 ? card[hints[e.id%16]] || '' : ''
    const options = parts.some(p=>isChoice(p) && /以下效果1回合各能(?:选择|使用)1次/.test(p.text))
    const attackDirections = code===7541475 && e.Code==='EVENT_BATTLE_CONFIRM'
    const inputs = samples(e).flatMap(s => attackDirections ? [{...s,ownTurn:true},{...s,ownTurn:false}] : [s])
    const tests = inputs.map(({location,phase,chain,cardActivation,ownTurn})=>{
        const context = {code,source,hint,location}, use = {sameInstance:true,phase,chain,cardActivation,ownTurn}
        const wireDescription = code===13302026 && e.Description==='aux.Stringid(1,id)' ? 16+code : undefined
        const find = selected => locate(text,context,wireDescription ?? e.id,selected,use)
        // 只有本地玩家选过主阶段操作或连锁选项时才有这条证据，单独统计。
        let span = find(0)
        if (!span && reviewed.cards[code]) {
            if (e.Code==='EVENT_PRE_DAMAGE_CALCULATE' && /\bEFFECT_TYPE_SINGLE\b/.test(e.Type))
                context.location = location = 4
            if (e.Code==='EVENT_PREDRAW') phase = 1
            if (/return Duel.GetCurrentPhase\(\)==PHASE_MAIN1 or Duel.GetCurrentPhase\(\)==PHASE_MAIN2/.test(e.condition))
                phase = 4
            if (/ph~=PHASE_DAMAGE or Duel.IsDamageCalculated\(\)/.test(e.condition)) phase = 32
            use.phase = phase
            span = find(0)
        }
        if (!span && reviewed.cards[code]) {
            if (/GetTurnPlayer\(\)~=tp|GetTurnPlayer\(\)==1-tp|GetAttacker\(\):IsControler\(1-tp\)/.test(e.condition))
                use.ownTurn = false
            else if (e.Type==='EFFECT_TYPE_IGNITION' || /GetTurnPlayer\(\)==tp/.test(e.condition)
                || /GetAttacker\(\)/.test(e.condition) && /:IsControler\(tp\)/.test(e.condition))
                use.ownTurn = true
            if (use.ownTurn!==undefined) {
                span = find(0)
                if (!span) delete use.ownTurn
            }
        }
        if (!span && (e.Type==='EFFECT_TYPE_IGNITION' || /\bEFFECT_TYPE_TRIGGER_[OF]\b/.test(e.Type))) {
            use.idleActivation = e.Type==='EFFECT_TYPE_IGNITION'
            span = find(0)
            if (!span) delete use.idleActivation
        }
        const label = p => (text.slice(0,p.start).split('\n').length)+'行 '+(p.text.match(/^[①-⑳●]/)?.[0] || '无编号')
        // 模拟本地确认单个诱发、选择诱发顺序或响应连锁。自动处理时没有该信号。
        if (!span && reviewed.cards[code] && [4,8,16].includes(location) && e.Code!=='EVENT_PREDRAW') {
            const trigger = /^EVENT_PHASE/.test(e.Code) ? 'response' : e.Type.match(/\bEFFECT_TYPE_TRIGGER_[OF]\b/)?.[0]
            if (trigger || /EFFECT_TYPE_QUICK_/.test(e.Type)) {
                use.triggerType = trigger || 'response'
                span = find(0)
                if (!span) delete use.triggerType
            }
        }
        // 指定可复现的协议场景。移动、召唤和攻击记录均为模拟输入，不能由描述号推定。
        if (!span && reviewed.cards[code]) {
            if ((code===35035985 || code===59123194) && e.Code==='EVENT_SPSUMMON_SUCCESS'
                || code===98596596 && e.Code==='EVENT_TO_GRAVE') use.phase = phase = 4
            if (code===15173384 && e.Code==='EVENT_DESTROYED' && location===16) use.previousZone=2
            if ((code===15173384 || code===77590412) && /EFFECT_FLAG_CARD_TARGET/.test(e.Property)) use.targeted=true
            if (code===77565204) use.turnCounter=Number(e.condition.match(/GetTurnCounter\(\)==([12])/)?.[1])
            if (code===1855886) use.banishCost=!!e.Cost
            if (code===55312487) use.releaseCost=true
            if (code===79663524 && /SUMMON_SUCCESS$/.test(e.Code)) use.unchangedSinceSummon=true
            if (code===35035985 && e.Code==='EVENT_BATTLE_START' || code===61391302 && e.Code==='EVENT_BATTLE_DESTROYING'
                || code===79663524 && e.Code==='EVENT_CHANGE_POS') {
                context.location = location = 4
                use.earlierSummon = true
            }
            if (e.Code==='EVENT_ATTACK_ANNOUNCE' && e.condition.includes('Duel.GetAttackTarget()==nil')) use.directAttack=true
            if (code===65892310) use.previousZone=e.condition.includes('IsPreviousLocation(LOCATION_GRAVE)') ? 16 : 64
            if (code===76722334) {
                use.previousZone = ['EVENT_REMOVE','EVENT_TO_GRAVE'].includes(e.Code) ? 132 : 4
                use.moveReason = e.Code==='EVENT_RELEASE' ? 2 : e.Code==='EVENT_BE_MATERIAL' ? 0x80008 : 0x80
            }
            if (code===24087580 || code===97692972) {
                if (e.Code==='EVENT_DESTROYED') context.location = location = 64
                if (e.Code==='EVENT_SPSUMMON_SUCCESS') use.previousZone=2
            }
            span = find(0)
        }
        const branches = []
        if (!span && options) {
            for (let i=0;i<16;i++) {
                const p = find(code*16+i)
                if (p) branches.push([i,label(p)])
            }
        }
        return {location,phase,chain,cardActivation,idleActivation:use.idleActivation,ownTurn:use.ownTurn,triggerType:use.triggerType,
            wireDescription,directAttack:use.directAttack,previousZone:use.previousZone,moveReason:use.moveReason,earlierSummon:use.earlierSummon,
            targeted:use.targeted,turnCounter:use.turnCounter,banishCost:use.banishCost,releaseCost:use.releaseCost,
            unchangedSinceSummon:use.unchangedSinceSummon,
            hit:span ? label(span) : '',start:span?.start,end:span?.end,branches}
    })
    const found = new Set(tests.map(t=>JSON.stringify([t.hit,t.start,t.end])))
    const hit = attackDirections && tests.every(t=>t.hit) ? tests.map(t=>t.hit).join(' / ') : found.size===1 ? tests[0].hit : ''
    let reason = ''
    if (!hit) {
        if (found.size>1) reason='不同区域结果不一致'
        else if (tests.some(t=>t.branches.length)) reason='依赖选项提示'
        else if (e.id && Math.floor(e.id/16)!==code) reason='通用或动态描述号'
        else if (!parts.length) reason='无编号旧卡文'
        else if (effects.filter(x=>x.id===e.id).length>1) reason='描述号重复或缺省'
        else if (!e.id && !tests[0].location) reason='发动位置不确定'
        else if (parts.every(p=>score(e,p,hint)<3)) reason='动作或时点证据不足'
        else reason='存在多段候选或其他限制'
    }
    return {code,name:card.name,description:e.id,range:e.Range,event:e.Code,type:e.Type,
        operation:e.Operation,limit:e.CountLimit,hit,reason,tests}
}

// 多次上限单列，避免改变原先每回合一次的统计口径。逐个注册模拟从零到用完，
// 同一张卡的多个触发时点都要能正确累加，也要核对另一张同名卡能否共享次数。
function inspectCounter(card,source,text,e,limit,shared) {
    const context = {code:card.id,source}
    const tests = samples(e).map(sample=>{
        const use = {...sample,sameInstance:true,description:e.id}
        if (e.Code==='EVENT_DAMAGE_STEP_END' && !use.location) use.location=4
        if (/\bEFFECT_TYPE_TRIGGER_[OF]\b/.test(e.Type)) use.idleActivation=false
        const read = uses=>effectCounters(text,context,uses).filter(c=>c.limit===limit)
        const start = read([use]).find(c=>c.count===1)?.start
        const value = uses=>read(uses).find(c=>c.start===start)?.count
        const counts = Array.from({length:limit+1},(_,i)=>value(Array(i).fill(use)))
        const other = value([{...use,sameInstance:false}])
        return {use,start,counts,other,ok:counts.every((n,i)=>n===i) && other===(shared?1:0)}
    })
    return {code:card.id,name:card.name,description:e.id,event:e.Code,operation:e.Operation,
        limit,shared,tests,ok:tests.every(t=>t.ok)}
}

const rows = [], review = [], outdated = [], counters = []
let alternate = 0, missing = 0, registrationsTotal = 0
for (const [code,card] of cards) {
    if (code!==5405695 && card.alias && Math.abs(code-card.alias)<20) {alternate++;continue}
    const file = scripts.get('c'+code+'.lua')
    const text = (card.desc || '').replace(/\r\n?/g,'\n')
    if (!file || statSync(file).size>256*1024) {
        missing++
        if (text.includes('1回合')) review.push({code,name:card.name,reason:'缺少可读脚本'})
        continue
    }
    const source = read(file), effects = registrations(source,code), parts = segments(text)
    if (reviewed.cards[code] && !reviewed.matchesVersion(code,text,source))
        outdated.push({code,name:card.name})
    registrationsTotal += effects.length
    if (text.includes('1回合') && !effects.some(e=>e.CountLimit))
        review.push({code,name:card.name,reason:'卡文提及回合但未解析出限次发动注册'})
    for (const e of effects) {
        const fixed = parseInt(e.CountLimit,10)
        const flag = e.target.match(/Duel\.GetFlagEffect\(tp,id\)<(\d+)\b/)
        const limit = fixed===1 && flag && e.target.includes('Duel.RegisterFlagEffect(tp,id,RESET_PHASE+PHASE_END,0,1)')
            ? Number(flag[1]) : fixed
        if (limit>=2 && limit<=99 && !/DUEL|CHAIN/.test(e.CountLimit) && !/NO_TURN_RESET/.test(e.Property)) {
            const shared = fixed===1 || e.CountLimit.includes(',') && !e.CountLimit.includes('EFFECT_COUNT_CODE_SINGLE')
            counters.push(inspectCounter(card,source,text,e,limit,shared))
        }
        if (!/^1(?:\s*,|$)/.test(e.CountLimit) || /DUEL|CHAIN/.test(e.CountLimit) || /NO_TURN_RESET/.test(e.Property)) continue
        rows.push(inspect(card,source,text,effects,parts,e))
    }
}
if (!rows.length) throw Error('没有可审计的注册，请检查快照')
const unresolved = rows.filter(r=>!r.hit)
const distinct = list => new Set(list.map(r=>r.code)).size
const summary = {cards:cards.size,alternate,missing,registrationsTotal,limited:rows.length,
    counterCards:distinct(counters),counterRegistrations:counters.length,counterFailures:counters.filter(c=>!c.ok).length,
    needsCommand:rows.filter(r=>r.hit && r.tests.some(t=>t.idleActivation!==undefined || t.triggerType)).length,
    originals:distinct(rows),mapped:rows.length-unresolved.length,unresolved:unresolved.length,
    affected:distinct(unresolved),review:review.length}
const reasons = {}
for (const r of unresolved) reasons[r.reason]=(reasons[r.reason] || 0)+1
const changes = []
if (args.compare) {
    const previous = json(args.compare)
    if (previous.replay!==!!args.replay) throw Error('不能混用普通脚本与录像覆盖脚本基线')
    // 不依赖其他效果的注册顺序；完全相同的重复注册按出现次序配对。
    const key = r=>JSON.stringify([r.code,r.description,r.range,r.type,r.event,r.operation,r.limit])
    const old = new Map()
    for (const row of previous.rows) {
        if (!old.has(key(row))) old.set(key(row),[])
        old.get(key(row)).push(row)
    }
    for (const row of rows) {
        const was = old.get(key(row))?.shift()
        if (!was && row.hit) continue
        if (was && was.hit===row.hit) {
            if (row.hit && was.tests?.[0]?.start!==undefined && (was.tests[0].start!==row.tests[0].start
                || was.tests[0].end!==row.tests[0].end))
                changes.push({code:row.code,name:row.name,description:row.description,kind:'区间变化',
                    from:[was.tests[0].start,was.tests[0].end],to:[row.tests[0].start,row.tests[0].end]})
            continue
        }
        changes.push({code:row.code,name:row.name,description:row.description,from:was?.hit||'',to:row.hit,
            kind:!was?'新增待查':!row.hit?'失去定位':!was.hit?'新增定位':'位置变化'})
    }
    for (const group of old.values()) for (const row of group)
        changes.push({code:row.code,name:row.name,description:row.description,kind:'注册消失或变化'})
    const oldReview = new Set(previous.review.map(r=>r.code))
    for (const row of review) if (!oldReview.has(row.code)) changes.push({...row,kind:'新增待复核'})
}
const report = {snapshot:active.snapshot,superPre:active.superPreSnapshot,replay:!!args.replay,
    replaySnapshot:args.replay ? active.replaySnapshot : undefined,summary,reasons,changes,review,outdated,counters,rows}
writeFileSync(args.output,JSON.stringify(report,null,1)+'\n')
console.log(args.output,summary,reasons)
if (args.compare) {
    const counts = {}
    for (const change of changes) counts[change.kind]=(counts[change.kind]||0)+1
    console.log('对比结果',counts)
    if (args.check && (summary.counterFailures || changes.some(change=>change.kind!=='新增定位'))) process.exitCode=1
}
