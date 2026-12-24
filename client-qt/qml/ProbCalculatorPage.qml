import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

// 主计算器：卡位编辑、抽卡设置、手动表达式/条件构建器、精确/蒙特卡洛计算与结果。
Item {
    id: page
    objectName: "probabilityCalculatorPage"
    property var slots: []          // [{ name, count }]
    property var sharedSlots: []    // 由 ProbabilityTools 注入，供其他工具页读取
    signal slotsModified(var list)
    property string conditionText: ""
    property string mode: "manual"  // manual | builder
    property var builderRoot: ({ type: "and", children: [] })
    property int draws: 5
    property bool autoIncrement: false
    property int prosperityX: 0
    property int prosperitySlot: -1
    property int desiresTimes: 0
    property int desiresSlot: -1
    property string resultText: ""
    property string resultDetail: ""
    property string resultMethod: ""
    property string errorText: ""
    property var lastResult: null
    property var pendingKind: ""
    property string pendingCondition: ""
    property int nextPid: 1
    property int pickerIndex: -1
    property string pickerTerm: ""
    property bool pickerOpen: false
    readonly property var pickerResults: {
        if (!pickerOpen) return []
        const term = pickerTerm
        let rows = []
        try { rows = term ? client.search(term) : [] } catch (e) { rows = [] }
        const out = []
        for (const r of rows) { if (out.length >= 8) break; if (r && r.name) out.push(r.name) }
        return out
    }

    readonly property var namedSlots: {
        const out = []
        for (let i = 0; i < slots.length; i++) if (slots[i].name && slots[i].count > 0) out.push({ index: i, name: slots[i].name, count: slots[i].count })
        return out
    }
    readonly property int totalCards: { let t = 0; for (let i = 0; i < slots.length; ++i) t += Number(slots[i].count) || 0; return t }

    function errorMessage(message) { errorText = message; resultText = ""; resultDetail = "" }
    function clearResult() { resultText = ""; resultDetail = ""; resultMethod = ""; errorText = ""; lastResult = null }

    function validSlots() {
        const out = []
        for (let i = 0; i < slots.length; ++i) out.push({ name: String(slots[i].name || "").trim(), count: Number(slots[i].count) || 0 })
        return out
    }
    function commitSlots(next) { slots = next; slotsModified(next) }
    function adoptShared(list) {
        if (!list) return
        // 共享值来自父级；内容相同则不打断当前编辑，避免输入过程中被回写覆盖。
        if (JSON.stringify(list) === JSON.stringify(slots)) return
        slots = list
    }
    function ensureSlotCount(n) {
        const next = slots.slice()
        while (next.length < n) next.push({ name: "", count: 0 })
        commitSlots(next)
    }
    function addSlot() {
        if (slots.length >= 50) { errorMessage("卡位最多 50 个"); return }
        commitSlots(slots.concat([{ name: "", count: 0 }]))
    }
    function removeSlot(i) { const next = slots.slice(); next.splice(i, 1); commitSlots(next) }
    function setSlotName(i, name) { const next = slots.slice(); next[i] = Object.assign({}, next[i], { name: name.trim() }); commitSlots(next) }
    function setSlotCount(i, count) { const next = slots.slice(); next[i] = Object.assign({}, next[i], { count: Math.max(0, Number(count) || 0) }); commitSlots(next) }
    function importCurrentDeck() {
        const data = client.deckEditor.data
        if (!data || !data.main || !data.main.length) { errorMessage("当前卡组为空，请先在首页选择或编辑卡组"); return }
        const order = [], counts = {}
        for (const code of data.main) {
            const info = client.cardInfo(code)
            const name = info && info.name ? info.name : String(code)
            if (!counts[name]) { counts[name] = 0; order.push(name) }
            counts[name]++
        }
        const next = order.map(name => ({ name, count: counts[name] }))
        commitSlots(next)
        clearResult()
        syncPotSlots()
    }
    function pickCardName(cardName) {
        if (pickerIndex >= 0) setSlotName(pickerIndex, String(cardName))
        pickerOpen = false
    }
    function resetSlots() { commitSlots([{ name: "", count: 0 }, { name: "", count: 0 }, { name: "", count: 0 }]); clearResult(); syncPotSlots() }
    function syncPotSlots() {
        if (prosperitySlot >= 0 && (!slots[prosperitySlot] || !slots[prosperitySlot].name || !slots[prosperitySlot].count)) prosperitySlot = -1
        if (desiresSlot >= 0 && (!slots[desiresSlot] || !slots[desiresSlot].name || !slots[desiresSlot].count)) desiresSlot = -1
    }

    // ---------- 条件构建器（节点树操作） ----------
    function newSingle() {
        const name = namedSlots.length ? namedSlots[0].name : ""
        return { type: "single", pid: nextPid++, cards: [{ name: name, operator: "+" }], symbol: "gt", num: "0" }
    }
    function newGroup() { return { type: "and", pid: nextPid++, drawX: 0, children: [] } }
    function cloneTree(node) {
        if (node.type === "single") {
            const cards = []
            for (const c of node.cards || []) cards.push({ name: c.name || "", operator: c.operator || "+" })
            return { type: "single", pid: node.pid, cards: cards, symbol: node.symbol || "gt", num: node.num || "0" }
        }
        const children = []
        for (const ch of node.children || []) children.push(cloneTree(ch))
        return { type: "group", pid: node.pid, operator: node.operator || "and", drawX: Number(node.drawX) || 0, children: children }
    }
    function updateBuilder(mutator) {
        const root = cloneTree(builderRoot)
        mutator(root)
        builderRoot = root
        nodeProbs = []
    }
    function updateNode(pid, mutator) {
        updateBuilder(root => {
            const n = findNode(root, pid)
            if (n) mutator(n)
        })
    }
    function removeNode(pid) {
        updateBuilder(root => { removeFromTree(root, pid) })
    }
    function removeFromTree(parent, pid) {
        for (let i = 0; i < (parent.children || []).length; ++i) {
            if (parent.children[i].pid === pid) { parent.children.splice(i, 1); return true }
            if (removeFromTree(parent.children[i], pid)) return true
        }
        return false
    }
    function findNode(root, pid) {
        if (root.pid === pid) return root
        for (const ch of root.children || []) { const hit = findNode(ch, pid); if (hit) return hit }
        return null
    }
    function builderExpr(node) {
        if (node.type === "single") {
            const cards = node.cards || []
            if (!cards.length) throw new Error("条件构建器中有未选择卡名的条件")
            let ops = cards.map((c, i) => i === 0 ? "+" : (c.operator || "+"))
            if (ops.includes("/")) {
                const terms = []; let cur = []
                for (let i = 0; i < cards.length; ++i) {
                    if (i === 0 || ops[i] !== "/") { if (cur.length) terms.push(cur); cur = [cards[i].name] }
                    else cur.push(cards[i].name)
                }
                if (cur.length) terms.push(cur)
                return "(" + terms.map(t => t.length > 1 ? "(" + t.map(n => n + " >= 1").join(" || ") + ")" : t[0] + " >= 1").join(" && ") + ")"
            }
            const mapped = { gt: ">", eq: "==", lt: "<", neq: "!=", gte: ">=", lte: "<=" }
            return "(" + cards.map((c, i) => i === 0 ? c.name : (c.operator || "+") + " " + c.name).join(" ") + ") " + (mapped[node.symbol] || ">") + " " + (node.num || "0")
        }
        const parts = []
        for (const ch of node.children || []) parts.push(builderExpr(ch))
        if (parts.length > 1) return "(" + parts.join((node.operator || "and") === "or" ? " || " : " && ") + ")"
        return parts.length ? parts[0] : "(1 == 0)"
    }
    function builderPreview() { try { return builderCondition() || "（空）" } catch (e) { return "（" + e.message + "）" } }
    function builderCondition() {
        if (!builderRoot.children || !builderRoot.children.length) return ""
        return builderExpr(builderRoot)
    }
    function compiledCondition() {
        if (mode === "builder") {
            const expr = builderCondition()
            if (!expr) throw new Error("请先在条件构建器中添加条件")
            return expr
        }
        const text = conditionText.trim()
        if (!text) throw new Error("请输入逻辑判断条件")
        return text
    }
    function toEngineTree(node) {
        if (node.type === "single") {
            return { type: "single", cards: (node.cards || []).map(c => ({ name: c.name || "", operator: c.operator || "+" })), symbol: node.symbol || "gt", num: node.num || "0" }
        }
        const op = node.operator || "and"
        return { type: op === "or" ? "or" : "and", drawX: Number(node.drawX) || 0, children: (node.children || []).map(toEngineTree) }
    }
    function builderPayload() {
        // 引擎按卡位名解析 single 节点中的卡名，并把 drawX 作为条件组的额外抽卡数。
        return mode === "builder" ? toEngineTree(builderRoot) : null
    }

    function switchMode(next) {
        if (next === mode) return
        if (next === "builder") {
            const expr = conditionText.trim()
            if (expr) {
                try {
                    let tree = parseManual(expr)
                    // 构建器根节点必须是条件组，这样才可继续追加条件/条件组。
                    if (tree.type === "single") tree = { type: "group", operator: "and", drawX: 0, pid: nextPid++, children: [tree] }
                    builderRoot = tree
                } catch (e) { errorMessage("手动条件转换失败：" + e.message); return }
            } else if (!builderRoot.children || !builderRoot.children.length) {
                builderRoot = { type: "group", operator: "and", drawX: 0, pid: nextPid++, children: [newSingle()] }
            }
        } else {
            try { const expr = builderCondition(); if (expr) conditionText = expr } catch (e) {}
        }
        mode = next
        clearResult()
    }
    // 把常见的手动表达式（卡名 \u2265/\u2264/>/</==/!= 数字，&& || ! 括号）解析为树；不支持的算术直接抛错。
    function parseManual(source) {
        let s = String(source).trim()
        if (!s) throw new Error("空的条件")
        // 用卡位名替换为占位符，避免卡名里的空格/符号干扰分词
        const names = namedSlots.map(x => x.name).sort((a, b) => b.length - a.length)
        const map = {}
        let idx = 0
        for (const n of names) { if (!n || map[n]) continue; const token = "__c" + (idx++) + "__"; map[token] = n; s = s.split(n).join(token) }
        const tokenRe = /\s*(>=|<=|==|!=|&&|\|\||[()!<>+\-*/%]|[A-Za-z0-9_]+)\s*/g
        const tokens = []
        let m, last = 0
        while ((m = tokenRe.exec(s)) !== null) {
            if (m.index !== last) throw new Error("无法识别的字符：" + s.slice(last, m.index).trim())
            tokens.push(m[1]); last = tokenRe.lastIndex
        }
        if (last < s.length && s.slice(last).trim()) throw new Error("无法识别的字符：" + s.slice(last).trim())
        const name = t => map[t] || t
        let pos = 0
        const peek = () => tokens[pos]
        function parseOr() { let l = parseAnd(); while (peek() === "||") { pos++; l = group("or", l, parseAnd()) } return l }
        function parseAnd() { let l = parseNot(); while (peek() === "&&") { pos++; l = group("and", l, parseNot()) } return l }
        function parseNot() { if (peek() === "!") throw new Error("条件构建器暂不支持逻辑非（!），请改用“未抽到”条件或手动表达式"); return parsePrimary() }
        function parsePrimary() {
            if (peek() === "(") { pos++; const e = parseOr(); if (peek() !== ")") throw new Error("缺少右括号"); pos++; return e }
            // 比较：左侧是卡名或卡名 + 卡名 的组合（用 +、/），右侧是数字
            const cards = []
            let tok = peek()
            if (tok === undefined) throw new Error("条件不完整")
            if (/^__c\d+__$/.test(tok)) {
                pos++
                cards.push({ name: name(tok), operator: "+" })
                while (peek() === "+" || peek() === "/") {
                    let op = peek(); pos++
                    // 若下一个是数字或另一变量……这里简化：加号/斜杠后必须是卡名
                    const next = peek()
                    if (!next || !/^__c\d+__$/.test(next)) throw new Error("组合简写右侧需为卡名")
                    pos++
                    cards.push({ name: name(next), operator: op })
                }
            } else if (/^[A-Za-z]+$/.test(tok || "")) {
                // 变量字母 a/b/c… 映射到卡位名
                pos++; cards.push({ name: name(tok), operator: "+" })
            } else throw new Error("无法解析条件：" + tok)
            const symbol = peek()
            const symbols = { ">": "gt", "<": "lt", "==": "eq", "!=": "neq", ">=": "gte", "<=": "lte" }
            if (!(symbol in symbols)) throw new Error("比较运算的左侧需为卡名，右侧需为数字")
            pos++
            const num = peek()
            if (!/^\d+$/.test(num || "")) throw new Error("预期数字，但得到 " + num)
            pos++
            return { type: "single", pid: nextPid++, cards: cards, symbol: symbols[symbol], num: num }
        }
        function group(op, a, b) {
            if (op === "and" || op === "or") { const kids = []; for (const n of [a, b]) { if (n.type === "group" && n.operator === op) kids.push(...n.children); else kids.push(n) } return { type: "group", pid: nextPid++, operator: op, drawX: 0, children: kids } }
            return { type: "group", pid: nextPid++, operator: op, drawX: 0, children: [a, b] }
        }
        const tree = parseOr()
        if (pos < tokens.length) throw new Error("无法解析的剩余内容：" + tokens.slice(pos).join(" "))
        return tree
    }

    function run(kind) {
        clearResult()
        let condition = ""
        try { condition = compiledCondition() } catch (e) { errorMessage(e.message); return }
        if (Number(draws) <= 0) { errorMessage("抽卡数必须大于0！"); return }
        if (totalCards <= 0) { errorMessage("卡组中至少要有1张卡！"); return }
        if (Number(draws) > totalCards) { errorMessage("抽卡数不能超过卡组总数！"); return }
        const tree = mode === "builder" ? builderPayload() : null
        // JSON 往返确保 QML 对象可安全传入 C++（去掉不可枚举属性）
        const payload = tree ? JSON.parse(JSON.stringify(tree)) : null
        const slotsForEngine = validSlots()
        pendingKind = kind
        pendingCondition = condition
        const r = kind === "monteCarlo"
            ? client.probability.calculateMonteCarlo(slotsForEngine, Number(draws), condition, payload || ({}), prosperityX, prosperitySlot, desiresTimes, desiresSlot, 1000000)
            : client.probability.calculateExact(slotsForEngine, Number(draws), condition, payload || ({}), prosperityX, prosperitySlot, desiresTimes, desiresSlot)
        if (!r.ok) { pendingKind = ""; errorMessage(r.error || "计算失败"); return }
        if (r.pending) { resultText = kind === "monteCarlo" ? "Montecarlo 模拟中…" : "精确计算中…" }
    }
    function applyResult(res) {
        if (!res.ok) { errorMessage(res.error || "计算失败"); return }
        lastResult = res
        resultMethod = res.method || ""
        resultText = res.probabilityText || (Number(res.probability).toFixed(2) + "%")
        const lines = []
        lines.push("满足条件的组合数 / 有效样本：" + res.valid)
        lines.push("总组合数 / 总样本：" + res.total)
        if (res.method) lines.push("计算方式：" + res.method)
        resultDetail = lines.join("\n")
        if (autoIncrement) draws = Number(draws) + 1
        if (mode === "builder" && res.nodeProbs && res.nodeProbs.length) nodeProbs = res.nodeProbs
        else nodeProbs = []
        saveRecord(res)
    }
    property var nodeProbs: []
    function saveRecord(res) {
        const cards = []
        for (const s of validSlots()) cards.push({ name: s.name || "未命名", count: s.count })
        const conditionUsed = pendingCondition || (mode === "builder" ? builderCondition() : conditionText.trim())
        const record = {
            probability: res.probability,
            probabilityText: res.probabilityText,
            valid: String(res.valid),
            total: String(totalCards),
            draws: String(draws),
            totalCombinations: String(res.total),
            condition: conditionUsed,
            method: res.method || "",
            cards: cards
        }
        client.probability.addRecord(record)
    }
    function nodeProbability(pid) {
        if (!nodeProbs || !nodeProbs.length) return "—"
        if (pid === builderRoot.pid) return ""
        // 引擎 nodeProbs 按 C++ 先序序号存储；QML 侧 pid 也是先序分配，直接以先序列表定位。
        const order = []
        ;(function walk(n) { order.push(n.pid); for (const ch of n.children || []) walk(ch) })(builderRoot)
        const idx = order.indexOf(pid)
        if (idx < 0 || idx >= nodeProbs.length) return "—"
        return Number(nodeProbs[idx]).toFixed(2) + "%"
    }

    onSharedSlotsChanged: adoptShared(sharedSlots)
    Component.onCompleted: adoptShared(sharedSlots)

    Connections {
        target: client.probability
        function onCalculationFinished(kind, result) {
            if (kind === "exact" || kind === "monteCarlo") {
                pendingKind = ""
                applyResult(result)
            }
        }
    }

    // ---------- UI ----------
    ScrollView {
        id: scroll
        anchors.fill: parent
        anchors.margins: 6
        clip: true
        contentWidth: availableWidth
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
        ColumnLayout {
            width: scroll.availableWidth - 8
            spacing: 12
            // 顶部操作条
            RowLayout {
                Layout.fillWidth: true; spacing: 8
                Label { text: "主计算器"; color: Theme.text; font.pixelSize: 18; font.bold: true }
                Item { Layout.fillWidth: true }
                UiButton { objectName: "calcImportDeck"; text: "导入当前卡组"; outlined: true; onClicked: page.importCurrentDeck() }
                UiButton { objectName: "calcAddSlot"; text: "添加卡位"; outlined: true; onClicked: page.addSlot(); enabled: page.slots.length < 50 }
                UiButton { objectName: "calcReset"; text: "清空"; outlined: true; onClicked: page.resetSlots() }
            }
            // 卡位表
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: slotsColumn.implicitHeight + 24
                color: Qt.alpha("#14213d", 0.64); radius: 6; border.color: Qt.alpha(Theme.own, 0.12)
                ColumnLayout {
                    id: slotsColumn
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 10
                    spacing: 6
                    RowLayout {
                        spacing: 8
                        Label { text: "卡位"; color: Theme.secondary; font.pixelSize: 13; font.bold: true; Layout.preferredWidth: 52 }
                        Label { text: "数量"; color: Theme.secondary; font.pixelSize: 13; font.bold: true; Layout.preferredWidth: 72 }
                        Label { text: "卡名（可选卡库检索或自定义）"; color: Theme.secondary; font.pixelSize: 13; font.bold: true; Layout.fillWidth: true }
                        Item { Layout.preferredWidth: 34 }
                    }
                    Repeater {
                        model: page.slots
                        delegate: RowLayout {
                            required property var modelData
                            required property int index
                            spacing: 8
                            Label { text: String.fromCharCode(65 + (index < 26 ? index : 0)) + (index >= 26 ? String.fromCharCode(65 + index - 26) : ""); color: Theme.muted; font.pixelSize: 13; Layout.preferredWidth: 52 }
                            TextField {
                                objectName: "calcCount" + index
                                Layout.preferredWidth: 72; implicitHeight: 30
                                text: String(modelData.count > 0 ? modelData.count : "")
                                placeholderText: "0"; placeholderTextColor: Theme.muted; color: Theme.text
                                validator: IntValidator { bottom: 0; top: 999 }
                                selectByMouse: true; font.pixelSize: 13
                                background: Rectangle { radius: 4; color: Theme.input; border.color: parent.activeFocus ? Theme.accent(Window.window) : Theme.border }
                                onTextEdited: page.setSlotCount(index, text)
                            }
                            TextField {
                                id: nameField
                                objectName: "calcName" + index
                                Layout.fillWidth: true; implicitHeight: 30
                                text: modelData.name || ""
                                placeholderText: "未命名卡位（不会参与变量替换）"; placeholderTextColor: Theme.muted; color: Theme.text
                                selectByMouse: true; font.pixelSize: 13
                                background: Rectangle { radius: 4; color: Theme.input; border.color: parent.activeFocus ? Theme.accent(Window.window) : Theme.border }
                                onEditingFinished: page.setSlotName(index, text)
                                onTextEdited: { if (text.trim() !== (modelData.name || "")) page.setSlotName(index, text); page.pickerIndex = index; page.pickerTerm = text; page.pickerOpen = page.pickerOpen }
                            }
                            UiButton {
                                objectName: "calcPick" + index
                                text: "卡库"; outlined: true
                                onClicked: { page.pickerIndex = index; page.pickerTerm = (modelData.name || "").trim(); page.pickerOpen = !page.pickerOpen }
                            }
                            IconAction { symbol: "close"; text: "移除卡位"; implicitWidth: 30; implicitHeight: 30; iconSize: 13; onClicked: { page.removeSlot(index); page.syncPotSlots() } }
                        }
                    }
                }
            }
            // 抽卡设置
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: drawSettings.implicitHeight + 24
                color: Qt.alpha("#14213d", 0.64); radius: 6; border.color: Qt.alpha(Theme.own, 0.12)
                RowLayout {
                    id: drawSettings
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 12
                    spacing: 14
                    Label { text: "卡组总数"; color: Theme.muted; font.pixelSize: 13 }
                    Label { objectName: "calcDeckTotal"; text: String(page.totalCards); color: Theme.text; font.pixelSize: 15; font.bold: true }
                    Label { text: "抽卡数"; color: Theme.muted; font.pixelSize: 13 }
                    TextField {
                        objectName: "calcDraws"; Layout.preferredWidth: 64; implicitHeight: 30
                        text: String(page.draws); color: Theme.text; selectByMouse: true; font.pixelSize: 13
                        validator: IntValidator { bottom: 1; top: 999 }
                        background: Rectangle { radius: 4; color: Theme.input; border.color: parent.activeFocus ? Theme.accent(Window.window) : Theme.border }
                        onTextEdited: page.draws = Number(text) || 0
                    }
                    OptionSwitch { objectName: "calcAutoIncrement"; text: "后攻+1（每次计算后抽卡数 +1）"; checked: page.autoIncrement; onToggled: page.autoIncrement = checked; Layout.fillWidth: false; Layout.preferredWidth: implicitWidth; compact: true }
                    Item { Layout.fillWidth: true }
                }
            }
            // 金谦/强贪
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: potRow.implicitHeight + 24
                color: Qt.alpha("#14213d", 0.64); radius: 6; border.color: Qt.alpha(Theme.own, 0.12)
                RowLayout {
                    id: potRow
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 12
                    spacing: 10
                    Label { text: "金谦壶"; color: Theme.secondary; font.pixelSize: 13; font.bold: true }
                    ComboBox {
                        objectName: "calcProsperityX"; Layout.preferredWidth: 96; implicitHeight: 30
                        model: ["不使用", "翻 3 张", "翻 6 张"]
                        currentIndex: page.prosperityX === 3 ? 1 : page.prosperityX === 6 ? 2 : 0
                        onActivated: page.prosperityX = currentIndex === 1 ? 3 : currentIndex === 2 ? 6 : 0
                    }
                    ComboBox {
                        objectName: "calcProsperitySlot"; Layout.preferredWidth: 150; implicitHeight: 30
                        model: ["卡位：未设置"].concat(page.namedSlots.map(s => { const i = page.slots.indexOf(s); return "" + (i + 1) + ". " + s.name + " ×" + s.count }))
                        currentIndex: page.namedSlots.findIndex(s => s.index === page.prosperitySlot) + 1
                        onActivated: page.prosperitySlot = currentIndex <= 0 ? -1 : page.namedSlots[currentIndex - 1].index
                    }
                    Label { text: "强贪壶"; color: Theme.secondary; font.pixelSize: 13; font.bold: true; Layout.leftMargin: 10 }
                    ComboBox {
                        objectName: "calcDesiresTimes"; Layout.preferredWidth: 96; implicitHeight: 30
                        model: ["不使用", "1 次", "2 次", "3 次"]
                        currentIndex: page.desiresTimes
                        onActivated: page.desiresTimes = currentIndex
                    }
                    ComboBox {
                        objectName: "calcDesiresSlot"; Layout.preferredWidth: 150; implicitHeight: 30
                        model: ["卡位：未设置"].concat(page.namedSlots.map(s => { const i = page.slots.indexOf(s); return "" + (i + 1) + ". " + s.name + " ×" + s.count }))
                        currentIndex: page.namedSlots.findIndex(s => s.index === page.desiresSlot) + 1
                        onActivated: page.desiresSlot = currentIndex <= 0 ? -1 : page.namedSlots[currentIndex - 1].index
                    }
                    Item { Layout.fillWidth: true }
                }
            }
            // 条件输入
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: condBlock.implicitHeight + 24
                color: Qt.alpha("#14213d", 0.64); radius: 6; border.color: Qt.alpha(Theme.own, 0.12)
                ColumnLayout {
                    id: condBlock
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 12
                    spacing: 8
                    RowLayout {
                        spacing: 8
                        Label { text: "逻辑条件"; color: Theme.secondary; font.pixelSize: 13; font.bold: true }
                        UiButton { objectName: "calcModeManual"; text: "手动表达式"; outlined: true; checked: page.mode === "manual"; onClicked: page.switchMode("manual") }
                        UiButton { objectName: "calcModeBuilder"; text: "条件构建器"; outlined: true; checked: page.mode === "builder"; onClicked: page.switchMode("builder") }
                        Item { Layout.fillWidth: true }
                        Label { color: Theme.muted; font.pixelSize: 12; text: "变量 a..z, aa.. 对应各卡位；也可直接写卡名；a+b/c 表示抽到 a 且抽到(b 或 c)" }
                    }
                    TextArea {
                        id: manualArea
                        objectName: "calcCondition"
                        visible: page.mode === "manual"
                        Layout.fillWidth: true; Layout.preferredHeight: 76
                        text: page.conditionText
                        color: Theme.text; placeholderText: "例如：a >= 1 && b >= 1 或 灰流丽 >= 1 && 增殖的G >= 1"
                        placeholderTextColor: Theme.muted; font.pixelSize: 14; selectByMouse: true; wrapMode: TextEdit.Wrap
                        background: Rectangle { radius: 4; color: Theme.input; border.width: 1; border.color: manualArea.activeFocus ? Theme.accent(Window.window) : Theme.border }
                        onTextChanged: if (text !== page.conditionText) page.conditionText = text
                    }
                    // 条件构建器树
                    ColumnLayout {
                        visible: page.mode === "builder"
                        Layout.fillWidth: true
                        spacing: 8
                        Repeater {
                            model: page.builderRoot.children ? page.builderRoot.children : []
                            delegate: Loader {
                                id: nodeLoader
                                required property var modelData
                                required property int index
                                Layout.fillWidth: true
                                property var node: modelData
                                objectName: "builderNode-" + index
                                sourceComponent: modelData.type === "single" ? singleComp : groupComp
                            }
                        }
                        RowLayout {
                            spacing: 8
                            UiButton { objectName: "builderAddGroup"; text: "添加条件组"; outlined: true; onClicked: page.updateBuilder(root => { root.children.push({ type: "group", operator: "and", drawX: 0, pid: page.nextPid++, children: [] }) }) }
                            UiButton { objectName: "builderAddSingle"; text: "添加条件"; outlined: true; onClicked: page.updateBuilder(root => { root.children.push(page.newSingle()) }) }
                            Item { Layout.fillWidth: true }
                        }
                        Label { color: Theme.muted; font.pixelSize: 12;
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            text: "预览：" + page.builderPreview()
                        }
                    }
                }
            }
            // 计算操作
            RowLayout {
                Layout.fillWidth: true; spacing: 10
                UiButton { objectName: "calcExact"; text: "精确计算"; primary: true; enabled: !client.probability.busy; onClicked: page.run("exact") }
                UiButton { objectName: "calcMonteCarlo"; text: "快速估算（Montecarlo）"; outlined: true; enabled: !client.probability.busy; onClicked: page.run("monteCarlo") }
                UiButton { objectName: "calcCancel"; text: "取消计算"; outlined: true; visible: client.probability.busy; onClicked: client.probability.cancel() }
                Item { Layout.fillWidth: true }
                Label { color: Theme.muted; font.pixelSize: 12; visible: client.probability.busy; text: "进度 " + client.probability.progress + "%" }
            }
            // 结果
            Rectangle {
                Layout.fillWidth: true
                visible: page.errorText !== "" || page.resultText !== ""
                implicitHeight: resultBox.implicitHeight + 28
                radius: 6; color: Qt.alpha("#14213d", 0.8); border.color: Qt.alpha(page.errorText !== "" ? Theme.error : Theme.own, 0.4)
                ColumnLayout {
                    id: resultBox
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 14
                    spacing: 8
                    Label { visible: page.errorText !== ""; objectName: "calcError"; text: page.errorText; color: Theme.error; font.pixelSize: 13; wrapMode: Text.Wrap; Layout.fillWidth: true }
                    Label { visible: page.resultText !== ""; text: "概率"; color: Theme.muted; font.pixelSize: 13 }
                    Label { visible: page.resultText !== ""; objectName: "calcProbability"; text: page.resultText; color: Theme.own; font.pixelSize: 26; font.bold: true }
                    Text {
                        visible: page.resultDetail !== ""; objectName: "calcDetail"
                        text: page.resultDetail; color: Theme.secondary; font.pixelSize: 13; lineHeight: 1.3
                        textFormat: Text.PlainText
                    }
                }
            }
            Item { Layout.preferredHeight: 12 }
        }
    }


    // 卡库检索候选（浮动于卡位表下方）
    Rectangle {
        visible: page.pickerOpen
        z: 50
        anchors.right: parent.right; anchors.rightMargin: 18
        anchors.top: parent.top; anchors.topMargin: 176
        width: 320
        height: pickerList.implicitHeight + 16
        radius: 6; color: Qt.alpha("#16223e", 0.98); border.color: Qt.alpha(Theme.own, 0.45)
        ColumnLayout {
            id: pickerList
            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 8
            spacing: 2
            Label { text: "卡库检索“" + page.pickerTerm + "”（点选填入卡位 " + (page.pickerIndex + 1) + "）"; color: Theme.secondary; font.pixelSize: 12; Layout.fillWidth: true; elide: Text.ElideRight }
            Repeater {
                model: page.pickerResults
                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true; implicitHeight: 28; radius: 3
                    color: pickHover.hovered ? Qt.alpha(Theme.own, 0.2) : "transparent"
                    HoverHandler { id: pickHover }
                    Label { anchors.left: parent.left; anchors.leftMargin: 6; anchors.verticalCenter: parent.verticalCenter; text: modelData; color: Theme.text; font.pixelSize: 13; elide: Text.ElideRight; width: parent.width - 12 }
                    MouseArea { anchors.fill: parent; onClicked: page.pickCardName(modelData) }
                }
            }
            Label { visible: page.pickerResults.length === 0; text: page.pickerTerm ? "未找到匹配卡片；可直接手动输入卡名" : "输入卡名关键字以检索卡库；也可直接手动输入"; color: Theme.muted; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true }
            RowLayout {
                spacing: 6
                Item { Layout.fillWidth: true }
                UiButton { text: "收起"; outlined: true; onClicked: page.pickerOpen = false }
            }
        }
    }

    // ---------- 构建器子组件 ----------
    Component {
        id: singleComp
        Rectangle {
            id: singleCard
            property var node: parent ? parent.node : null
            Layout.fillWidth: true
            implicitHeight: singleCol.implicitHeight + 16
            radius: 5
            color: Qt.alpha("#16223e", 0.9)
            border.color: Qt.alpha(Theme.own, 0.28)
            ColumnLayout {
                id: singleCol
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 8
                spacing: 6
                RowLayout {
                    spacing: 8
                    Label { text: "条件"; color: Theme.secondary; font.pixelSize: 13; font.bold: true }
                    Item { Layout.fillWidth: true }
                    Label {
                        objectName: "builderBadge-" + singleCard.node.pid
                        visible: page.nodeProbs.length > 0 && singleCard.node.pid !== page.builderRoot.pid
                        text: "该条件独立成立概率 " + page.nodeProbability(singleCard.node.pid)
                        color: Theme.own; font.pixelSize: 12
                        Rectangle { anchors.fill: parent; anchors.margins: -4; radius: 3; color: Qt.alpha(Theme.own, 0.08); z: -1 }
                    }
                    IconAction { symbol: "close"; text: "删除条件"; implicitWidth: 28; implicitHeight: 28; iconSize: 12; onClicked: page.removeNode(singleCard.node.pid) }
                }
                RowLayout {
                    spacing: 6
                    Repeater {
                        model: singleCard.node.cards || []
                        delegate: RowLayout {
                            spacing: 4
                            ComboBox {
                                visible: index > 0
                                Layout.preferredWidth: 86; implicitHeight: 28
                                model: ["+ 且", "/ 或"]
                                currentIndex: modelData.operator === "/" ? 1 : 0
                                onActivated: page.updateNode(singleCard.node.pid, n => { if (n.cards[index]) n.cards[index].operator = currentIndex === 1 ? "/" : "+" })
                            }
                            TextField {
                                Layout.preferredWidth: 150; implicitHeight: 28
                                text: modelData.name || ""; color: Theme.text; font.pixelSize: 13
                                placeholderText: "卡名（同卡位）"; placeholderTextColor: Theme.muted
                                background: Rectangle { radius: 4; color: Theme.input; border.color: parent.activeFocus ? Theme.accent(Window.window) : Theme.border }
                                onEditingFinished: page.updateNode(singleCard.node.pid, n => { if (n.cards[index]) n.cards[index].name = text.trim() })
                            }
                            IconAction {
                                visible: (singleCard.node.cards || []).length > 1
                                symbol: "close"; text: "移除"; implicitWidth: 24; implicitHeight: 24; iconSize: 11
                                onClicked: page.updateNode(singleCard.node.pid, n => { n.cards.splice(index, 1) })
                            }
                        }
                    }
                    IconAction { symbol: "new"; text: "添加卡名"; implicitWidth: 28; implicitHeight: 28; iconSize: 13; onClicked: page.updateNode(singleCard.node.pid, n => { n.cards.push({ name: page.namedSlots.length ? page.namedSlots[0].name : "", operator: "+" }) }) }
                    Label { text: "至少满足"; color: Theme.muted; font.pixelSize: 12 }
                    ComboBox {
                        Layout.preferredWidth: 68; implicitHeight: 28
                        model: [">", ">=", "<", "<=", "==", "!="]
                        currentIndex: { const m = { gt: 0, gte: 1, lt: 2, lte: 3, eq: 4, neq: 5 }; return m[singleCard.node.symbol] === undefined ? 0 : m[singleCard.node.symbol] }
                        onActivated: page.updateNode(singleCard.node.pid, n => { n.symbol = ["gt", "gte", "lt", "lte", "eq", "neq"][currentIndex] })
                    }
                    TextField {
                        Layout.preferredWidth: 46; implicitHeight: 28
                        text: singleCard.node.num || "0"; color: Theme.text; font.pixelSize: 13
                        validator: IntValidator { bottom: 0; top: 999 }
                        background: Rectangle { radius: 4; color: Theme.input; border.color: parent.activeFocus ? Theme.accent(Window.window) : Theme.border }
                        onEditingFinished: page.updateNode(singleCard.node.pid, n => { n.num = text.trim() || "0" })
                    }
                }
            }
        }
    }
    Component {
        id: groupComp
        Rectangle {
            id: groupCard
            property var node: parent ? parent.node : null
            Layout.fillWidth: true
            implicitHeight: groupCol.implicitHeight + 16
            radius: 5
            color: Qt.alpha("#101d36", 0.9)
            border.color: Qt.alpha(Theme.secondary, 0.28)
            ColumnLayout {
                id: groupCol
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 8
                spacing: 6
                RowLayout {
                    spacing: 6
                    Label { text: "条件组"; color: Theme.secondary; font.pixelSize: 13; font.bold: true }
                    ComboBox {
                        objectName: "builderGroupOp-" + groupCard.node.pid
                        Layout.preferredWidth: 92; implicitHeight: 28
                        model: ["全部满足 AND", "任一满足 OR"]
                        currentIndex: groupCard.node.operator === "or" ? 1 : 0
                        onActivated: page.updateNode(groupCard.node.pid, n => { n.operator = currentIndex === 1 ? "or" : "and" })
                    }
                    Label { text: "本组额外抽"; color: Theme.muted; font.pixelSize: 12 }
                    TextField {
                        objectName: "builderGroupDrawX-" + groupCard.node.pid
                        Layout.preferredWidth: 46; implicitHeight: 28
                        text: String(groupCard.node.drawX || 0); color: Theme.text; font.pixelSize: 13
                        validator: IntValidator { bottom: 0; top: 99 }
                        background: Rectangle { radius: 4; color: Theme.input; border.color: parent.activeFocus ? Theme.accent(Window.window) : Theme.border }
                        onTextEdited: page.updateNode(groupCard.node.pid, n => { n.drawX = Math.max(0, Number(text) || 0) })
                    }
                    Label { text: "张（0 = 沿用父组或起手）"; color: Theme.muted; font.pixelSize: 12 }
                    Item { Layout.fillWidth: true }
                    Label {
                        objectName: "builderBadge-" + groupCard.node.pid
                        visible: page.nodeProbs.length > 0 && groupCard.node.pid !== page.builderRoot.pid
                        text: "本组成立概率 " + page.nodeProbability(groupCard.node.pid)
                        color: Theme.own; font.pixelSize: 12
                        Rectangle { anchors.fill: parent; anchors.margins: -4; radius: 3; color: Qt.alpha(Theme.own, 0.08); z: -1 }
                    }
                    IconAction { symbol: "close"; text: "删除条件组"; implicitWidth: 28; implicitHeight: 28; iconSize: 12; onClicked: page.removeNode(groupCard.node.pid) }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: 14
                    spacing: 6
                    Repeater {
                        model: groupCard.node.children || []
                        delegate: Loader {
                            id: childLoader
                            required property var modelData
                            required property int index
                            Layout.fillWidth: true
                            property var node: modelData
                            objectName: "builderNode-" + groupCard.node.pid + "-" + index
                            sourceComponent: modelData.type === "single" ? singleComp : groupComp
                        }
                    }
                    RowLayout {
                        spacing: 8
                        UiButton { text: "添加条件"; outlined: true; onClicked: page.updateNode(groupCard.node.pid, n => { n.children.push(page.newSingle()) }) }
                        UiButton { text: "添加子组"; outlined: true; onClicked: page.updateNode(groupCard.node.pid, n => { n.children.push({ type: "group", operator: "and", drawX: 0, pid: page.nextPid++, children: [] }) }) }
                        Item { Layout.fillWidth: true }
                    }
                    Label { visible: (groupCard.node.children || []).length === 0; text: "空条件组：请添加条件；空组在求值时按“不成立”处理。"; color: Theme.muted; font.pixelSize: 12 }
                }
            }
        }
    }
}
