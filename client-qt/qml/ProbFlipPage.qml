import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

// 金满壶翻牌小工具：已知起手含卡A与金满壶（固定 1 张），翻 X 张求翻到卡B的条件概率。
Item {
    id: page
    objectName: "potFlipPage"
    property int deckTotal: 40
    property int countA: 3
    property int countB: 3
    property int draws: 5
    property int flipX: 3
    property var result: null
    property string errorText: ""
    readonly property var resultValid: result !== null && result.possible !== false

    function calculate() { run() }
    function run() {
        errorText = ""
        const r = client.probability.calculateFlip(Number(deckTotal), Number(countA), Number(countB), Number(draws), Number(flipX))
        if (r.ok === undefined) { if (r.conditionalText === undefined) { errorText = r.error || "计算失败"; result = null; return } }
        if (r.error) { errorText = r.error; result = null; return }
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
                Label { text: "金满壶翻牌小工具"; color: Theme.text; font.pixelSize: 18; font.bold: true }
                Item { Layout.fillWidth: true }
            }
            Label {
                Layout.fillWidth: true; wrapMode: Text.Wrap; color: Theme.muted; font.pixelSize: 13; textFormat: Text.PlainText
                text: "已知起手牌中同时含有卡A与金满壶（固定 1 张），发动金满壶从卡组顶翻出 X 张卡，求其中含有卡B的条件概率。本工具独立于主计算器。"
            }
            Rectangle {
                Layout.fillWidth: true; implicitHeight: params.implicitHeight + 24
                color: Qt.alpha("#14213d", 0.64); radius: 6; border.color: Qt.alpha(Theme.own, 0.12)
                GridLayout {
                    id: params
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 12
                    columns: 2; columnSpacing: 18; rowSpacing: 10
                    Label { text: "卡组总数"; color: Theme.secondary; font.pixelSize: 13 }
                    TextField {
                        objectName: "flipDeckTotal"; Layout.preferredWidth: 120; implicitHeight: 30
                        text: String(page.deckTotal); color: Theme.text; selectByMouse: true
                        validator: IntValidator { bottom: 2; top: 999 }
                        background: Rectangle { radius: 4; color: Theme.input; border.color: parent.activeFocus ? Theme.accent(Window.window) : Theme.border }
                        onTextEdited: page.deckTotal = Number(text) || 0
                    }
                    Label { text: "卡A 数量（起手需至少 1 张）"; color: Theme.secondary; font.pixelSize: 13 }
                    TextField {
                        objectName: "flipCountA"; Layout.preferredWidth: 120; implicitHeight: 30
                        text: String(page.countA); color: Theme.text; selectByMouse: true
                        validator: IntValidator { bottom: 0; top: 999 }
                        background: Rectangle { radius: 4; color: Theme.input; border.color: parent.activeFocus ? Theme.accent(Window.window) : Theme.border }
                        onTextEdited: page.countA = Number(text) || 0
                    }
                    Label { text: "卡B 数量（翻到目标）"; color: Theme.secondary; font.pixelSize: 13 }
                    TextField {
                        objectName: "flipCountB"; Layout.preferredWidth: 120; implicitHeight: 30
                        text: String(page.countB); color: Theme.text; selectByMouse: true
                        validator: IntValidator { bottom: 0; top: 999 }
                        background: Rectangle { radius: 4; color: Theme.input; border.color: parent.activeFocus ? Theme.accent(Window.window) : Theme.border }
                        onTextEdited: page.countB = Number(text) || 0
                    }
                    Label { text: "起手数"; color: Theme.secondary; font.pixelSize: 13 }
                    TextField {
                        objectName: "flipDraws"; Layout.preferredWidth: 120; implicitHeight: 30
                        text: String(page.draws); color: Theme.text; selectByMouse: true
                        validator: IntValidator { bottom: 2; top: 999 }
                        background: Rectangle { radius: 4; color: Theme.input; border.color: parent.activeFocus ? Theme.accent(Window.window) : Theme.border }
                        onTextEdited: page.draws = Number(text) || 0
                    }
                    Label { text: "翻牌数 X"; color: Theme.secondary; font.pixelSize: 13 }
                    ComboBox {
                        objectName: "flipX"; Layout.preferredWidth: 120; implicitHeight: 30
                        model: ["3 张", "6 张"]
                        currentIndex: page.flipX === 6 ? 1 : 0
                        onActivated: page.flipX = currentIndex === 1 ? 6 : 3
                    }
                }
            }
            RowLayout {
                spacing: 10
                UiButton { objectName: "flipCalculate"; text: "计算"; primary: true; onClicked: page.calculate() }
                Label { visible: page.errorText !== ""; objectName: "flipError"; text: page.errorText; color: Theme.error; font.pixelSize: 13; Layout.fillWidth: true; wrapMode: Text.Wrap }
            }
            Rectangle {
                Layout.fillWidth: true; visible: page.result !== null
                implicitHeight: results.implicitHeight + 30
                radius: 6; color: Qt.alpha("#14213d", 0.8); border.color: Qt.alpha(Theme.own, 0.4)
                ColumnLayout {
                    id: results
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 14
                    spacing: 10
                    RowLayout {
                        Layout.fillWidth: true
                        Label { text: "翻到卡B的条件概率"; color: Theme.muted; font.pixelSize: 13; Layout.preferredWidth: 210 }
                        Label { objectName: "flipConditional"; text: page.result ? page.result.conditionalText : ""; color: Theme.own; font.pixelSize: 24; font.bold: true }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Label { text: "起手含 A + 金满壶的概率"; color: Theme.muted; font.pixelSize: 13; Layout.preferredWidth: 210 }
                        Label { objectName: "flipSetup"; text: page.result ? page.result.setupText : ""; color: Theme.text; font.pixelSize: 16 }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Label { text: "联合概率（含 A + 壶且翻到 B）"; color: Theme.muted; font.pixelSize: 13; Layout.preferredWidth: 210 }
                        Label { objectName: "flipJoint"; text: page.result ? page.result.jointText : ""; color: Theme.text; font.pixelSize: 16 }
                    }
                }
            }
            Item { Layout.preferredHeight: 12 }
        }
    }
}
