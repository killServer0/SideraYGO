import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

Item {
    id: panel
    objectName: "practiceControls"
    required property bool blocked
    readonly property alias exitButton: exitButton
    signal saveRequested()
    required property var interaction
    required property var hand
    readonly property bool canAdd: ready && visible && !takeover && client.session.practiceMode
        && !!client.session.request.serial && !client.session.request.localOnly && !client.session.info.finished
        && !client.session.request.placementPending && !client.session.request.summonPending && hand.length<100
    onVisibleChanged: if(!visible)picker.close()
    PracticeHandPicker {
        id: picker
        available: panel.canAdd
        width: Math.max(340,panel.width-4)
        x: panel.width-width-2
        y: -height-8
    }
    signal exitRequested()

    readonly property bool takeover: client.session.takeoverMode
    readonly property color accent: Theme.accent(Window.window)
    readonly property bool ready: !blocked && !client.engine.busy && !client.mycard.busy
    implicitHeight: body.implicitHeight + 20
    Rectangle { width: parent.width; height: 1; color: Theme.borderSoft }
    enabled: client.session.practiceMode

    ColumnLayout {
        id: body
        anchors.fill: parent
        anchors.margins: 10
        spacing: 8
        RowLayout {
            spacing: 4
            Rectangle { implicitWidth: 3; implicitHeight: 15; radius: 1; color: panel.accent }
            Label { text: panel.takeover ? "录像接管" : "对手手牌"; color: Theme.text; font.pixelSize: 17; font.bold: true }
            Label {
                visible: !panel.takeover
                text: panel.hand.length; color: Theme.opponent
                font.pixelSize: 17; font.bold: true; leftPadding: 5
            }
            Item { Layout.fillWidth: true }
            IconAction {
                objectName: "practiceAddHand"
                visible: !panel.takeover
                symbol: "search"; text: "添加卡片"; caption: true; compactCaption: true
                iconSize: 15
                Layout.preferredHeight: 28
                enabled: panel.canAdd
                onClicked: picker.open()
            }
        }
        Item {
            id: strip
            visible: !panel.takeover
            Layout.fillWidth: true
            readonly property real cardWidth: Math.min(46, Math.floor((width-12)/5))
            implicitHeight: cardWidth*254/177
            ListView {
                id: cards
                width: Math.min(plus.x-4,count*(strip.cardWidth+3))
                anchors.right: plus.left
                anchors.rightMargin: 4
                height: parent.height
                orientation: ListView.Horizontal
                boundsBehavior: Flickable.StopAtBounds
                spacing: 3
                clip: true
                model: panel.takeover ? [] : panel.hand
                onCountChanged: Qt.callLater(positionViewAtEnd)
                delegate: CardTile {
                    required property var modelData
                    required property int index
                    objectName: "opponentPreview-"+index
                    width: strip.cardWidth; height: strip.height
                    compact: true; showName: false
                    cardData: modelData
                    activatable: panel.interaction.activatable(modelData.instance)
                    selectable: panel.interaction.selectable(modelData.instance)
                    onClicked: {
                        client.activateCard(modelData.instance)
                        panel.interaction.activateCard(modelData.instance,this)
                    }
                }
                WheelHandler {
                    target: null
                    onWheel: event => cards.contentX=Math.max(0,Math.min(cards.contentWidth-cards.width,
                        cards.contentX-(event.pixelDelta.y || event.angleDelta.y/120*(strip.cardWidth+3))))
                }
            }
            AbstractButton {
                id: plus
                objectName: "practiceHandPlus"
                Accessible.name: "添加对手手牌"
                width: strip.cardWidth; height: strip.height
                x: Math.min(strip.width-width,(strip.width-width+cards.count*(width+3))/2)
                enabled: panel.canAdd; hoverEnabled: true
                background: Rectangle {
                    radius: 3; color: Qt.alpha(panel.accent,plus.hovered ? 0.17 : 0.06)
                    border.color: Qt.alpha(panel.accent,plus.hovered ? 1 : 0.5)
                }
                contentItem: Label {
                    text: "＋"; color: plus.enabled ? panel.accent : Theme.muted; font.pixelSize: 26
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                }
                onClicked: picker.open()
            }
        }
        Label {
            objectName: "takeoverPlayer"
            Layout.fillWidth: true; visible: panel.takeover
            text: client.session.info.finished ? "对局结束" : client.engine.busy || client.session.request.serial === undefined ? "正在处理…" : client.session.request.actingPlayer === 1 ? "当前操作：上方玩家" : "当前操作：下方玩家"
            color: client.session.request.actingPlayer === 1 ? Theme.opponent : panel.accent
            font.pixelSize: 16; font.bold: true
        }
        IconAction {
            id: retry
            objectName: "practiceRetry"
            text: panel.takeover ? "回到接管起点" : "恢复起手"; caption: true; symbol: "previous"
            hint: panel.takeover ? "恢复到本次接管的原始局面" : "恢复我方起手和牌序，对手回到空手"
            iconSize: 16; font.pixelSize: 15; font.weight: Font.DemiBold
            Layout.fillWidth: true; Layout.preferredHeight: 36
            enabled: panel.ready && (panel.takeover || client.engine.openingCodes.length > 0)
            idleInk: panel.accent
            background: ActionBeam {
                width: Math.min(parent.width, 154)
                anchors.horizontalCenter: parent.horizontalCenter
                tone: panel.accent
                opacity: !retry.enabled ? 0 : retry.down ? 0.3 : retry.hovered ? 1 : 0.56
            }
            onClicked: client.engine.retrySameDeal()
        }
        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.borderSoft }
        RowLayout {
            Layout.fillWidth: true
            spacing: 2
            component Tool: IconAction {
                Layout.fillWidth: true
                Layout.preferredWidth: 36
                Layout.preferredHeight: 36
                iconSize: 22
                enabled: panel.ready
            }
            Tool {
                objectName: "homeUndo"; text: "撤销上一步"; symbol: "undo"
                enabled: panel.ready && client.engine.canUndo
                onClicked: client.engine.undoPractice()
            }
            Tool {
                objectName: "takeoverSwap"; visible: panel.takeover
                text: "切换视角"; symbol: "swap"
                onClicked: client.engine.swapTakeoverView()
            }
            Tool {
                visible: !panel.takeover
                objectName: "practiceRestart"; text: "重新开始"; symbol: "reset"
                hint: client.engine.fixedOpening ? "重新开始，保留自选起手并洗牌" : "重新开始，随机换手"
                onClicked: client.engine.restartCurrentPractice()
            }
            Tool {
                objectName: "practiceSaveReplay"; text: "保存录像"; symbol: "replay-save"
                enabled: !panel.blocked && client.engine.canSavePractice
                onClicked: panel.saveRequested()
            }
            Rectangle { implicitWidth: 1; implicitHeight: 18; color: Theme.border }
            Tool {
                id: exitButton
                objectName: "homeRestart"; text: panel.takeover ? "退出接管" : "退出练习"; symbol: "exit-practice"; dangerous: true
                hint: panel.blocked ? "" : text
                onClicked: panel.exitRequested()
            }
        }
    }
}
