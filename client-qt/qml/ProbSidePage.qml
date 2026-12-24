import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

// 换备模拟：备牌等量换入主卡组，对比换备前后条件概率与各卡上手率变化。
// 设计约定：不含金谦/强贪救援（与原工具一致），备牌上限 15 张。
Item {
    id: page
    objectName: "sideSimulatorPage"
    property var sharedSlots: []
    property var sideSlots: []        // [{name,count}]
    property string mainList: []      // 主卡组卡名列表（去重，用于换出选择）
    property string conditionText: ""
    property int draws: 5
    property string swapInName: ""
    property int swapInCount: 1
    property string swapOutName: ""
    property int swapOutCount: 1
    property var result: null
    property string errorText: ""

    readonly property int sideTotal: { let t = 0; for (const s of sideSlots) t += Number(s.count) || 0; return t }
    readonly property var namedMain: { const out = []; for (const s of sharedSlots) if (s.name && Number(s.count) > 0) out.push({ name: s.name, count: Number(s.count) }); return out }
    readonly property var namedSide: { const out = []; for (const s of sideSlots) if (s.name && Number(s.count) > 0) out.push({ name: s.name, count: Number(s.count) }); return out }

    function refresh() {
        const main = []
        for (const s of sharedSlots) if (s.name && Number(s.count) > 0 && !main.includes(s.name)) main.push(s.name)
        mainList = main
        if (!swapOutName || !main.includes(swapOutName)) swapOutName = main.length ? main[0] : ""
        if (!swapInName || !namedSide.some(s => s.name === swapInName)) swapInName = namedSide.length ? namedSide[0].name : ""
        const total = sharedSlots.reduce((a, s) => a + (Number(s.count) || 0), 0)
        if (total > 0) draws = Math.min(draws, total)
    }
    function addSideSlot() {
        if (sideSlots.length >= 15) { errorText = "备牌卡位最多 15 个"; return }
        sideSlots = sideSlots.concat([{ name: "", count: 0 }])
    }
    function setSide(i, field, value) {
        const next = sideSlots.slice(); const row = Object.assign({}, next[i])
        if (field === "name") row.name = String(value).trim(); else row.count = Math.max(0, Number(value) || 0)
        next[i] = row; sideSlots = next
    }
    function removeSide(i) { const next = sideSlots.slice(); next.splice(i, 1); sideSlots = next }
    function compare() {
        errorText = ""; result = null
        const main = []
        for (const s of sharedSlots) main.push({ name: Number(s.count) > 0 ? (s.name || "") : "", count: Number(s.count) || 0 })
        const side = []
        for (const s of sideSlots) if (s.name && Number(s.count) > 0) side.push({ name: String(s.name).trim(), count: Number(s.count) || 0 })
        if (!swapInName || !swapOutName) { errorText = "请选择换入卡与换出卡"; return }
        const r = client.probability.compareSide(main, side, conditionText.trim(), Number(draws), swapInName, Number(swapInCount), swapOutName, Number(swapOutCount))
        if (!r.ok) { errorText = r.error || "计算失败"; return }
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
                Label { text: "换备模拟"; color: Theme.text; font.pixelSize: 18; font.bold: true }
                Item { Layout.fillWidth: true }
                Label { color: Theme.muted; font.pixelSize: 12; text: "备牌 " + page.sideTotal + " / 15 张" }
                UiButton { text: "读取主计算器卡位"; outlined: true; onClicked: { page.refresh(); page.result = null } }
            }
            Label {
                Layout.fillWidth: true; wrapMode: Text.Wrap; color: Theme.muted; font.pixelSize: 13; textFormat: Text.PlainText
                text: "把备牌等量换入主卡组（总数不变），精确枚举对比换备前后的条件概率，并列出每张卡的上手率变化。条件概率沿用主计算器表达式，不含金谦/强贪救援。"
            }
            // 条件与起手
            Rectangle {
                Layout.fillWidth: true; implicitHeight: condRow.implicitHeight + 24
                color: Qt.alpha("#14213d", 0.64); radius: 6; border.color: Qt.alpha(Theme.own, 0.12)
                RowLayout {
                    id: condRow
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 12
                    spacing: 10
                    Label { text: "起手数"; color: Theme.secondary; font.pixelSize: 13 }
                    TextField {
                        objectName: "sideDraws"; Layout.preferredWidth: 56; implicitHeight: 30
                        text: String(page.draws); color: Theme.text
                        validator: IntValidator { bottom: 1; top: 999 }
                        background: Rectangle { radius: 4; color: Theme.input; border.color: parent.activeFocus ? Theme.accent(Window.window) : Theme.border }
                        onTextEdited: page.draws = Number(text) || 0
                    }
                    Label { text: "逻辑条件"; color: Theme.secondary; font.pixelSize: 13 }
                    TextField {
                        objectName: "sideCondition"; Layout.fillWidth: true; implicitHeight: 30
                        text: page.conditionText; color: Theme.text; font.pixelSize: 13; selectByMouse: true
                        placeholderText: "例如：a >= 1 && b >= 1（卡名同主计算器卡位）"; placeholderTextColor: Theme.muted
                        background: Rectangle { radius: 4; color: Theme.input; border.color: parent.activeFocus ? Theme.accent(Window.window) : Theme.border }
                        onTextEdited: page.conditionText = text
                    }
                }
            }
            // 备牌区
            Rectangle {
                Layout.fillWidth: true; implicitHeight: sideBox.implicitHeight + 24
                color: Qt.alpha("#14213d", 0.64); radius: 6; border.color: Qt.alpha(Theme.own, 0.12)
                ColumnLayout {
                    id: sideBox
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 12
                    spacing: 8
                    RowLayout {
                        spacing: 8
                        Label { text: "备牌卡位"; color: Theme.secondary; font.pixelSize: 13; font.bold: true }
                        Item { Layout.fillWidth: true }
                        UiButton { objectName: "sideAddSlot"; text: "添加卡位"; outlined: true; onClicked: page.addSideSlot(); enabled: page.sideSlots.length < 15 }
                    }
                    Repeater {
                        model: page.sideSlots
                        delegate: RowLayout {
                            required property var modelData
                            required property int index
                            spacing: 8
                            TextField {
                                Layout.preferredWidth: 64; implicitHeight: 30; text: String(modelData.count > 0 ? modelData.count : ""); placeholderText: "数量"; placeholderTextColor: Theme.muted; color: Theme.text
                                validator: IntValidator { bottom: 0; top: 99 }
                                background: Rectangle { radius: 4; color: Theme.input; border.color: parent.activeFocus ? Theme.accent(Window.window) : Theme.border }
                                onTextEdited: page.setSide(index, "count", text)
                            }
                            TextField {
                                Layout.preferredWidth: 220; implicitHeight: 30; text: modelData.name || ""; placeholderText: "卡名（换入备牌）"; placeholderTextColor: Theme.muted; color: Theme.text
                                background: Rectangle { radius: 4; color: Theme.input; border.color: parent.activeFocus ? Theme.accent(Window.window) : Theme.border }
                                onTextEdited: page.setSide(index, "name", text)
                            }
                            IconAction { symbol: "close"; text: "移除"; implicitWidth: 30; implicitHeight: 30; iconSize: 13; onClicked: page.removeSide(index) }
                            Item { Layout.fillWidth: true }
                        }
                    }
                }
            }
            // 换备设置
            Rectangle {
                Layout.fillWidth: true; implicitHeight: swapRow.implicitHeight + 24
                color: Qt.alpha("#14213d", 0.64); radius: 6; border.color: Qt.alpha(Theme.own, 0.12)
                RowLayout {
                    id: swapRow
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 12
                    spacing: 10
                    Label { text: "换入（来自备牌）"; color: Theme.secondary; font.pixelSize: 13 }
                    ComboBox {
                        objectName: "sideSwapIn"; Layout.preferredWidth: 190; implicitHeight: 30
                        model: page.namedSide.map(s => s.name)
                        currentIndex: Math.max(0, page.namedSide.findIndex(s => s.name === page.swapInName))
                        onActivated: page.swapInName = page.namedSide.length && currentIndex >= 0 ? page.namedSide[currentIndex].name : ""
                    }
                    TextField {
                        objectName: "sideSwapInCount"; Layout.preferredWidth: 52; implicitHeight: 30; text: String(page.swapInCount); color: Theme.text
                        validator: IntValidator { bottom: 1; top: 15 }
                        background: Rectangle { radius: 4; color: Theme.input; border.color: parent.activeFocus ? Theme.accent(Window.window) : Theme.border }
                        onTextEdited: page.swapInCount = Number(text) || 1
                    }
                    Label { text: "换出（来自主卡组）"; color: Theme.secondary; font.pixelSize: 13; Layout.leftMargin: 8 }
                    ComboBox {
                        objectName: "sideSwapOut"; Layout.preferredWidth: 190; implicitHeight: 30
                        model: page.namedMain.map(s => s.name)
                        currentIndex: Math.max(0, page.namedMain.findIndex(s => s.name === page.swapOutName))
                        onActivated: page.swapOutName = page.namedMain.length && currentIndex >= 0 ? page.namedMain[currentIndex].name : ""
                    }
                    TextField {
                        objectName: "sideSwapOutCount"; Layout.preferredWidth: 52; implicitHeight: 30; text: String(page.swapOutCount); color: Theme.text
                        validator: IntValidator { bottom: 1; top: 15 }
                        background: Rectangle { radius: 4; color: Theme.input; border.color: parent.activeFocus ? Theme.accent(Window.window) : Theme.border }
                        onTextEdited: page.swapOutCount = Number(text) || 1
                    }
                    Item { Layout.fillWidth: true }
                }
            }
            RowLayout {
                spacing: 10
                UiButton { objectName: "sideCompare"; text: "换备对比计算"; primary: true; onClicked: page.compare() }
                Label { visible: page.errorText !== ""; objectName: "sideError"; text: page.errorText; color: Theme.error; font.pixelSize: 13; Layout.fillWidth: true; wrapMode: Text.Wrap }
            }
            Rectangle {
                Layout.fillWidth: true; visible: page.result !== null
                implicitHeight: sideResult.implicitHeight + 28
                radius: 6; color: Qt.alpha("#14213d", 0.8); border.color: Qt.alpha(Theme.own, 0.4)
                ColumnLayout {
                    id: sideResult
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 14
                    spacing: 10
                    RowLayout {
                        spacing: 26
                        Label { text: "换备前："; color: Theme.muted; font.pixelSize: 13 }
                        Label { objectName: "sideBefore"; text: page.result ? Number(page.result.before).toFixed(4) + "%" : ""; color: Theme.text; font.pixelSize: 18 }
                        Label { text: "换备后："; color: Theme.muted; font.pixelSize: 13 }
                        Label { objectName: "sideAfter"; text: page.result ? Number(page.result.after).toFixed(4) + "%" : ""; color: Theme.own; font.pixelSize: 18; font.bold: true }
                        Label { text: "变化："; color: Theme.muted; font.pixelSize: 13 }
                        Label { objectName: "sideDelta"; text: page.result ? (page.result.delta >= 0 ? "+" : "") + Number(page.result.delta).toFixed(4) + "%" : ""; color: page.result && page.result.delta < 0 ? Theme.decreased : Theme.increased; font.pixelSize: 18 }
                    }
                    Label { text: "各卡上手率变化（起手至少 1 张）"; color: Theme.secondary; font.pixelSize: 13; font.bold: true }
                    Repeater {
                        model: page.result ? page.result.rows : []
                        delegate: Rectangle {
                            required property var modelData
                            required property int index
                            Layout.fillWidth: true; implicitHeight: 30; radius: 4
                            color: index % 2 === 0 ? Qt.alpha("#16223e", 0.5) : "transparent"
                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 16
                                Label { text: modelData.name; color: Theme.text; font.pixelSize: 13; Layout.preferredWidth: 200; elide: Text.ElideRight }
                                Label { text: "数量 " + modelData.countBefore + " → " + modelData.countAfter; color: Theme.muted; font.pixelSize: 12; Layout.preferredWidth: 130 }
                                Label { text: Number(modelData.before).toFixed(2) + "% → " + Number(modelData.after).toFixed(2) + "%"; color: Theme.text; font.pixelSize: 13; Layout.preferredWidth: 170 }
                                Label { text: (modelData.delta >= 0 ? "+" : "") + Number(modelData.delta).toFixed(2) + "%"; color: modelData.delta < 0 ? Theme.decreased : modelData.delta > 0 ? Theme.increased : Theme.muted; font.pixelSize: 13; font.bold: true }
                                Item { Layout.fillWidth: true }
                            }
                        }
                    }
                }
            }
            Item { Layout.preferredHeight: 12 }
        }
    }
}
