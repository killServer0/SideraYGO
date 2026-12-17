import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

Rectangle {
    id: panel
    required property var session
    readonly property color accent: Theme.accent(Window.window)
    readonly property var turns: session.replayTurnStarts || []
    readonly property int previewTurn: slider.pressed
        ? turns.filter(step=>step<=Math.round(slider.value)).length : session.info.turn || 0
    readonly property bool playing: session.replayPlaying
    readonly property bool atEnd: session.replayLength > 0 && session.replayPosition >= session.replayLength
    readonly property real inset: Math.min(16, width * 0.055)
    radius: 15
    color: Theme.surface(Window.window)
    border.color: Theme.border

    component PairButton: IconAction {
        iconSize: 16
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        Layout.minimumWidth: 0
        Layout.preferredHeight: 36
        font.pixelSize: 14
        leftPadding: 2; rightPadding: 2
    }
    component Transport: UiButton {
        id: control
        required property string symbol
        property bool main: false
        width: main ? 54 : 42
        height: width
        anchors.verticalCenter: parent.verticalCenter
        Accessible.name: text
        ToolTip.visible: hovered
        ToolTip.text: text
        background: Rectangle {
            radius: width/2
            color: control.down ? Theme.primaryDown : control.main ? panel.accent
                : control.hovered ? Theme.buttonHover : Theme.button
            border.color: control.visualFocus ? Theme.text : control.main ? "transparent" : Theme.borderSoft
        }
        contentItem: Item {
            ControlIcon {
                anchors.centerIn: parent
                width: control.main ? 26 : 20; height: width
                kind: control.symbol
                ink: control.main || control.down ? Theme.primaryInk : control.enabled ? Theme.text : Theme.disabledText
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: panel.inset
        spacing: 0
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 26
            spacing: 7
            ControlIcon { width: 20; height: 20; kind: "film"; ink: panel.accent }
            Label { text: "录像回放"; font.pixelSize: 16; font.bold: true; color: Theme.text }
            Item { Layout.fillWidth: true }
            Rectangle { width: 6; height: 6; radius: 3; color: panel.playing ? panel.accent : Theme.muted }
            Label {
                text: panel.playing ? "播放中" : panel.atEnd ? "已结束" : "已暂停"
                color: panel.playing ? panel.accent : Theme.secondary
                font.pixelSize: 13
            }
        }
        Item { Layout.fillHeight: true }
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            Label {
                text: panel.previewTurn > 0 ? "第 " + panel.previewTurn + " 回合" : "开局"
                color: Theme.gold; font.pixelSize: 15; font.weight: Font.DemiBold
            }
            Label {
                objectName: "replayProgress"
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignRight
                text: Math.round(slider.value) + " / " + panel.session.replayLength + " 步"
                color: slider.pressed ? panel.accent : Theme.secondary
                font.pixelSize: 13
            }
        }
        Slider {
            id: slider
            objectName: "replaySlider"
            Accessible.name: "录像进度"
            Layout.fillWidth: true
            Layout.preferredHeight: 26
            padding: 0
            from: 1; to: Math.max(1,panel.session.replayLength); stepSize: 1
            value: panel.session.replayPosition
            background: Rectangle {
                y: (slider.height-height)/2
                width: slider.width; height: 5; radius: 2.5
                color: Theme.buttonHover
                Rectangle {
                    width: slider.visualPosition * parent.width; height: parent.height
                    color: panel.accent; radius: parent.radius
                }
                Repeater {
                    model: {
                        const ticks=[]
                        for(const step of panel.turns) {
                            const x=(step-1)*slider.availableWidth/Math.max(1,slider.to-1)
                            if(!ticks.length || x-ticks[ticks.length-1]>=6)ticks.push(x)
                        }
                        return ticks
                    }
                    Rectangle {
                        required property real modelData
                        x:modelData; width:1; height:9; y:-2
                        color:Theme.secondary
                    }
                }
            }
            handle: Rectangle {
                x: slider.visualPosition * (slider.availableWidth-width)
                y: (slider.height-height)/2
                width: 15; height: width; radius: width/2
                color: slider.pressed || slider.hovered ? Theme.text : panel.accent
                border.width: 2; border.color: slider.visualFocus ? Theme.text : Theme.primaryInk
            }
            // 拖动只预览步数，松开时重建一次场面。
            function commitPosition() {
                const step = Math.round(value)
                if(step !== panel.session.replayPosition) panel.session.seekReplay(step)
            }
            onPressedChanged: {
                if(!pressed) commitPosition()
                else if(panel.playing) panel.session.playReplay(false)
            }
            onMoved: if(!pressed) commitPosition()
        }
        Item { Layout.fillHeight: true }
        Row {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredHeight: 54
            spacing: Math.min(26, panel.width * 0.08)
            Transport {
                objectName: "replayPrevious"; text: "上一步"; symbol: "previous"
                enabled: panel.session.replayPosition > 1
                onClicked: panel.session.seekReplay(panel.session.replayPosition - 1)
            }
            Transport {
                objectName: "replayPlay"; main: true
                text: panel.playing ? "暂停" : panel.atEnd ? "重新播放" : "播放"
                symbol: panel.playing ? "pause" : panel.atEnd ? "reset" : "play"
                onClicked: panel.session.playReplay(!panel.playing)
            }
            Transport {
                objectName: "replayNext"; text: "下一步"; symbol: "next"
                enabled: panel.session.replayPosition < panel.session.replayLength
                onClicked: { panel.session.playReplay(false); panel.session.stepReplay() }
            }
        }
        Item { Layout.fillHeight: true }
        RowLayout {
            Layout.fillWidth: true; spacing: 8
            PairButton {
                objectName: "replayPreviousTurn"; text: "上一回合"; symbol: "back"; caption: true
                enabled: panel.session.info.turn > 1
                onClicked: panel.session.seekReplayTurn(panel.session.info.turn - 1)
            }
            PairButton {
                objectName: "replayNextTurn"; text: "下一回合"; symbol: "forward"; caption: true; iconAfter: true
                enabled: panel.session.info.turn < panel.session.replayTurnCount
                onClicked: panel.session.seekReplayTurn(panel.session.info.turn + 1)
            }
        }
        Item { Layout.fillHeight: true }
        TabBar {
            id: speed
            objectName: "replaySpeed"
            Accessible.name: "播放倍速"
            Layout.fillWidth: true; Layout.preferredHeight: 36
            readonly property var rates: [0.5, 1, 2, 4]
            readonly property string currentText: currentItem ? currentItem.text : ""
            currentIndex: rates.indexOf(panel.session.replaySpeed)
            onCurrentIndexChanged: if(visible && currentIndex >= 0 && rates[currentIndex] !== panel.session.replaySpeed)
                panel.session.replaySpeed = rates[currentIndex]
            background: Rectangle { radius: 10; color: Theme.input; border.color: Theme.borderSoft }
            padding: 3; spacing: 2
            Repeater {
                model: speed.rates
                TabButton {
                    id: rate
                    required property real modelData
                    objectName: "replayRate-" + modelData
                    text: modelData + "×"
                    height: speed.availableHeight
                    background: Rectangle {
                        radius: 7
                        color: rate.checked ? panel.accent : rate.hovered ? Theme.buttonHover : "transparent"
                        border.color: rate.visualFocus ? Theme.text : "transparent"
                    }
                    contentItem: Text {
                        text: rate.text
                        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                        font.pixelSize: 14; font.bold: rate.checked
                        color: rate.checked ? Theme.primaryInk : Theme.secondary
                    }
                }
            }
        }
        Item { Layout.fillHeight: true }
        Rectangle { Layout.fillWidth: true; height: 1; color: Theme.borderSoft }
        Item { Layout.fillHeight: true }
        RowLayout {
            Layout.fillWidth: true; spacing: 8
            PairButton { objectName: "replaySwap"; text: "切换视角"; caption: true; symbol: "swap"; iconSize: 16; onClicked: panel.session.swapReplayView() }
            PairButton { objectName: "replayExit"; text: "退出录像"; caption: true; symbol: "exit-practice"; iconSize: 16; onClicked: panel.session.leave() }
        }
    }
}
