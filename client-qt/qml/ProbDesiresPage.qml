import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

// 强贪壶抽取统计：蒙特卡洛模拟「强欲而金满之壶」的除外/抽到内容，逐次统计。
Item {
    id: page
    objectName: "desiresPage"
    property var sharedSlots: []
    property string potName: "强欲而金满之壶"
    property int maxTimes: 1
    property bool secondEnabled: true
    property int simulations: 10000
    property var result: null
    property string errorText: ""
    property string statusText: ""

    readonly property var namedMain: { const out = []; for (const s of sharedSlots) if (s.name && Number(s.count) > 0) out.push({ name: s.name, count: Number(s.count) }); return out }

    function pickPotDefault() {
        // 卡位里若有强贪壶名字则沿用
        for (const s of namedMain) if (s.name.indexOf("强欲") >= 0 && s.name.indexOf("壶") >= 0) { potName = s.name; return }
    }
    function runSim() {
        errorText = ""; result = null; statusText = "模拟中…"
        const slots = []
        for (const s of sharedSlots) slots.push({ name: Number(s.count) > 0 ? (s.name || "") : "", count: Number(s.count) || 0 })
        const r = client.probability.runDesires(slots, potName.trim(), Number(maxTimes), secondEnabled, Number(simulations))
        if (!r.ok) { statusText = ""; errorText = r.error || "模拟失败" }
        else if (!r.pending) { statusText = ""; errorText = r.error || "模拟失败" }
    }
    function cancel() { client.probability.cancel() }
    function pct(v) { return Number(simulations) > 0 ? (Number(v) / Number(simulations) * 100).toFixed(2) + "%" : "0.00%" }
    Connections {
        target: client.probability
        function onCalculationFinished(kind, res) {
            if (kind !== "desires") return
            if (!res.ok) { statusText = ""; errorText = res.error || "模拟失败"; return }
            result = res
            const secondTxt = res.maxTimes >= 2 ? (res.secondEnabled ? "，第二张发动" : "，第二张不发动") : ""
            statusText = "统计完成（" + res.simulations + " 局，上限 " + res.maxTimes + " 次" + secondTxt + "，强贪壶=「" + res.pot + "」）"
        }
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
                Label { text: "强贪壶抽取统计"; color: Theme.text; font.pixelSize: 18; font.bold: true }
                Item { Layout.fillWidth: true }
                Label { visible: page.statusText !== ""; objectName: "desiresStatus"; text: page.statusText; color: client.probability.busy ? Theme.own : Theme.muted; font.pixelSize: 13 }
                UiButton { visible: client.probability.busy; text: "取消"; outlined: true; onClicked: page.cancel() }
            }
            Label {
                Layout.fillWidth: true; wrapMode: Text.Wrap; color: Theme.muted; font.pixelSize: 13; textFormat: Text.PlainText
                text: "模拟对局：起手 5 张后手牌有强贪壶即可发动——手牌中 1 张强贪壶作为代价移除（不计入“除外 10 张”），从卡组顶除外 10 张、再抽 2 张；可连续发动直到上限或手中无壶。简化建模，结果供参考。"
            }
            Rectangle {
                Layout.fillWidth: true; implicitHeight: paramsGrid.implicitHeight + 24
                color: Qt.alpha("#14213d", 0.64); radius: 6; border.color: Qt.alpha(Theme.own, 0.12)
                ColumnLayout {
                    id: paramsGrid
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 12
                    spacing: 10
                    RowLayout {
                        spacing: 10
                        Label { text: "强贪壶卡名"; color: Theme.secondary; font.pixelSize: 13 }
                        TextField {
                            objectName: "desiresPotName"; Layout.preferredWidth: 220; implicitHeight: 30
                            text: page.potName; color: Theme.text; font.pixelSize: 13; selectByMouse: true
                            background: Rectangle { radius: 4; color: Theme.input; border.color: parent.activeFocus ? Theme.accent(Window.window) : Theme.border }
                            onTextEdited: page.potName = text
                        }
                        Label { text: "（需与卡位中的卡名一致）"; color: Theme.muted; font.pixelSize: 12 }
                        Label { text: "发动次数上限"; color: Theme.secondary; font.pixelSize: 13; Layout.leftMargin: 8 }
                        ComboBox {
                            objectName: "desiresMaxTimes"; Layout.preferredWidth: 84; implicitHeight: 30
                            model: ["1 次", "2 次", "3 次"]
                            currentIndex: page.maxTimes - 1
                            onActivated: page.maxTimes = currentIndex + 1
                        }
                        Item { Layout.fillWidth: true }
                    }
                    RowLayout {
                        spacing: 10
                        OptionSwitch { objectName: "desiresSecond"; text: "发动第二张强贪（上限 ≥2 时生效）"; checked: page.secondEnabled; onToggled: page.secondEnabled = checked; Layout.fillWidth: false; Layout.preferredWidth: implicitWidth; compact: true }
                        Label { text: "模拟局数"; color: Theme.secondary; font.pixelSize: 13 }
                        TextField {
                            objectName: "desiresSimulations"; Layout.preferredWidth: 90; implicitHeight: 30; text: String(page.simulations); color: Theme.text
                            validator: IntValidator { bottom: 100; top: 5000000 }
                            background: Rectangle { radius: 4; color: Theme.input; border.color: parent.activeFocus ? Theme.accent(Window.window) : Theme.border }
                            onTextEdited: page.simulations = Number(text) || 100
                        }
                        Item { Layout.fillWidth: true }
                        UiButton { objectName: "desiresRun"; text: "开始统计"; primary: true; enabled: !client.probability.busy; onClicked: page.runSim() }
                    }
                }
            }
            Label { visible: page.errorText !== ""; objectName: "desiresError"; text: page.errorText; color: Theme.error; font.pixelSize: 13; wrapMode: Text.Wrap; Layout.fillWidth: true }
            ColumnLayout {
                visible: page.result !== null
                Layout.fillWidth: true; spacing: 10
                // 指标卡
                Flow {
                    Layout.fillWidth: true; spacing: 10
                    Repeater {
                        model: page.result ? [
                            { label: "模拟局数", value: Number(page.result.simulations).toLocaleString() },
                            { label: "起手含强贪壶", value: page.pct(page.result.firstPot), sub: page.pct(page.result.firstPot) },
                            { label: "发动 ≥1 次", value: page.pct(page.result.firedGE1) },
                            { label: "第二张可发动", value: page.pct(page.result.avail2) },
                            { label: "第 1 次抽卡抽到第二张", value: page.pct(page.result.drawnPot2) },
                            { label: "实际发动第 2 次", value: page.pct(page.result.firedGE2) }
                        ] : []
                        delegate: Rectangle {
                            required property var modelData
                            width: 156; height: 68; radius: 6
                            color: Qt.alpha("#14213d", 0.8); border.color: Qt.alpha(Theme.own, 0.25)
                            ColumnLayout {
                                anchors.centerIn: parent; spacing: 2
                                Label { text: modelData.value; color: Theme.own; font.pixelSize: 16; font.bold: true; Layout.alignment: Qt.AlignHCenter }
                                Label { text: modelData.label; color: Theme.muted; font.pixelSize: 11; Layout.alignment: Qt.AlignHCenter }
                            }
                        }
                    }
                }
                Label { text: "次数统计 · 卡牌内容（按卡种，张数合计）"; color: Theme.secondary; font.pixelSize: 14; font.bold: true }
                Rectangle {
                    Layout.fillWidth: true; implicitHeight: tableCol.implicitHeight + 24
                    radius: 6; color: Qt.alpha("#14213d", 0.7); border.color: Qt.alpha(Theme.own, 0.25)
                    ColumnLayout {
                        id: tableCol
                        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 12
                        spacing: 2
                        RowLayout {
                            spacing: 0
                            Label { text: "卡名"; color: Theme.secondary; font.pixelSize: 12; font.bold: true; Layout.preferredWidth: 180 }
                            Label { text: "卡组张数"; color: Theme.secondary; font.pixelSize: 12; font.bold: true; Layout.preferredWidth: 70 }
                            Label { text: "第1次除外"; color: Theme.secondary; font.pixelSize: 12; font.bold: true; Layout.preferredWidth: 86 }
                            Label { text: "第1次抽到"; color: Theme.secondary; font.pixelSize: 12; font.bold: true; Layout.preferredWidth: 86 }
                            Label { text: "第2次除外"; color: Theme.secondary; font.pixelSize: 12; font.bold: true; Layout.preferredWidth: 86 }
                            Label { text: "第2次抽到"; color: Theme.secondary; font.pixelSize: 12; font.bold: true; Layout.preferredWidth: 86 }
                            Label { visible: page.result && page.result.showOthers; text: "第3次+除外"; color: Theme.secondary; font.pixelSize: 12; font.bold: true; Layout.preferredWidth: 90 }
                            Label { visible: page.result && page.result.showOthers; text: "第3次+抽到"; color: Theme.secondary; font.pixelSize: 12; font.bold: true; Layout.preferredWidth: 90 }
                        }
                        Repeater {
                            model: page.result ? page.result.rows : []
                            delegate: Rectangle {
                                required property var modelData
                                required property int index
                                Layout.fillWidth: true; implicitHeight: 26
                                color: modelData.isPot ? Qt.alpha(Theme.gold, 0.14) : index % 2 === 0 ? Qt.alpha("#16223e", 0.45) : "transparent"
                                RowLayout {
                                    anchors.fill: parent; spacing: 0
                                    Label { text: modelData.name + (modelData.isPot ? "  ★" : ""); color: modelData.isPot ? Theme.gold : Theme.text; font.pixelSize: 12; Layout.preferredWidth: 180; elide: Text.ElideRight }
                                    Label { text: String(modelData.count); color: Theme.muted; font.pixelSize: 12; Layout.preferredWidth: 70 }
                                    Label { text: String(modelData.f1); color: Theme.text; font.pixelSize: 12; Layout.preferredWidth: 86 }
                                    Label { text: String(modelData.d1); color: Theme.own; font.pixelSize: 12; Layout.preferredWidth: 86 }
                                    Label { text: String(modelData.f2); color: Theme.text; font.pixelSize: 12; Layout.preferredWidth: 86 }
                                    Label { text: String(modelData.d2); color: Theme.own; font.pixelSize: 12; Layout.preferredWidth: 86 }
                                    Label { visible: page.result && page.result.showOthers; text: String(modelData.otherF); color: Theme.text; font.pixelSize: 12; Layout.preferredWidth: 90 }
                                    Label { visible: page.result && page.result.showOthers; text: String(modelData.otherD); color: Theme.own; font.pixelSize: 12; Layout.preferredWidth: 90 }
                                }
                            }
                        }
                    }
                }
            }
            Item { Layout.preferredHeight: 12 }
        }
    }
}
