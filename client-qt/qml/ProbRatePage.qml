import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

// 上手率分析：单卡 / 卡牌组合两种模式，扫投入数量 0..15 画曲线并反向求解。
Item {
    id: page
    objectName: "handRatePage"
    property var sharedSlots: []
    property string mode: "single"  // single | combo
    property string targetCard: ""
    property int deckTotal: 40
    property int draws: 5
    property real targetPercent: 90
    property string axisMode: "target" // target | linked
    property int targetRow: 0
    property var comboRows: []      // [{op:"+"|"/", name, base}]
    property var result: null
    property string errorText: ""
    property int nextRowId: 1
    readonly property var mainCards: { const out = []; for (const s of sharedSlots) if (s.name && Number(s.count) > 0) out.push({ name: s.name, count: Number(s.count) }); return out }
    readonly property int totalFromSlots: { let t = 0; for (const s of sharedSlots) t += Number(s.count) || 0; return t }

    function refreshFromSlots() {
        const cards = mainCards
        if (!targetCard || !cards.some(c => c.name === targetCard)) targetCard = cards.length ? cards[0].name : ""
        const rows = []
        for (let i = 0; i < comboRows.length; ++i) {
            const row = Object.assign({}, comboRows[i])
            if (!row.name || !cards.some(c => c.name === row.name)) row.name = cards.length ? cards[Math.min(i, cards.length - 1)].name : row.name
            rows.push(row)
        }
        comboRows = rows
        if (totalFromSlots > 0) deckTotal = totalFromSlots
        draws = 5
    }
    function addRow() {
        if (comboRows.length >= 8) { errorText = "组合最多 8 行"; return }
        const cards = mainCards
        const used = comboRows.map(r => r.name)
        const pick = cards.find(c => !used.includes(c.name)) || cards[0] || { name: "", count: 3 }
        comboRows = comboRows.concat([{ id: nextRowId++, op: "+", name: pick.name, base: pick.count || 3 }])
    }
    function updateRow(i, patch) { const next = comboRows.slice(); next[i] = Object.assign({}, next[i], patch); comboRows = next }
    function removeRow(i) { const next = comboRows.slice(); next.splice(i, 1); comboRows = next; if (targetRow >= next.length) targetRow = Math.max(0, next.length - 1) }
    function analyze() {
        errorText = ""; result = null
        if (!(deckTotal >= 1) || !(draws >= 1) || draws > deckTotal || !(targetPercent > 0 && targetPercent <= 100)) { errorText = "输入不合法：请检查卡组总数 / 起手数 / 目标概率（1–100）"; return }
        let r
        if (mode === "single") {
            if (!targetCard) { errorText = "请选择目标卡（先在主计算器填写卡名与数量）"; return }
            r = client.probability.analyzeHandRateSingle(Number(deckTotal), Number(draws), Number(targetPercent))
        } else {
            if (!comboRows.length) { errorText = "请先添加组合卡行"; return }
            for (const row of comboRows) if (!row.name) { errorText = "存在未选择卡名的组合行"; return }
            const rows = comboRows.map(row => ({ op: row.op || "+", name: row.name, base: Number(row.base) || 0 }))
            r = client.probability.analyzeHandRateCombo(rows, Number(deckTotal), Number(draws), Number(targetPercent), axisMode === "linked", targetRow)
        }
        if (!r.ok) { errorText = r.error || "分析失败"; return }
        result = r
    }

    ScrollView {
        id: scroll
        anchors.fill: parent; anchors.margins: 6
        clip: true
        contentWidth: availableWidth
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
        ColumnLayout {
            width: scroll.availableWidth - 8
            spacing: 12
            RowLayout {
                Layout.fillWidth: true
                Label { text: "上手率分析"; color: Theme.text; font.pixelSize: 18; font.bold: true }
                Item { Layout.fillWidth: true }
                UiButton { objectName: "rateModeSingle"; text: "单卡"; outlined: true; checked: page.mode === "single"; onClicked: { page.mode = "single"; page.result = null } }
                UiButton { objectName: "rateModeCombo"; text: "卡牌组合"; outlined: true; checked: page.mode === "combo"; onClicked: { page.mode = "combo"; if (!page.comboRows.length) page.addRow(); page.result = null } }
                UiButton { objectName: "rateRefresh"; text: "读取主计算器卡位"; outlined: true; onClicked: { page.refreshFromSlots(); page.result = null } }
            }
            Label {
                Layout.fillWidth: true; wrapMode: Text.Wrap; color: Theme.muted; font.pixelSize: 13; textFormat: Text.PlainText
                text: "绘制「投入数量 → 起手至少抽到 1 张（或满足组合条件）」的概率曲线，并反推达到目标概率所需的最少投入张数。卡组总数与起手数默认取自主计算器当前卡位。"
            }
            Rectangle {
                Layout.fillWidth: true; implicitHeight: paramRow.implicitHeight + 24
                color: Qt.alpha("#14213d", 0.64); radius: 6; border.color: Qt.alpha(Theme.own, 0.12)
                RowLayout {
                    id: paramRow
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 12
                    spacing: 12
                    Label { text: "卡组总数"; color: Theme.secondary; font.pixelSize: 13 }
                    TextField {
                        objectName: "rateDeckTotal"; Layout.preferredWidth: 64; implicitHeight: 30
                        text: String(page.deckTotal); color: Theme.text
                        validator: IntValidator { bottom: 1; top: 999 }
                        background: Rectangle { radius: 4; color: Theme.input; border.color: parent.activeFocus ? Theme.accent(Window.window) : Theme.border }
                        onTextEdited: page.deckTotal = Number(text) || 0
                    }
                    Label { text: "起手数"; color: Theme.secondary; font.pixelSize: 13 }
                    TextField {
                        objectName: "rateDraws"; Layout.preferredWidth: 56; implicitHeight: 30
                        text: String(page.draws); color: Theme.text
                        validator: IntValidator { bottom: 1; top: 999 }
                        background: Rectangle { radius: 4; color: Theme.input; border.color: parent.activeFocus ? Theme.accent(Window.window) : Theme.border }
                        onTextEdited: page.draws = Number(text) || 0
                    }
                    Label { text: "目标概率(%)"; color: Theme.secondary; font.pixelSize: 13 }
                    TextField {
                        objectName: "rateTarget"; Layout.preferredWidth: 68; implicitHeight: 30
                        text: String(page.targetPercent); color: Theme.text
                        validator: DoubleValidator { bottom: 0.01; top: 100 }
                        background: Rectangle { radius: 4; color: Theme.input; border.color: parent.activeFocus ? Theme.accent(Window.window) : Theme.border }
                        onTextEdited: page.targetPercent = Number(text) || 0
                    }
                    Item { Layout.fillWidth: true }
                }
            }
            Rectangle {
                visible: page.mode === "single"
                Layout.fillWidth: true; implicitHeight: singleRow.implicitHeight + 24
                color: Qt.alpha("#14213d", 0.64); radius: 6; border.color: Qt.alpha(Theme.own, 0.12)
                RowLayout {
                    id: singleRow
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 12
                    spacing: 12
                    Label { text: "目标卡（来自主计算器已命名卡位）"; color: Theme.secondary; font.pixelSize: 13 }
                    ComboBox {
                        objectName: "rateCardSelect"; Layout.preferredWidth: 260; implicitHeight: 30
                        model: page.mainCards.map(c => c.name + "（当前 " + c.count + " 张）")
                        currentIndex: Math.max(0, page.mainCards.findIndex(c => c.name === page.targetCard))
                        onActivated: page.targetCard = page.mainCards.length && currentIndex >= 0 ? page.mainCards[currentIndex].name : ""
                    }
                    Item { Layout.fillWidth: true }
                }
            }
            ColumnLayout {
                visible: page.mode === "combo"
                Layout.fillWidth: true
                spacing: 8
                Repeater {
                    model: page.comboRows
                    delegate: RowLayout {
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true; spacing: 8
                        ComboBox {
                            visible: index > 0
                            Layout.preferredWidth: 96; implicitHeight: 30
                            model: ["+ 且", "/ 或"]
                            currentIndex: modelData.op === "/" ? 1 : 0
                            onActivated: page.updateRow(index, { op: currentIndex === 1 ? "/" : "+" })
                        }
                        Label { visible: index === 0; text: "首行"; color: Theme.muted; font.pixelSize: 12; Layout.preferredWidth: 96 }
                        ComboBox {
                            Layout.preferredWidth: 240; implicitHeight: 30
                            model: page.mainCards.map(c => c.name)
                            currentIndex: Math.max(0, page.mainCards.findIndex(c => c.name === modelData.name))
                            onActivated: page.updateRow(index, { name: page.mainCards.length && currentIndex >= 0 ? page.mainCards[currentIndex].name : "" })
                        }
                        Label { text: "基准数量"; color: Theme.muted; font.pixelSize: 12 }
                        TextField {
                            Layout.preferredWidth: 56; implicitHeight: 30; text: String(modelData.base); color: Theme.text
                            validator: IntValidator { bottom: 0; top: 15 }
                            background: Rectangle { radius: 4; color: Theme.input; border.color: parent.activeFocus ? Theme.accent(Window.window) : Theme.border }
                            onTextEdited: page.updateRow(index, { base: Number(text) || 0 })
                        }
                        IconAction { symbol: "close"; text: "删除本行"; implicitWidth: 30; implicitHeight: 30; iconSize: 13; onClicked: page.removeRow(index) }
                        Item { Layout.fillWidth: true }
                    }
                }
                RowLayout {
                    spacing: 10
                    UiButton { objectName: "rateAddRow"; text: "添加卡行"; outlined: true; onClicked: page.addRow() }
                    Label { text: "曲线轴"; color: Theme.secondary; font.pixelSize: 13 }
                    ComboBox {
                        objectName: "rateAxisMode"; Layout.preferredWidth: 160; implicitHeight: 30
                        model: ["目标卡变动", "全部联动（各 n 张）"]
                        currentIndex: page.axisMode === "linked" ? 1 : 0
                        onActivated: page.axisMode = currentIndex === 1 ? "linked" : "target"
                    }
                    ComboBox {
                        visible: page.axisMode === "target"
                        objectName: "rateTargetRow"; Layout.preferredWidth: 200; implicitHeight: 30
                        model: page.comboRows.map(r => "变动：" + r.name)
                        currentIndex: Math.max(0, Math.min(page.targetRow, Math.max(0, page.comboRows.length - 1)))
                        onActivated: page.targetRow = currentIndex
                    }
                    Item { Layout.fillWidth: true }
                }
            }
            RowLayout {
                spacing: 10
                UiButton { objectName: "rateAnalyze"; text: "分析"; primary: true; onClicked: page.analyze() }
                Label { visible: page.errorText !== ""; objectName: "rateError"; text: page.errorText; color: Theme.error; font.pixelSize: 13; Layout.fillWidth: true; wrapMode: Text.Wrap }
            }
            Rectangle {
                Layout.fillWidth: true; visible: page.result !== null
                implicitHeight: rateResults.implicitHeight + 28
                radius: 6; color: Qt.alpha("#14213d", 0.8); border.color: Qt.alpha(Theme.own, 0.4)
                ColumnLayout {
                    id: rateResults
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 14
                    spacing: 8
                    Text {
                        objectName: "rateSolveResult"
                        text: page.result ? ((page.mode === "single" ? "反向求解：「" + page.targetCard + "」" : "反向求解：") + page.result.text) : ""
                        color: Theme.own; font.pixelSize: 16; font.bold: true; wrapMode: Text.Wrap; Layout.fillWidth: true; textFormat: Text.PlainText
                    }
                    ProbChart {
                        objectName: "rateChart"
                        Layout.fillWidth: true; Layout.preferredHeight: 280
                        series: page.result ? page.result.series : []
                        target: page.result ? page.result.target : -1
                        axisTitle: page.mode === "single" ? "投入数量（张）" : page.result.axisDesc
                        lineLabel: page.result ? page.result.label : ""
                    }
                    GridLayout {
                        Layout.fillWidth: true
                        columns: 2
                        columnSpacing: 24
                        Repeater {
                            model: page.result ? page.result.series : []
                            delegate: RowLayout {
                                required property var modelData
                                spacing: 12
                                Label { text: modelData.label; color: Theme.muted; font.pixelSize: 12; Layout.preferredWidth: 48 }
                                Label { text: Number(modelData.percent).toFixed(2) + "%"; color: Theme.text; font.pixelSize: 12; Layout.preferredWidth: 72 }
                            }
                        }
                    }
                }
            }
            Item { Layout.preferredHeight: 12 }
        }
    }
}
