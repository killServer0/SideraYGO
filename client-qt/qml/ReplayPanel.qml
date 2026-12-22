import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

Rectangle {
    id: panel
    required property var session
    property var exporter: null
    property var engine: null
    property bool showChat: false
    property bool copyFailed: false
    readonly property bool availableChat: !!session.hasReplayChat
    onAvailableChatChanged: {
        showChat=false
        withChat.checked=false
        copyFailed=false
    }
    property int firstStep: 1
    property int lastStep: 0
    readonly property int endStep: lastStep || session.replayLength
    readonly property bool clipped: firstStep>1 || endStep<session.replayLength
    readonly property bool exporting: !!exporter && exporter.busy
    readonly property bool hasVideo: !!exporter && !!String(exporter.folder)
    function resetRange() {
        firstStep=1
        lastStep=0
    }
    onVisibleChanged: if(!visible && exporter)exporter.clearError()
    ToolTip.visible: visible && !!exporter?.error
    ToolTip.text: exporter?.error || ""
    ToolTip.timeout: 6000
    Connections {
        target: panel.session
        function onChanged() {
            if(!panel.session.replayMode && (panel.firstStep!==1 || panel.lastStep))panel.resetRange()
        }
    }
    readonly property color accent: Theme.accent(Window.window)
    readonly property var turns: session.replayTurnStarts || []
    readonly property int previewTurn: slider.pressed
        ? turns.filter(step=>step<=Math.round(slider.value)).length : session.info.turn || 0
    readonly property bool playing: session.replayPlaying
    readonly property bool atEnd: session.replayLength > 0 && session.replayPosition >= session.replayLength
    readonly property real inset: Math.min(16, width * 0.055)
    color: "transparent"
    Rectangle { width: parent.width; height: 1; color: Theme.borderSoft }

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
        background: GlassAction { control: parent; primary: parent.main; radius: width / 2 }
        contentItem: Item {
            ControlIcon {
                anchors.centerIn: parent
                width: control.main ? 26 : 20; height: width
                kind: control.symbol
                ink: control.labelInk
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
            UiButton {
                objectName: "toggleReplayChat"
                visible: panel.availableChat
                text: panel.showChat ? "记录" : "聊天"
                flat: true; leftPadding: 3; rightPadding: 3
                onClicked: panel.showChat=!panel.showChat
            }
            Rectangle { visible: !panel.availableChat; width: 6; height: 6; radius: 3; color: panel.playing ? panel.accent : Theme.muted }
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
                Rectangle {
                    visible: panel.clipped
                    readonly property real step: (slider.width-slider.handle.width)/Math.max(1,slider.to-1)
                    x: slider.handle.width/2+(panel.firstStep-1)*step
                    width: Math.max(2,(panel.endStep-panel.firstStep)*step)
                    height: 3; y: 8; radius: 1.5; color: Theme.gold
                    Rectangle { width: 2; height: 8; y: -5; color: Theme.gold }
                    Rectangle { anchors.right: parent.right; width: 2; height: 8; y: -5; color: Theme.gold }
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
            readonly property var rates: [0.5, 1, 1.5, 2, 4]
            readonly property string currentText: currentItem ? currentItem.text : ""
            currentIndex: rates.indexOf(panel.session.replaySpeed)
            onCurrentIndexChanged: if(visible && currentIndex >= 0 && rates[currentIndex] !== panel.session.replaySpeed)
                panel.session.replaySpeed = rates[currentIndex]
            background: null
            padding: 3; spacing: 2
            Repeater {
                model: speed.rates
                TabButton {
                    id: rate
                    required property real modelData
                    objectName: "replayRate-" + modelData
                    text: modelData + "×"
                    height: speed.availableHeight
                    background: GlassAction { control: rate }
                    contentItem: Text {
                        text: rate.text
                        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                        font.pixelSize: 14; font.bold: rate.checked
                        color: rate.checked ? panel.accent : Theme.secondary
                    }
                }
            }
        }
        Item { Layout.fillHeight: true }
        Rectangle { Layout.fillWidth: true; height: 1; color: Theme.borderSoft }
        Item { Layout.fillHeight: true }
        RowLayout {
            Layout.fillWidth: true; spacing: 3
            UiButton {
                objectName: "clipStart"
                Layout.fillWidth: true; Layout.preferredWidth: 1
                leftPadding: 2; rightPadding: 2; flat: true
                text: "起点 " + panel.firstStep
                ToolTip.visible: hovered
                ToolTip.text: "将当前步设为起点"
                onClicked: {
                    panel.firstStep=panel.session.replayPosition
                    if(panel.endStep<panel.firstStep)panel.lastStep=0
                }
            }
            Label { text: "—"; color: Theme.muted }
            UiButton {
                objectName: "clipEnd"
                Layout.fillWidth: true; Layout.preferredWidth: 1
                leftPadding: 2; rightPadding: 2; flat: true
                text: "终点 " + panel.endStep
                ToolTip.visible: hovered
                ToolTip.text: "将当前步设为终点"
                onClicked: {
                    panel.lastStep=panel.session.replayPosition
                    if(panel.firstStep>panel.lastStep)panel.firstStep=1
                }
            }
            IconAction {
                objectName: "clipReset"
                symbol: "reset"; text: "恢复整局"; iconSize: 15
                enabled: panel.clipped
                onClicked: panel.resetRange()
            }
        }
        RowLayout {
            Layout.fillWidth: true; spacing: 2
            visible: panel.availableChat && !panel.exporting
            CheckBox {
                id: withChat; objectName: "videoWithChat"
                text: "视频带聊天"
                font.pixelSize: 13; padding: 0; spacing: 4
                indicator: Rectangle {
                    width: 16; height: 16; y: (parent.height-height)/2
                    radius: 4; border.color: panel.accent; color: "transparent"
                    Label { anchors.centerIn: parent; text: "✓"; visible: withChat.checked; color: panel.accent }
                }
                contentItem: Label { text: withChat.text; color: Theme.text; font: withChat.font; leftPadding: 20 }
            }
            Item { Layout.fillWidth: true }
            UiButton {
                objectName: "saveCleanReplay"
                text: panel.copyFailed ? "保存失败，重试" : "另存无聊天录像"
                font.pixelSize: 13; flat: true; leftPadding: 1; rightPadding: 1
                onClicked: {
                    panel.copyFailed=!panel.engine.saveCleanReplay(client.replayDirectory)
                    if(!panel.copyFailed)Qt.openUrlExternally(client.replayDirectory)
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true; spacing: 4
            UiButton {
                id: exportRate
                objectName: "videoRate"
                property real rate: 1.5
                visible: !panel.exporting
                text: (panel.hasVideo ? "" : "视频 ")+rate+"×"
                leftPadding: 6; rightPadding: 24
                ControlIcon {
                    anchors.right: parent.right; anchors.rightMargin: 5; anchors.verticalCenter: parent.verticalCenter
                    width: 16; height: 16; kind: "chevron"; ink: exportRate.labelInk
                    rotation: rateMenu.visible ? 180 : 0
                }
                ToolTip.visible: hovered && !rateMenu.visible
                ToolTip.text: "视频倍速"
                onClicked: rateMenu.open()
                Menu {
                    id: rateMenu
                    background: AstralGlass { floating: true; tintOpacity: 1 }
                    width: 96
                    y: -height
                    Repeater {
                        model: speed.rates
                        MenuItem {
                            required property real modelData
                            objectName: "videoRate-"+modelData
                            id: speedOption
                            text: modelData+"×"
                            contentItem: Label {
                                text: speedOption.text
                                horizontalAlignment: Text.AlignHCenter
                                color: exportRate.rate === speedOption.modelData ? panel.accent : Theme.text
                                font.bold: exportRate.rate === speedOption.modelData
                            }
                            background: Rectangle {
                                color: speedOption.highlighted ? Theme.buttonHover : "transparent"
                                Rectangle {
                                    visible: exportRate.rate === speedOption.modelData
                                    width: 2; height: parent.height; color: panel.accent
                                }
                            }
                            onTriggered: exportRate.rate=modelData
                        }
                    }
                }
            }
            IconAction {
                objectName: "exportVideo"
                Layout.fillWidth: true; caption: true; compactCaption: true
                visible: !panel.exporting
                text: panel.clipped ? "导出片段" : "导出整局"
                symbol: "export"; iconSize: 16; idleInk: panel.accent
                hint: "导出 MP4 视频 · 30 MB 以内"
                onClicked: if(panel.exporter)panel.exporter.start(panel.firstStep,panel.endStep,exportRate.rate,panel.availableChat && withChat.checked)
            }
            IconAction {
                visible: !panel.exporting && panel.hasVideo
                text: "打开视频目录"; symbol: "folder"; iconSize: 16
                onClicked: Qt.openUrlExternally(panel.exporter.folder)
            }
            Label {
                Layout.fillWidth: true; color: panel.accent
                visible: panel.exporting
                text: panel.exporting ? "正在导出 " + panel.exporter.progress + "%" : ""
            }
            UiButton {
                visible: panel.exporting
                text: "取消导出"; onClicked: panel.exporter.cancel()
            }
        }
        Item { Layout.fillHeight: true }
        PairButton {
            objectName: "replayTakeover"; text: panel.engine?.busy ? "正在接管…" : "从此处接管"
            caption: true; symbol: "play"; visible: !!panel.engine
            enabled: !!panel.engine?.canTakeOverReplay
            onClicked: panel.engine.takeOverReplay()
        }
        Label {
            Layout.fillWidth: true; visible: !!panel.engine?.error
            text: panel.engine?.error || ""; color: Theme.error; wrapMode: Text.Wrap
        }
        RowLayout {
            Layout.fillWidth: true; spacing: 8
            PairButton { objectName: "replaySwap"; text: "切换视角"; caption: true; symbol: "swap"; iconSize: 16; onClicked: panel.session.swapReplayView() }
            PairButton { objectName: "replayExit"; text: "退出录像"; caption: true; symbol: "exit-practice"; iconSize: 16; onClicked: { if(panel.engine?.busy)panel.engine.cancel();else panel.session.leave() } }
        }
    }
}
