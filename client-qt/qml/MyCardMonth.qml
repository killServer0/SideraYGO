import QtQuick
import QtQuick.Layouts
import "Theme.js" as Theme

Item {
    id: panel
    required property var account
    required property bool lookupEnabled
    readonly property var stats: account.monthStats || ({})
    readonly property var games: stats.points || []
    readonly property int count: games.length
    readonly property bool ready: count > 0 && stats.opening !== undefined
    readonly property var scores: ready ? [stats.opening].concat(games.map(g => g.score)) : []
    readonly property int offset: account.monthOffset || 0
    readonly property bool historical: offset < 0
    readonly property int rank: historical ? (stats.rank || -1) : rating.rank
    readonly property real latest: count ? games[count - 1].score : historical ? -1 : rating.points
    readonly property real change: ready ? latest - stats.opening : 0
    readonly property real peak: ready ? Math.max(...scores) : 0
    readonly property real low: ready ? Math.min(...scores) : 0
    readonly property real step: Math.max(5, Math.ceil((peak - low) / 4 / 5) * 5)
    readonly property real middle: (peak + low) / 2
    function signed(n) { return (n > 0 ? "+" : "") + n.toFixed(2) }

    AccountRating {
        id: rating
        objectName: "monthRating"
        lookupEnabled: panel.lookupEnabled
        accountName: panel.account.username
    }
    component Caption: Text {
        font.pixelSize: 13
        color: Theme.muted
        textFormat: Text.PlainText
    }
    component NumberText: Text {
        font.family: "Microsoft YaHei UI"
        font.pixelSize: 21
        font.weight: Font.DemiBold
        color: Theme.text
    }

    Row {
        y: -4; spacing: 3
        Caption {
            text: "PT 走势"; color: Theme.text; font.bold: true; font.pixelSize: 16
            anchors.verticalCenter: parent.verticalCenter; rightPadding: 10
        }
        IconAction {
            objectName: "monthPrevious"
            symbol: "back"; text: "上个月"; width: 30; height: 28; iconSize: 16
            enabled: !!panel.account.hasPreviousMonth
            onClicked: panel.account.selectMonth(panel.offset - 1)
        }
        Caption {
            objectName: "monthLabel"
            text: panel.account.monthLabel || "本月"; color: Theme.secondary
            width: 92; horizontalAlignment: Text.AlignHCenter
            anchors.verticalCenter: parent.verticalCenter
        }
        IconAction {
            objectName: "monthNext"
            symbol: "forward"; text: "下个月"; width: 30; height: 28; iconSize: 16
            enabled: panel.historical
            onClicked: panel.account.selectMonth(panel.offset + 1)
        }
        UiButton {
            objectName: "monthToday"
            visible: panel.historical
            text: "本月"; height: 28; width: 52; font.pixelSize: 12
            onClicked: panel.account.selectMonth(0)
        }
    }
    Row {
        y: 26; spacing: 12
        NumberText {
            id: current
            objectName: "monthCurrent"
            text: panel.latest >= 0 ? panel.latest.toFixed(2) : "—"
            font.pixelSize: 32; color: Theme.own
        }
        Caption {
            anchors.baseline: current.baseline
            visible: panel.ready
            text: "较月初 " + panel.signed(panel.change)
            color: panel.change < 0 ? Theme.opponent : Theme.increased
        }
    }
    Column {
        anchors.right: parent.right; y: 3; spacing: 4
        Caption { anchors.right: parent.right; text: panel.historical ? "结算排名" : "当前排名" }
        NumberText { anchors.right: parent.right; objectName: "monthRank"; text: panel.rank > 0 ? "#" + panel.rank : "—" }
    }

    Rectangle {
        id: chart
        anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 82; bottom: metrics.top; bottomMargin: 16 }
        color: Qt.alpha(Theme.canvas, 0.42); radius: 10
        Column {
            anchors.centerIn: parent; spacing: 12
            visible: !panel.ready
            Caption {
                objectName: "monthMessage"
                anchors.horizontalCenter: parent.horizontalCenter
                readonly property string period: panel.historical ? "该月" : "本月"
                text: panel.account.monthLoading ? "正在加载" + period + "走势…"
                    : !panel.stats.points ? period + "战绩暂时无法加载"
                    : !panel.count ? period + "暂无计分对局" : "月初分数暂时无法加载"
            }
            UiButton {
                objectName: "monthRetry"
                anchors.horizontalCenter: parent.horizontalCenter
                visible: !panel.account.monthLoading && (!panel.stats.points || panel.count > 0)
                text: "重试"
                onClicked: panel.account.selectMonth(panel.offset)
            }
        }
        Item {
            id: plot
            objectName: "monthPlot"
            visible: panel.ready
            anchors { fill: parent; leftMargin: 58; rightMargin: 23; topMargin: 35; bottomMargin: 31 }
            readonly property var values: panel.scores
            property int selected: -1
            readonly property int active: selected >= 0 && selected <= panel.count ? selected : -1
            function px(i) { return width * i / Math.max(1, panel.count) }
            function py(v) { return height * (0.5 - (v - panel.middle) / (panel.step * 4)) }
            onValuesChanged: { selected = -1; line.requestPaint() }
            Repeater {
                model: 5
                Rectangle {
                    required property int index
                    y: index * plot.height / 4; width: plot.width; height: 1
                    color: Qt.alpha(Theme.muted, 0.15)
                    Caption {
                        anchors { right: parent.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                        font.pixelSize: 11
                        text: Math.round(panel.middle + (2 - index) * panel.step)
                    }
                }
            }
            Repeater {
                model: Math.min(4, panel.count) + 1
                Caption {
                    required property int index
                    readonly property int game: Math.round(index * panel.count / Math.max(1, Math.min(4, panel.count)))
                    x: plot.px(game) - width / 2; y: plot.height + 7
                    text: game === 0 ? "月初" : game === panel.count ? game + " 场" : game
                    font.pixelSize: 11
                }
            }
            Canvas {
                id: line
                anchors.fill: parent
                anchors.margins: -4
                antialiasing: true
                onVisibleChanged: if (visible) requestPaint()
                onPaint: {
                    const c = getContext("2d")
                    c.reset()
                    if (!panel.ready) return
                    c.translate(4, 4)
                    c.beginPath()
                    c.moveTo(0, plot.py(plot.values[0]))
                    for (let i = 1; i < plot.values.length; ++i)
                        c.lineTo(plot.px(i), plot.py(plot.values[i]))
                    c.lineWidth = 2.2
                    c.lineJoin = "round"
                    c.strokeStyle = Theme.own
                    c.stroke()
                    c.lineTo(plot.width, plot.height)
                    c.lineTo(0, plot.height)
                    c.closePath()
                    const fill = c.createLinearGradient(0, 0, 0, plot.height)
                    fill.addColorStop(0, "#504fe0ff")
                    fill.addColorStop(1, "#054fe0ff")
                    c.fillStyle = fill
                    c.fill()
                }
            }
            Rectangle {
                visible: plot.active >= 0
                x: plot.px(plot.active); height: parent.height; width: 1; color: Theme.secondary
            }
            Repeater {
                model: panel.ready ? [0, panel.count, plot.values.indexOf(panel.peak), plot.active] : []
                Rectangle {
                    required property int index
                    required property int modelData
                    visible: modelData >= 0
                    width: index === 0 ? 7 : 9; height: width; radius: width / 2
                    x: plot.px(modelData) - radius
                    y: plot.py(plot.values[modelData] || 0) - radius
                    border.width: 1.5; border.color: Theme.canvas
                    color: index === 3 ? "white" : index === 2 ? Theme.gold : Theme.own
                }
            }
            Caption {
                objectName: "monthDetail"
                y: -27; x: -44
                color: plot.active < 0 ? Theme.muted : Theme.text
                text: {
                    if (!panel.ready || panel.stats.opening === undefined) return ""
                    if (plot.active <= 0) return "月初  " + panel.stats.opening.toFixed(2)
                    const g = panel.games[plot.active - 1]
                    if (!g) return ""
                    return "第 " + plot.active + " 场    " + g.time + "    " + g.score.toFixed(2) + " PT    " + panel.signed(g.delta)
                }
            }
            Caption {
                visible: plot.active < 0
                anchors.right: parent.right; y: -27
                text: "最高  " + panel.peak.toFixed(2); color: Theme.gold
            }
            MouseArea {
                anchors.fill: parent; anchors.margins: -9
                hoverEnabled: true
                onPositionChanged: mouse => plot.selected = Math.max(0, Math.min(panel.count,
                    Math.round((mouse.x - 9) * panel.count / plot.width)))
                onExited: plot.selected = -1
                onClicked: plot.forceActiveFocus()
            }
            activeFocusOnTab: true
            Keys.onLeftPressed: selected = Math.max(0, (active < 0 ? panel.count : active) - 1)
            Keys.onRightPressed: selected = active < 0 ? panel.count : Math.min(panel.count, active + 1)
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Home || event.key === Qt.Key_End) {
                    selected = event.key === Qt.Key_Home ? 0 : panel.count
                    event.accepted = true
                }
            }
            onActiveFocusChanged: if (!activeFocus) selected = -1
        }
    }
    RowLayout {
        id: metrics
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: 4 }
        spacing: 0
        Repeater {
            model: [
                ["计分场次", panel.stats.points ? panel.count : "—"],
                ["胜场", panel.stats.points ? panel.stats.wins : "—"],
                ["胜率", panel.count ? (100 * panel.stats.wins / panel.count).toFixed(2) + "%" : "—"]
            ]
            Column {
                required property var modelData
                required property int index
                Layout.preferredWidth: panel.width / 3
                spacing: 4
                Caption { text: modelData[0] }
                NumberText { objectName: "monthMetric" + index; text: modelData[1] }
            }
        }
    }
}
