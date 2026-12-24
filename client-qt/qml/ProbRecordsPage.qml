import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs
import "Theme.js" as Theme

// 计算记录对比：列出主计算器保存的记录，勾选最多两条并排对比，可导出 CSV。
Item {
    id: page
    objectName: "recordsPage"
    property var records: []
    property var picked: []          // 记录的 createdAt（唯一）或索引
    property var comparison: null
    property string errorText: ""

    function refresh() {
        records = client.probability.calculationRecords()
        picked = []
        comparison = null
        errorText = ""
    }
    function toggle(index) {
        const key = index
        const at = picked.indexOf(key)
        const next = picked.slice()
        if (at >= 0) next.splice(at, 1)
        else { next.push(key); while (next.length > 2) next.shift() }
        picked = next
    }
    function compare() {
        errorText = ""; comparison = null
        if (picked.length !== 2) { errorText = "请勾选两条记录再对比"; return }
        const r = client.probability.compareRecords(picked[0], picked[1])
        if (!r.ok) { errorText = r.error || "对比失败"; return }
        comparison = r
    }
    function removeAll() {
        client.probability.clearRecords()
        refresh()
    }
    function exportCsv() {
        if (!records.length) { errorText = "暂无记录可导出"; return }
        exportDialog.open()
    }
    function formatProbability(record) {
        if (!record) return ""
        const p = Number(record.probability)
        return isNaN(p) ? "—" : p.toFixed(4) + "%"
    }
    function cardsSummary(record) {
        if (!record || !record.cards) return ""
        const parts = []
        for (const c of record.cards) if (Number(c.count) > 0) parts.push(c.name + "×" + c.count)
        return parts.join("、")
    }
    Component.onCompleted: refresh()
    Connections {
        target: client.probability
        function onRecordsChanged() { if (page.visible) page.refresh() }
    }

    FileDialog {
        id: exportDialog
        objectName: "recordsExportDialog"
        title: "导出计算记录"
        fileMode: FileDialog.SaveFile
        defaultSuffix: "csv"
        nameFilters: ["CSV 文件 (*.csv)"]
        onAccepted: {
            if (!client.probability.saveRecordsCsv(exportDialog.selectedFile.toString().replace("file:///", ""))) page.errorText = "导出失败，请检查目标路径是否可写"
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 10
        RowLayout {
            Layout.fillWidth: true
            Label { text: "计算记录对比"; color: Theme.text; font.pixelSize: 18; font.bold: true }
            Item { Layout.fillWidth: true }
            UiButton { objectName: "recordsRefresh"; text: "刷新列表"; outlined: true; onClicked: page.refresh() }
            UiButton { objectName: "recordsCompare"; text: "对比选中记录"; primary: true; onClicked: page.compare() }
            UiButton { objectName: "recordsExport"; text: "导出 CSV"; outlined: true; onClicked: page.exportCsv() }
            UiButton { objectName: "recordsClear"; text: "删除全部"; dangerous: true; outlined: true; onClicked: page.removeAll() }
        }
        Label {
            Layout.fillWidth: true; wrapMode: Text.Wrap; color: Theme.muted; font.pixelSize: 12; textFormat: Text.PlainText
            text: "勾选任意两条记录（最多两条），并排对比条件、概率与卡组构成差异。记录保存在玩家数据目录的 probability-records.json。"
        }
        Label { visible: page.errorText !== ""; objectName: "recordsError"; text: page.errorText; color: Theme.error; font.pixelSize: 13 }
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 26
            Label { text: ""; Layout.preferredWidth: 34 }
            Label { text: "日期"; color: Theme.secondary; font.pixelSize: 12; font.bold: true; Layout.preferredWidth: 140 }
            Label { text: "概率"; color: Theme.secondary; font.pixelSize: 12; font.bold: true; Layout.preferredWidth: 150 }
            Label { text: "方式"; color: Theme.secondary; font.pixelSize: 12; font.bold: true; Layout.preferredWidth: 150 }
            Label { text: "抽卡"; color: Theme.secondary; font.pixelSize: 12; font.bold: true; Layout.preferredWidth: 50 }
            Label { text: "条件"; color: Theme.secondary; font.pixelSize: 12; font.bold: true; Layout.fillWidth: true }
        }
        ListView {
            id: list
            objectName: "recordsList"
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 2
            model: page.records
            ScrollBar.vertical: SideraScrollBar {}
            delegate: Rectangle {
                required property var modelData
                required property int index
                width: list.width
                height: 34
                radius: 4
                color: page.picked.indexOf(index) >= 0 ? Qt.alpha(Theme.own, 0.16)
                     : index % 2 === 0 ? Qt.alpha("#16223e", 0.45) : "transparent"
                MouseArea { anchors.fill: parent; onClicked: page.toggle(index) }
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; spacing: 0
                    CheckBox {
                        objectName: "recordPick-" + index
                        checked: page.picked.indexOf(index) >= 0
                        onToggled: page.toggle(index)
                    }
                    Label { text: modelData.date || "—"; color: Theme.muted; font.pixelSize: 12; Layout.preferredWidth: 140; elide: Text.ElideRight }
                    Label { text: page.formatProbability(modelData); color: Theme.own; font.pixelSize: 13; font.bold: true; Layout.preferredWidth: 150 }
                    Label { text: modelData.method || ""; color: Theme.secondary; font.pixelSize: 12; Layout.preferredWidth: 150; elide: Text.ElideRight }
                    Label { text: String(modelData.draws || ""); color: Theme.muted; font.pixelSize: 12; Layout.preferredWidth: 50 }
                    Label { text: modelData.condition || ""; color: Theme.text; font.pixelSize: 12; Layout.fillWidth: true; elide: Text.ElideRight }
                }
            }
        }
        // 对比结果
        Rectangle {
            visible: page.comparison !== null
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(300, page.comparison ? 120 + page.comparison.cards.length * 24 : 120)
            radius: 6; color: Qt.alpha("#14213d", 0.8); border.color: Qt.alpha(Theme.own, 0.4)
            ScrollView {
                anchors.fill: parent; anchors.margins: 12
                clip: true
                contentWidth: availableWidth
                ColumnLayout {
                    width: parent.width
                    spacing: 6
                    Label { objectName: "recordsCompareTitle"; text: page.comparison ? ("概率 " + Number(page.comparison.probabilityA).toFixed(4) + "% → " + Number(page.comparison.probabilityB).toFixed(4) + "%（" + (page.comparison.probabilityDelta >= 0 ? "+" : "") + Number(page.comparison.probabilityDelta).toFixed(4) + "%）") : ""; color: Theme.own; font.pixelSize: 16; font.bold: true }
                    Label { text: page.comparison ? "条件 A：" + page.comparison.conditionA : ""; color: Theme.secondary; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true }
                    Label { text: page.comparison ? "条件 B：" + page.comparison.conditionB : ""; color: Theme.secondary; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true }
                    Label { text: "卡组构成差异（B − A）"; color: Theme.secondary; font.pixelSize: 12; font.bold: true }
                    Repeater {
                        model: page.comparison ? page.comparison.cards.filter(c => c.delta !== 0) : []
                        delegate: RowLayout {
                            required property var modelData
                            spacing: 12
                            Label { text: modelData.name; color: Theme.text; font.pixelSize: 12; Layout.preferredWidth: 180; elide: Text.ElideRight }
                            Label { text: modelData.a + " → " + modelData.b; color: Theme.muted; font.pixelSize: 12; Layout.preferredWidth: 90 }
                            Label { text: (modelData.delta > 0 ? "+" : "") + modelData.delta; color: modelData.delta > 0 ? Theme.increased : Theme.decreased; font.pixelSize: 12; font.bold: true }
                        }
                    }
                }
            }
        }
    }
}
