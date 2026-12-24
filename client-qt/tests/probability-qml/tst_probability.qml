import QtQuick
import QtQuick.Controls
import QtTest
import "../../qml" as App

Item {
    App.Main { id: ui; width: 1440; height: 940; avatarLookupEnabled: false }
    TestCase {
        name: "ProbabilityTools"
        when: windowShown
        function item(name) { const result = findChild(ui.contentItem, name) || findChild(ui, name); verify(result !== null, name); return result }
        function openTools() {
            client.enableHome()
            const home = item("homeTools")
            tryCompare(home, "visible", true)
            mouseClick(home)
            const tools = item("probabilityTools")
            tryCompare(tools, "visible", true)
            return tools
        }
        function test_openAndNavigate() {
            const tools = openTools()
            const nav = []
            for (let i = 0; i < 7; ++i) nav.push(item("toolsNav-" + i))
            verify(nav[0].x < nav[1].x || nav[0].y < nav[6].y)
            mouseClick(nav[1])
            const flip = item("potFlipTool")
            tryCompare(flip, "visible", true)
            mouseClick(nav[5])
            tryCompare(item("swissCutline"), "visible", true)
            mouseClick(item("toolsClose"))
            tryCompare(tools, "visible", false)
            if (captureDirectory) grabImage(ui.contentItem).save(captureDirectory + "/probability-closed.png")
        }
        function test_flipTool() {
            openTools()
            mouseClick(item("toolsNav-1"))
            const page = item("potFlipTool")
            page.deckTotal = 5; page.countA = 1; page.countB = 1; page.draws = 2; page.flipX = 3
            page.calculate()
            tryVerify(() => page.result !== null)
            compare(page.result.conditionalText, "100.000000%")
            compare(page.result.setupText, "10.000000%")
            const label = item("flipConditional")
            verify(label.text.indexOf("100") >= 0)
            if (captureDirectory) grabImage(item("probabilityTools")).save(captureDirectory + "/probability-flip.png")
            mouseClick(item("toolsClose"))
        }
        function test_calculatorAndRecord() {
            const tools = openTools()
            tools.slots = [{ name: "A", count: 3 }, { name: "B", count: 3 }, { name: "其他", count: 34 }]
            const page = item("probabilityCalculator")
            page.mode = "manual"
            page.conditionText = "A >= 1 && B >= 1"
            page.draws = 5
            page.run("exact")
            tryVerify(() => page.resultText !== "" && page.lastResult !== null, 20000)
            verify(page.resultText.indexOf("%") >= 0)
            verify(page.resultDetail.indexOf("658008") >= 0)
            verify(page.resultDetail.indexOf("精确计算") >= 0)
            verify(client.probability.calculationRecords().length >= 1)
            if (captureDirectory) grabImage(item("probabilityTools")).save(captureDirectory + "/probability-calculator.png")
            mouseClick(item("toolsClose"))
        }
        function test_rateAnalysis() {
            const tools = openTools()
            tools.slots = [{ name: "A", count: 3 }, { name: "其他", count: 37 }]
            mouseClick(item("toolsNav-2"))
            const page = item("handRateAnalysis")
            page.refreshFromSlots()
            page.deckTotal = 40; page.draws = 5; page.targetPercent = 90; page.mode = "single"
            page.analyze()
            tryVerify(() => page.result !== null)
            verify(page.result.solved >= 1)
            verify(item("rateSolveResult").text.indexOf("投入") >= 0)
            if (captureDirectory) grabImage(item("probabilityTools")).save(captureDirectory + "/probability-rate.png")
            mouseClick(item("toolsClose"))
        }
        function test_sideSimulator() {
            const tools = openTools()
            tools.slots = [{ name: "A", count: 3 }, { name: "B", count: 3 }, { name: "C", count: 34 }]
            mouseClick(item("toolsNav-3"))
            const page = item("sideSimulator")
            page.sideSlots = [{ name: "B", count: 3 }, { name: "C", count: 3 }]
            page.refresh()
            page.conditionText = "a >= 1 && b >= 1"
            page.draws = 5
            page.swapInName = "B"; page.swapInCount = 1; page.swapOutName = "A"; page.swapOutCount = 1
            page.compare()
            tryVerify(() => page.result !== null)
            verify(page.result.after < page.result.before)
            verify(item("sideDelta").text.indexOf("-") === 0 || item("sideDelta").text.indexOf("+") === 0)
            mouseClick(item("toolsClose"))
        }
        function test_cutline() {
            const tools = openTools()
            mouseClick(item("toolsNav-5"))
            const page = item("swissCutline")
            page.players = 8; page.rounds = 3; page.cuts = 2; page.drawPercent = 0; page.drawScores = true
            page.highPlayers = 0; page.lowPlayers = 0; page.lastRoundDraw = false; page.precise = false
            page.run()
            tryVerify(() => page.result !== null, 120000)
            verify(item("cutlineSummary").text.indexOf("结论") >= 0)
            verify(page.result.final.length === 10)
            verify(page.result.trace.length === 3)
            if (captureDirectory) grabImage(item("probabilityTools")).save(captureDirectory + "/probability-cutline.png")
            mouseClick(item("toolsClose"))
        }
        function test_desires() {
            const tools = openTools()
            tools.slots = [{ name: "强欲而金满之壶", count: 3 }, { name: "灰流丽", count: 3 }, { name: "其他", count: 34 }]
            mouseClick(item("toolsNav-6"))
            const page = item("desiresStats")
            page.potName = "强欲而金满之壶"
            page.maxTimes = 1; page.secondEnabled = true; page.simulations = 500
            page.runSim()
            tryVerify(() => page.result !== null, 60000)
            verify(page.statusText.indexOf("统计完成") >= 0)
            verify(page.result.rows.length > 0)
            if (captureDirectory) grabImage(item("probabilityTools")).save(captureDirectory + "/probability-desires.png")
            mouseClick(item("toolsClose"))
        }
        function test_recordsPage() {
            const tools = openTools()
            mouseClick(item("toolsNav-4"))
            const page = item("calculationRecords")
            page.refresh()
            verify(client.probability.calculationRecords().length >= 1)
            verify(page.records.length >= 1)
            const csv = client.probability.exportRecordsCsv()
            verify(csv.indexOf("日期,概率,卡组总数") === 0 || csv.indexOf("\uFEFF日期") === 0)
            if (page.records.length >= 2) {
                page.toggle(0); page.toggle(1)
                page.compare()
                tryVerify(() => page.comparison !== null)
                verify(page.comparison.cards.length >= 1)
                verify(item("recordsCompareTitle").text.indexOf("%") > 0)
            }
            if (captureDirectory) grabImage(item("probabilityTools")).save(captureDirectory + "/probability-records.png")
            mouseClick(item("toolsClose"))
        }

        function test_builderModeWithGroups() {
            const tools = openTools()
            tools.slots = [{ name: "A", count: 3 }, { name: "B", count: 3 }, { name: "其他", count: 34 }]
            const page = item("probabilityCalculator")
            page.conditionText = "A >= 1"
            page.switchMode("builder")
            compare(page.mode, "builder")
            // 添加一个条件组：组内追加条件 B >= 1，并设置本组额外抽 1 张
            page.updateBuilder(root => { root.children.push({ type: "group", operator: "and", drawX: 1, pid: page.nextPid++, children: [page.newSingle()] }) })
            page.updateBuilder(root => {
                const group = root.children[1]
                group.children[0].cards = [{ name: "B", operator: "+" }]
                group.children[0].symbol = "gte"; group.children[0].num = "1"
                root.children[0].cards = [{ name: "A", operator: "+" }]
                root.children[0].symbol = "gte"; root.children[0].num = "1"
            })
            verify(page.builderCondition().indexOf("A") >= 0 && page.builderCondition().indexOf("B") >= 0 && page.builderCondition().indexOf(">=") >= 0)
            page.draws = 5
            page.run("exact")
            tryVerify(() => page.lastResult !== null && page.lastResult.ok, 20000)
            verify(page.lastResult.method.indexOf("条件组抽卡") >= 0)
            verify(page.nodeProbs.length >= 4)
            verify(page.nodeProbability(page.builderRoot.pid) === "")
            // 子条件节点徽标应显示百分比
            const aPid = page.builderRoot.children[0].pid
            const badge = item("builderBadge-" + aPid)
            verify(badge.text.indexOf("%") > 0, badge.text)
            if (captureDirectory) grabImage(item("probabilityTools")).save(captureDirectory + "/probability-builder.png")
            mouseClick(item("toolsClose"))
        }
        function test_autoIncrement() {
            const tools = openTools()
            tools.slots = [{ name: "A", count: 3 }, { name: "其他", count: 37 }]
            const page = item("probabilityCalculator")
            page.conditionText = "a >= 1"; page.draws = 5; page.autoIncrement = true
            page.run("exact")
            tryVerify(() => page.lastResult !== null && page.lastResult.ok, 20000)
            compare(page.draws, 6)
            const before = client.probability.calculationRecords().length
            page.autoIncrement = false
            page.run("exact")
            tryVerify(() => client.probability.calculationRecords().length > before, 20000)
            mouseClick(item("toolsClose"))
        }
        function test_errorMessages() {
            const tools = openTools()
            tools.slots = [{ name: "A", count: 3 }, { name: "其他", count: 37 }]
            const page = item("probabilityCalculator")
            page.mode = "manual"; page.conditionText = "a >="; page.draws = 5
            page.run("exact")
            tryVerify(() => page.errorText !== "")
            verify(page.errorText.length > 0)
            page.conditionText = "a >= 1"; page.draws = 100
            page.run("exact")
            verify(page.errorText.indexOf("抽卡数") >= 0 || page.errorText.length > 0)
            mouseClick(item("toolsClose"))
        }
    }
}
