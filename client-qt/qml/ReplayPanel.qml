import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

Rectangle {
    id: panel
    required property var session
    property var exporter: null
    property var engine: null
    readonly property bool availableChat: !!session.hasReplayChat
    onAvailableChatChanged: withChat.checked=false
    property int firstStep: 1
    property int lastStep: 0
    readonly property int endStep: lastStep || session.replayLength
    readonly property bool clipped: firstStep>1 || endStep<session.replayLength
    readonly property bool exporting: !!exporter && exporter.busy
    readonly property bool hasVideo: !!exporter && !!String(exporter.folder)
    function atClipBoundary(source, x, y) {
        return clipped && (startMark.contains(startMark.mapFromItem(source,x,y))
            || endMark.contains(endMark.mapFromItem(source,x,y)))
    }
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
    // 小窗按比例缩放后，线段上下沿可能落在同一个像素上。
    readonly property real dividerHeight: Math.max(1, 1 / (Window.window?.uiScale || 1))
    Rectangle { width: parent.width; height: panel.dividerHeight; color: Theme.borderSoft }

    component PairButton: IconAction {
        iconSize: 16
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        Layout.minimumWidth: 0
        Layout.preferredHeight: 32
        font.pixelSize: 14
        leftPadding: 2; rightPadding: 2
    }
    component ClipBoundary: UiButton {
        id: boundary
        required property int step
        width: 54; height: 44
        anchors.verticalCenter: parent.verticalCenter
        padding: 0
        Accessible.name: text + "，第 " + step + " 步"
        ToolTip.visible: hovered
        ToolTip.text: "将当前步设为" + text + (panel.clipped ? "，右键恢复整局" : "")
        contentItem: Item {
            Column {
                anchors.centerIn: parent
                spacing: 1
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: boundary.text
                    font.pixelSize: 13; font.weight: Font.DemiBold
                    color: boundary.hovered ? Theme.text : Theme.gold
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: boundary.step
                    font.pixelSize: 14
                    color: panel.clipped ? Theme.gold : Theme.secondary
                }
            }
        }
    }
    component Transport: UiButton {
        id: control
        required property string symbol
        property bool main: false
        width: main ? transport.playSize : transport.stepSize
        height: width
        anchors.verticalCenter: parent.verticalCenter
        Accessible.name: text
        ToolTip.visible: hovered
        ToolTip.text: text
        background: GlassAction { control: parent; primary: parent.main; radius: width / 2 }
        contentItem: Item {
            ControlIcon {
                anchors.centerIn: parent
                width: control.main ? 22 : 17; height: width
                kind: control.symbol
                ink: control.labelInk
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: panel.inset
        anchors.topMargin: 8
        anchors.bottomMargin: 8
        spacing: 0
        RowLayout {
            Layout.fillWidth: true
            visible: !panel.availableChat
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
            Layout.preferredHeight: 26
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
            IconAction {
                objectName: "openVideoFolder"
                visible: panel.hasVideo && !panel.exporting
                Layout.preferredWidth: 26; Layout.preferredHeight: 26
                text: "打开视频目录"; symbol: "folder"; iconSize: 16
                onClicked: Qt.openUrlExternally(panel.exporter.folder)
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
                width: slider.width; height: 4; radius: 2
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
                width: 13; height: width; radius: width/2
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
            id: transport
            Layout.alignment: Qt.AlignHCenter
            Layout.leftMargin: -panel.inset
            Layout.rightMargin: -panel.inset
            Layout.preferredHeight: 46
            readonly property real playSize: Math.min(44, panel.width * 0.16)
            readonly property real stepSize: Math.min(36, panel.width * 0.125)
            spacing: Math.max(0, (panel.width - 16 - 2 * startMark.width - playSize - 2 * stepSize) / 4)
            ClipBoundary {
                id: startMark
                objectName: "clipStart"; text: "片段起点"; step: panel.firstStep
                onClicked: {
                    panel.firstStep=panel.session.replayPosition
                    if(panel.endStep<panel.firstStep)panel.lastStep=0
                }
            }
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
            ClipBoundary {
                id: endMark
                objectName: "clipEnd"; text: "片段终点"; step: panel.endStep
                onClicked: {
                    panel.lastStep=panel.session.replayPosition
                    if(panel.firstStep>panel.lastStep)panel.firstStep=1
                }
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
            Layout.fillWidth: true; Layout.preferredHeight: 32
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
        Item {
            Layout.fillWidth: true; Layout.preferredHeight: 1
            Rectangle { width: parent.width; height: panel.dividerHeight; color: Theme.borderSoft }
        }
        Item { Layout.fillHeight: true }
        RowLayout {
            Layout.fillWidth: !withChat.visible
            Layout.alignment: Qt.AlignHCenter
            Layout.leftMargin: -4; Layout.rightMargin: -4
            spacing: withChat.visible ? 18 : 6
            IconAction {
                objectName: "exportVideo"
                Layout.fillWidth: !panel.availableChat; caption: true; compactCaption: true
                visible: !panel.exporting
                text: "导出为视频"
                symbol: "export"; iconSize: 16; idleInk: panel.accent
                hint: "可在上方选择导出片段"
                ToolTip.delay: 0
                onClicked: if(panel.exporter)panel.exporter.start(panel.firstStep,panel.endStep,panel.session.replaySpeed,panel.availableChat && withChat.checked)
            }
            OptionSwitch {
                id: withChat; objectName: "videoWithChat"
                visible: panel.availableChat && !panel.exporting
                text: "附带聊天"
                compact: true
                Layout.fillWidth: false
                Layout.preferredWidth: implicitWidth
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
        Label {
            Layout.fillWidth: true; visible: !!panel.engine?.error
            text: panel.engine?.error || ""; color: Theme.error; wrapMode: Text.Wrap
        }
        GridLayout {
            Layout.fillWidth: true
            columns: panel.availableChat ? 3 : 2
            columnSpacing: 8; rowSpacing: 0
            PairButton {
                objectName: "replayTakeover"
                Layout.columnSpan: panel.availableChat ? 1 : 2
                text: panel.availableChat ? (panel.engine?.busy ? "接管中" : "接管")
                    : panel.engine?.busy ? "正在接管…" : "从此处接管"
                caption: true; symbol: "play"; visible: !!panel.engine
                enabled: !!panel.engine?.canTakeOverReplay
                onClicked: panel.engine.takeOverReplay()
            }
            PairButton {
                objectName: "replaySwap"; text: panel.availableChat ? "视角" : "切换视角"
                caption: true; symbol: "swap"
                onClicked: panel.session.swapReplayView()
            }
            PairButton {
                objectName: "replayExit"; text: panel.availableChat ? "退出" : "退出录像"
                caption: true; symbol: "exit-practice"
                onClicked: { if(panel.engine?.busy)panel.engine.cancel();else panel.session.leave() }
            }
        }
    }
}
