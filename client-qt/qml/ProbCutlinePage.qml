import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

// 出线计算：蒙特卡洛模拟瑞士轮（X 人 Y 轮取前 Z），输出全战绩出线率、逐轮溯源与积分排布。
Item {
    id: page
    objectName: "cutlinePage"
    property int players: 64
    property int rounds: 6
    property int cuts: 8
    property real drawPercent: 0
    property bool drawScores: true        // true: 有平局（平+1）；false: 无平局（平双败记 0）
    property int highPlayers: 0
    property int lowPlayers: 0
    property bool lastRoundDraw: false
    property bool precise: false
    property var result: null
    property string errorText: ""
    property string statusText: ""
    property var openTrace: ({})

    function run() {
        errorText = ""; result = null; statusText = "模拟中…"
        const r = client.probability.runCutline(Number(players), Number(rounds), Number(cuts), Number(drawPercent), drawScores, Number(highPlayers), Number(lowPlayers), lastRoundDraw, precise)
        if (!r.ok) { statusText = ""; errorText = r.error || "模拟失败"; return }
        if (!r.pending) { statusText = ""; errorText = r.error || "模拟失败" }
    }
    function cancel() { client.probability.cancel() }
    Connections {
        target: client.probability
        function onCalculationFinished(kind, res) {
            if (kind !== "cutline") return
            if (!res.ok) { statusText = ""; errorText = res.error || "模拟失败"; return }
            result = res
            openTrace = ({})
            statusText = "模拟完成（" + res.iterations + " 代" + (page.drawScores ? "，有平局赛制" : "，无平局赛制") + "，平局率 " + Number(page.drawPercent).toFixed(1) + "%）"
        }
    }
    function rateColor(rate) { return rate >= 0.95 ? Theme.increased : Number(rate) >= 0.5 ? Theme.text : Theme.secondary }
    function toggleTrace(r) { const next = Object.assign({}, openTrace); next[r] = !next[r]; openTrace = next }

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
                Label { text: "出线计算"; color: Theme.text; font.pixelSize: 18; font.bold: true }
                Item { Layout.fillWidth: true }
                Label { visible: page.statusText !== ""; objectName: "cutlineStatus"; text: page.statusText; color: client.probability.busy ? Theme.own : Theme.muted; font.pixelSize: 13 }
                UiButton { objectName: "cutlineCancel"; visible: client.probability.busy; text: "取消"; outlined: true; onClicked: page.cancel() }
            }
            Label {
                Layout.fillWidth: true; wrapMode: Text.Wrap; color: Theme.muted; font.pixelSize: 13; textFormat: Text.PlainText
                text: "模拟瑞士轮计算 X 人 Y 轮取前 Z 的出线情况：胜 +3 / 平 +1 / 负 0（无平局赛制平双败各 0），轮空按胜 +3。支持高手/低手胜率差异、平局率、奇数人数第 3 轮前垫底退赛与末轮约平。随机模拟为统计估计，非精确组合枚举。"
            }
            // 参数
            Rectangle {
                Layout.fillWidth: true; implicitHeight: paramsCol.implicitHeight + 24
                color: Qt.alpha("#14213d", 0.64); radius: 6; border.color: Qt.alpha(Theme.own, 0.12)
                ColumnLayout {
                    id: paramsCol
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 12
                    spacing: 10
                    RowLayout {
                        Layout.fillWidth: true; spacing: 12
                        Label { text: "人数 X"; color: Theme.secondary; font.pixelSize: 13 }
                        TextField {
                            objectName: "cutX"; Layout.preferredWidth: 60; implicitHeight: 30; text: String(page.players); color: Theme.text; 
                            validator: IntValidator { bottom: 2; top: 4096 }
                            background: Rectangle { radius: 4; color: Theme.input; border.color: parent.activeFocus ? Theme.accent(Window.window) : Theme.border }
                            onTextEdited: page.players = Number(text) || 0
                        }
                        Label { text: "轮次 Y"; color: Theme.secondary; font.pixelSize: 13 }
                        TextField {
                            objectName: "cutY"; Layout.preferredWidth: 52; implicitHeight: 30; text: String(page.rounds); color: Theme.text; 
                            validator: IntValidator { bottom: 1; top: 60 }
                            background: Rectangle { radius: 4; color: Theme.input; border.color: parent.activeFocus ? Theme.accent(Window.window) : Theme.border }
                            onTextEdited: page.rounds = Number(text) || 0
                        }
                        Label { text: "出线名额 Z"; color: Theme.secondary; font.pixelSize: 13 }
                        TextField {
                            objectName: "cutZ"; Layout.preferredWidth: 52; implicitHeight: 30; text: String(page.cuts); color: Theme.text; 
                            validator: IntValidator { bottom: 1; top: 4096 }
                            background: Rectangle { radius: 4; color: Theme.input; border.color: parent.activeFocus ? Theme.accent(Window.window) : Theme.border }
                            onTextEdited: page.cuts = Number(text) || 0
                        }
                        Label { text: "平局率 p（%）"; color: Theme.secondary; font.pixelSize: 13 }
                        TextField {
                            objectName: "cutP"; Layout.preferredWidth: 56; implicitHeight: 30; text: String(page.drawPercent); color: Theme.text; 
                            validator: DoubleValidator { bottom: 0; top: 100 }
                            background: Rectangle { radius: 4; color: Theme.input; border.color: parent.activeFocus ? Theme.accent(Window.window) : Theme.border }
                            onTextEdited: page.drawPercent = Number(text) || 0
                        }
                        Item { Layout.fillWidth: true }
                    }
                    RowLayout {
                        Layout.fillWidth: true; spacing: 12
                        Label { text: "赛制"; color: Theme.secondary; font.pixelSize: 13 }
                        UiButton { objectName: "cutRuleDraw"; text: "有平局（平 +1）"; outlined: true; checked: page.drawScores; onClicked: page.drawScores = true }
                        UiButton { objectName: "cutRuleNoDraw"; text: "无平局（平双败记 0）"; outlined: true; checked: !page.drawScores; onClicked: page.drawScores = false }
                        Label { text: "高手数 H"; color: Theme.secondary; font.pixelSize: 13; Layout.leftMargin: 8 }
                        TextField {
                            objectName: "cutH"; Layout.preferredWidth: 52; implicitHeight: 30; text: String(page.highPlayers); color: Theme.text; 
                            validator: IntValidator { bottom: 0; top: 4096 }
                            background: Rectangle { radius: 4; color: Theme.input; border.color: parent.activeFocus ? Theme.accent(Window.window) : Theme.border }
                            onTextEdited: page.highPlayers = Number(text) || 0
                        }
                        Label { text: "低手数 L"; color: Theme.secondary; font.pixelSize: 13 }
                        TextField {
                            objectName: "cutL"; Layout.preferredWidth: 52; implicitHeight: 30; text: String(page.lowPlayers); color: Theme.text; 
                            validator: IntValidator { bottom: 0; top: 4096 }
                            background: Rectangle { radius: 4; color: Theme.input; border.color: parent.activeFocus ? Theme.accent(Window.window) : Theme.border }
                            onTextEdited: page.lowPlayers = Number(text) || 0
                        }
                        Item { Layout.fillWidth: true }
                    }
                    RowLayout {
                        Layout.fillWidth: true; spacing: 12
                        OptionSwitch { objectName: "cutCollusion"; text: "末轮确定出线者约平"; checked: page.lastRoundDraw; onToggled: page.lastRoundDraw = checked; Layout.fillWidth: false; Layout.preferredWidth: implicitWidth; compact: true }
                        OptionSwitch { objectName: "cutPrecise"; text: "精确计算（10 万代）"; checked: page.precise; onToggled: page.precise = checked; Layout.fillWidth: false; Layout.preferredWidth: implicitWidth; compact: true }
                        Item { Layout.fillWidth: true }
                        UiButton { objectName: "cutlineRun"; text: "开始模拟"; primary: true; enabled: !client.probability.busy; onClicked: page.run() }
                    }
                }
            }
            Label { visible: page.errorText !== ""; objectName: "cutlineError"; text: page.errorText; color: Theme.error; font.pixelSize: 13; wrapMode: Text.Wrap; Layout.fillWidth: true }
            // 结果
            ColumnLayout {
                visible: page.result !== null
                Layout.fillWidth: true
                spacing: 12
                Rectangle {
                    visible: page.result !== null && page.result.summary !== ""
                    Layout.fillWidth: true; implicitHeight: summaryLabel.implicitHeight + 22
                    radius: 6; color: Qt.alpha("#14213d", 0.8); border.color: Qt.alpha(Theme.gold, 0.45)
                    Label { id: summaryLabel; anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 12; objectName: "cutlineSummary"; text: page.result ? page.result.summary : ""; color: Theme.gold; font.pixelSize: 14; font.bold: true; wrapMode: Text.Wrap }
                }
                // 1 最终全战绩组合出线表
                Label { text: "① 最终全战绩组合出线表"; color: Theme.secondary; font.pixelSize: 14; font.bold: true }
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 2
                    RowLayout {
                        Layout.fillWidth: true; spacing: 0
                        Label { text: "战绩 W-D-L"; color: Theme.secondary; font.pixelSize: 12; font.bold: true; Layout.preferredWidth: 120 }
                        Label { text: "平均出现人数"; color: Theme.secondary; font.pixelSize: 12; font.bold: true; Layout.preferredWidth: 120 }
                        Label { text: "平均出线人数"; color: Theme.secondary; font.pixelSize: 12; font.bold: true; Layout.preferredWidth: 120 }
                        Label { text: "出线率"; color: Theme.secondary; font.pixelSize: 12; font.bold: true; Layout.preferredWidth: 110 }
                        Label { text: "轮空者出线"; color: Theme.secondary; font.pixelSize: 12; font.bold: true; Layout.preferredWidth: 110 }
                    }
                    Repeater {
                        model: page.result ? page.result.final : []
                        delegate: Rectangle {
                            required property var modelData
                            required property int index
                            Layout.fillWidth: true; implicitHeight: 26
                            color: index % 2 === 0 ? Qt.alpha("#16223e", 0.45) : "transparent"
                            RowLayout {
                                anchors.fill: parent; spacing: 0
                                Label { text: modelData.key; color: Theme.text; font.pixelSize: 12; Layout.preferredWidth: 120 }
                                Label { text: Number(modelData.avgN).toFixed(2); color: Theme.muted; font.pixelSize: 12; Layout.preferredWidth: 120 }
                                Label { text: Number(modelData.avgCut).toFixed(2); color: Theme.text; font.pixelSize: 12; Layout.preferredWidth: 120 }
                                Label { text: (Number(modelData.rate) * 100).toFixed(2) + "%"; color: Number(modelData.rate) >= 0.95 ? Theme.increased : Theme.text; font.pixelSize: 12; font.bold: Number(modelData.rate) >= 0.95; Layout.preferredWidth: 110 }
                                Label { text: Number(modelData.cutByeAvg).toFixed(2); color: Theme.muted; font.pixelSize: 12; Layout.preferredWidth: 110 }
                            }
                        }
                    }
                }
                // 2 逐轮战绩溯源
                Label { text: "② 逐轮战绩溯源（点击展开）"; color: Theme.secondary; font.pixelSize: 14; font.bold: true }
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 3
                    Repeater {
                        model: page.result ? page.result.trace : []
                        delegate: ColumnLayout {
                            required property var modelData
                            Layout.fillWidth: true; spacing: 3
                            Rectangle {
                                Layout.fillWidth: true; implicitHeight: 30; radius: 4
                                color: Qt.alpha("#16223e", 0.6)
                                MouseArea { anchors.fill: parent; onClicked: page.toggleTrace(modelData.round) }
                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 10
                                    Label { text: "第 " + modelData.round + " 轮"; color: Theme.own; font.pixelSize: 13; font.bold: true; Layout.preferredWidth: 70 }
                                    Label { text: "战绩分布"; color: Theme.text; font.pixelSize: 13; Layout.fillWidth: true }
                                    Label { text: Number(modelData.total).toFixed(1) + " 人"; color: Theme.muted; font.pixelSize: 12 }
                                    Label { text: page.openTrace[modelData.round] ? "收起" : "展开"; color: Theme.muted; font.pixelSize: 12 }
                                }
                            }
                            Flow {
                                visible: !!page.openTrace[modelData.round]
                                Layout.fillWidth: true
                                Layout.leftMargin: 14
                                spacing: 14
                                Repeater {
                                    model: modelData.items
                                    delegate: Label { required property var modelData; text: modelData.key + "：" + Number(modelData.avg).toFixed(1) + " 人"; color: Theme.secondary; font.pixelSize: 12 }
                                }
                            }
                        }
                    }
                }
                // 3 最终积分榜人数排布
                Label { text: "③ 最终积分榜人数排布"; color: Theme.secondary; font.pixelSize: 14; font.bold: true }
                Rectangle {
                    Layout.fillWidth: true; implicitHeight: standingGrid.implicitHeight + 24
                    radius: 6; color: Qt.alpha("#14213d", 0.7); border.color: Qt.alpha(Theme.own, 0.25)
                    ColumnLayout {
                        id: standingGrid
                        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 12
                        spacing: 6
                        RowLayout {
                            spacing: 18
                            Label { text: "积分"; color: Theme.secondary; font.pixelSize: 12; font.bold: true; Layout.preferredWidth: 60 }
                            Label { text: "平均人数"; color: Theme.secondary; font.pixelSize: 12; font.bold: true }
                        }
                        Flow {
                            Layout.fillWidth: true; spacing: 14
                            Repeater {
                                model: page.result ? page.result.standing : []
                                delegate: RowLayout {
                                    required property var modelData
                                    spacing: 8
                                    Label { text: String(modelData.score); color: Theme.muted; font.pixelSize: 12; Layout.preferredWidth: 32 }
                                    Label { text: Number(modelData.avg).toFixed(2); color: Theme.text; font.pixelSize: 12; Layout.preferredWidth: 60 }
                                }
                            }
                        }
                        Rectangle {
                            Layout.fillWidth: true; Layout.preferredHeight: 1; color: Qt.alpha(Theme.own, 0.2)
                        }
                        Label { objectName: "cutlineScore"; text: page.result ? ("第 " + page.result.cutScore + " 名..." ) : ""; visible: false }
                        Label { text: page.result ? ("踩线分（第 Z 名平均积分）：" + Number(page.result.cutScore).toFixed(2)) : ""; color: Theme.gold; font.pixelSize: 14; font.bold: true }
                    }
                }
            }
            Item { Layout.preferredHeight: 12 }
        }
    }
}
