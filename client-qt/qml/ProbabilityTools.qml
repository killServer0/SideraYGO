import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

// 概率工具工作区：左侧导航 + 右侧当前工具页。全屏覆盖在首页之上，不改变对局状态机。
Item {
    id: root
    objectName: "probabilityTools"
    visible: false
    anchors.fill: parent
    z: 1600
    property int currentIndex: 0
    readonly property var pages: [
        { title: "主计算器", icon: "calc" },
        { title: "金满壶小工具", icon: "pot" },
        { title: "上手率分析", icon: "rate" },
        { title: "换备模拟", icon: "side" },
        { title: "计算记录对比", icon: "records" },
        { title: "出线计算", icon: "cutline" },
        { title: "强贪壶统计", icon: "desires" }
    ]
    readonly property bool busy: client.probability.busy
    property string toast: ""
    property var slots: [{ name: "", count: 0 }, { name: "", count: 0 }, { name: "", count: 0 }]
    function open() {
        // 首次打开时若卡位为空，自动带入当前卡组，避免玩家从零手工录入。
        const empty = !root.slots || root.slots.every(s => !s.name || Number(s.count) <= 0)
        if (empty && calcPage && client.deckEditor && client.deckEditor.data && client.deckEditor.data.main.length > 0) {
            calcPage.importCurrentDeck()
        }
        visible = true
        toast = ""
    }
    function close() { if (busy) { client.probability.cancel(); } visible = false; toast = "" }
    function showMessage(text) { toast = text; toastTimer.restart() }
    function switchTo(index) { currentIndex = index }

    // 半透明遮罩，拦截底层对局输入
    Rectangle {
        anchors.fill: parent
        color: Qt.alpha("#050b1a", 0.86)
        MouseArea { anchors.fill: parent; hoverEnabled: true }
    }
    Rectangle {
        id: shell
        anchors.fill: parent
        // 用统一的 2% 边距常量，避免由自身尺寸推导边距导致的锚定绑定环。
        readonly property real shellInset: Math.round(Math.min(root.width, root.height) * 0.02)
        anchors.margins: shellInset
        radius: 12
        color: Qt.alpha("#0e1930", 0.94)
        border.color: Qt.alpha(Theme.own, 0.22)
        border.width: 1
        Rectangle {
            id: titleBar
            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
            height: 54
            color: "transparent"
            radius: 12
            RowLayout {
                anchors.fill: parent; anchors.leftMargin: 20; anchors.rightMargin: 14
                spacing: 10
                Label { text: "概率工具"; color: Theme.text; font.pixelSize: 20; font.bold: true }
                Label {
                    text: "计算起手/抽卡概率、壶期望、换备与出线"
                    color: Theme.muted; font.pixelSize: 12; Layout.fillWidth: true; elide: Text.ElideRight
                }
                Label {
                    objectName: "toolsBusyText"
                    visible: root.busy
                    text: "计算中 " + client.probability.progress + "%"
                    color: Theme.own; font.pixelSize: 13
                }
                UiButton {
                    objectName: "toolsCancel"
                    visible: root.busy
                    text: "取消"; outlined: true
                    onClicked: client.probability.cancel()
                }
                IconAction {
                    objectName: "toolsClose"; symbol: "close"; text: "关闭概率工具"
                    onClicked: root.close()
                }
            }
        }
        RowLayout {
            anchors.fill: parent
            anchors.topMargin: titleBar.height
            anchors.leftMargin: 12; anchors.rightMargin: 12; anchors.bottomMargin: 12
            spacing: 12
            // 左侧导航
            Rectangle {
                id: sideNav
                Layout.preferredWidth: 176
                Layout.fillHeight: true
                radius: 8
                color: Qt.alpha("#14213d", 0.82)
                border.color: Qt.alpha(Theme.own, 0.12)
                Column {
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 8
                    spacing: 4
                    Repeater {
                        model: root.pages
                        delegate: AbstractButton {
                            id: navButton
                            required property var modelData
                            required property int index
                            objectName: "toolsNav-" + index
                            width: parent.width; height: 42
                            hoverEnabled: true
                            onClicked: root.switchTo(index)
                            background: Rectangle {
                                radius: 6
                                color: root.currentIndex === index ? Qt.alpha(Theme.own, 0.16)
                                     : navButton.hovered ? Qt.alpha(Theme.own, 0.08) : "transparent"
                                Rectangle {
                                    visible: root.currentIndex === index
                                    width: 3; height: 22; radius: 2; color: Theme.own
                                    anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                                }
                            }
                            contentItem: Text {
                                leftPadding: 18
                                text: navButton.modelData.title
                                color: root.currentIndex === index ? Theme.own : Theme.text
                                font.pixelSize: 14
                                font.weight: root.currentIndex === index ? Font.DemiBold : Font.Normal
                                verticalAlignment: Text.AlignVCenter
                            }
                        }
                    }
                }
                Label {
                    anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                    anchors.margins: 12
                    text: "概率计算只供构筑参考，结果不保证对局胜负。"
                    color: Theme.muted; font.pixelSize: 11; wrapMode: Text.Wrap
                }
            }
            // 右侧内容
            Rectangle {
                id: contentPane
                Layout.fillWidth: true; Layout.fillHeight: true
                radius: 8
                color: Qt.alpha("#0b1528", 0.6)
                border.color: Qt.alpha(Theme.own, 0.1)
                StackLayout {
                    anchors.fill: parent; anchors.margins: 4
                    currentIndex: root.currentIndex
                    ProbCalculatorPage {
                        id: calcPage
                        objectName: "probabilityCalculator"
                        sharedSlots: root.slots
                        onSlotsModified: list => root.slots = list
                    }
                    ProbFlipPage { objectName: "potFlipTool" }
                    ProbRatePage { objectName: "handRateAnalysis"; sharedSlots: root.slots }
                    ProbSidePage { objectName: "sideSimulator"; sharedSlots: root.slots }
                    ProbRecordsPage { objectName: "calculationRecords" }
                    ProbCutlinePage { objectName: "swissCutline" }
                    ProbDesiresPage { objectName: "desiresStats"; sharedSlots: root.slots }
                }
            }
        }
    }
    Rectangle {
        visible: root.toast !== ""
        anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 46
        width: Math.min(parent.width - 80, toastText.implicitWidth + 32); height: 36; radius: 18
        color: Qt.alpha("#16223e", 0.96); border.color: Qt.alpha(Theme.own, 0.4)
        Label { id: toastText; anchors.centerIn: parent; text: root.toast; color: Theme.text; font.pixelSize: 13 }
    }
    Timer { id: toastTimer; interval: 2600; onTriggered: root.toast = "" }
    // 仅在工具页可见时拦截 Esc 关闭；Tab 焦点仍走 TabFocusFilter。
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) { root.close(); event.accepted = true }
    }
    focus: true
    onVisibleChanged: if (visible) forceActiveFocus()
}
