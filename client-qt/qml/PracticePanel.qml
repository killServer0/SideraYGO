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
    signal editRequested()
    signal exitRequested()

    readonly property bool takeover: client.session.takeoverMode
    readonly property color accent: Theme.accent(Window.window)
    readonly property var opening: client.engine.openingCodes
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
            Label { text: panel.takeover ? "录像接管" : "本局起手"; color: Theme.text; font.pixelSize: 17; font.bold: true }
            Item { Layout.fillWidth: true }
            IconAction {
                objectName: "practiceEditOpening"
                visible: !panel.takeover
                symbol: "edit"; text: "调整"; caption: true; compactCaption: true
                hint: "自选起手与换备"
                iconSize: 15
                Layout.preferredHeight: 28
                enabled: panel.ready
                onClicked: panel.editRequested()
            }
        }
        Item {
            id: strip
            visible: !panel.takeover
            Layout.fillWidth: true
            readonly property int count: panel.opening.length
            readonly property int columns: count > 10 ? Math.ceil(count/2) : Math.max(1,count)
            readonly property real cardWidth: Math.min(46, Math.floor((width-8)/5))
            readonly property real cardHeight: cardWidth*254/177
            readonly property real step: Math.min(cardWidth+3, (width-cardWidth)/Math.max(1,columns-1))
            implicitHeight: count > 10 ? 2*cardHeight+5 : cardHeight
            Repeater {
                model: panel.opening
                delegate: Item {
                    id: slot
                    required property int index
                    required property int modelData
                    objectName: "openingPreview-"+index
                    readonly property int column: index%strip.columns
                    readonly property int rowCount: Math.min(strip.columns,strip.count-index+column)
                    x: (strip.width-strip.cardWidth-(rowCount-1)*strip.step)/2+column*strip.step
                    y: index < strip.columns ? 0 : strip.cardHeight+5
                    width: column === rowCount-1 ? strip.cardWidth : strip.step
                    height: strip.cardHeight
                    z: card.hovered ? 1 : 0
                    // 置顶时保留原命中宽度，连续划过重叠的卡也能逐张查看。
                    CardTile {
                        id: card
                        width: strip.cardWidth; height: strip.cardHeight
                        containmentMask: Item { width: Math.min(slot.width,card.width); height: card.height }
                        cardData: client.cardInfo(slot.modelData)
                        compact: true; showName: false; previewByCode: true
                        previewContext: ({player:0,instance:client.engine.openingInstances[slot.index] || 0})
                        onClicked: client.inspectEffect({code:slot.modelData,player:0,instance:previewContext.instance})
                        Rectangle {
                            anchors.fill: parent; anchors.margins: -1
                            visible: card.hovered
                            color: "transparent"; border.color: panel.accent; radius: 2
                        }
                    }
                }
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
            text: panel.takeover ? "回到接管起点" : "原局重练"; caption: true; symbol: "previous"
            hint: panel.takeover ? "恢复到本次接管的原始局面" : "保留起手和牌序，从头练习"
            iconSize: 16; font.pixelSize: 15; font.weight: Font.DemiBold
            Layout.fillWidth: true; Layout.preferredHeight: 36
            enabled: panel.ready && (panel.takeover || panel.opening.length > 0)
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
