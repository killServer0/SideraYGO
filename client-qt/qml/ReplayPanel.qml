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
        required property bool start
        readonly property bool marked: start ? step>1 : step<panel.session.replayLength
        readonly property string endpoint: start ? "起点" : "终点"
        readonly property color bracketInk: marked ? Theme.gold : panel.accent
        text: marked ? endpoint+" "+step : "设"+endpoint
        width: Math.min(76,panel.width*0.262); height: 38
        anchors.verticalCenter: parent.verticalCenter
        padding: 0
        Accessible.name: "设置片段"+endpoint+"，第 "+step+" 步"
        ToolTip.visible: hovered
        ToolTip.text: "将当前步设为片段"+endpoint+(panel.clipped ? "，右键恢复整局" : "")
        contentItem: Item {
            Row {
                anchors.centerIn: parent
                spacing: 5
                layoutDirection: boundary.start ? Qt.LeftToRight : Qt.RightToLeft
                Item {
                    width: 8; height: 16
                    anchors.verticalCenter: parent.verticalCenter
                    Rectangle { x: boundary.start ? 0 : 6; width: 2; height: 16; radius: 1; color: boundary.bracketInk }
                    Rectangle { width: 8; height: 2; radius: 1; color: boundary.bracketInk }
                    Rectangle { y: 14; width: 8; height: 2; radius: 1; color: boundary.bracketInk }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: boundary.text
                    width: Math.min(implicitWidth,boundary.width-13)
                    font.pixelSize: 13; minimumPixelSize: 10
                    fontSizeMode: Text.HorizontalFit
                    color: boundary.hovered ? Theme.text : boundary.marked ? Theme.gold : Theme.secondary
                }
            }
        }
    }
    component Transport: UiButton {
        id: control
        required property string symbol
        property bool main: false
        property bool backwards: false
        width: main ? transport.playSize : transport.stepSize
        height: width
        anchors.verticalCenter: parent.verticalCenter
        Accessible.name: text
        ToolTip.visible: hovered
        ToolTip.text: text
        background: GlassAction {
            control: parent; primary: parent.main; radius: width / 2
            anchors.fill: parent; anchors.margins: control.main ? 2 : 0
        }
        contentItem: Item {
            ControlIcon {
                anchors.centerIn: parent
                width: 44; height: width
                scale: 0.5
                rotation: control.main ? 0 : control.backwards ? 90 : -90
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
            // 轨道、游标和选段使用同一坐标，分段只改变绘制，不改变拖动步距。
            function offset(step) {
                return (step-from)*(availableWidth-handle.width)/Math.max(1,to-from)
            }
            background: Item {
                id: track
                objectName: "replayTrack"
                x: slider.handle.width/2
                y: (slider.height-height)/2
                width: slider.availableWidth-slider.handle.width
                height: 6
                readonly property real cursor: slider.visualPosition*width
                readonly property var edges: {
                    const edges=[0]
                    // 长局相邻刻度太近时合并显示，保留各回合原有的跳转位置。
                    for(const step of panel.turns) {
                        const x=slider.offset(step)
                        if(x-edges[edges.length-1]>=7 && width-x>=7)edges.push(x)
                    }
                    edges.push(width)
                    return edges
                }
                Repeater {
                    model: track.edges.length-1
                    Rectangle {
                        required property int index
                        readonly property real end: track.edges[index+1]
                        x: track.edges[index]
                        width: Math.max(0,end-x-(index<track.edges.length-2 ? 3 : 0))
                        height: track.height; radius: 2
                        color: Qt.alpha(Theme.secondary,0.28)
                        Rectangle {
                            width: Math.max(0,Math.min(parent.width,track.cursor-parent.x))
                            height: parent.height; radius: 2
                            color: track.cursor<parent.end ? panel.accent : Qt.alpha(panel.accent,0.65)
                        }
                    }
                }
                Rectangle {
                    visible: panel.clipped
                    x: Math.min(track.width-2,slider.offset(panel.firstStep))
                    width: Math.max(2,slider.offset(panel.endStep)-x)
                    height: 2; y: track.height+4; radius: 1; color: Theme.gold
                    Rectangle { width: 2; height: 14; anchors.bottom: parent.bottom; color: Theme.gold }
                    Rectangle { anchors.right: parent.right; anchors.bottom: parent.bottom; width: 2; height: 14; color: Theme.gold }
                }
            }
            handle: Item {
                x: slider.visualPosition * (slider.availableWidth-width)
                y: (slider.height-height)/2
                width: 16; height: slider.height
                Rectangle {
                    anchors.centerIn: parent
                    width: slider.pressed || slider.hovered ? 6 : 4; height: 14; radius: 2
                    color: Theme.text; border.color: panel.accent
                }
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
            readonly property real stepSize: Math.min(40, panel.width * 0.12)
            spacing: Math.max(0, (panel.width - 16 - 2 * startMark.width - playSize - 2 * stepSize) / 4)
            ClipBoundary {
                id: startMark
                objectName: "clipStart"; start: true; step: panel.firstStep
                onClicked: {
                    panel.firstStep=panel.session.replayPosition
                    if(panel.endStep<panel.firstStep)panel.lastStep=0
                }
            }
            Rectangle {
                objectName: "replayTransportGlass"
                anchors.verticalCenter: parent.verticalCenter
                width: transport.playSize+2*(transport.stepSize+transport.spacing)
                height: Math.min(34,transport.playSize-9)
                radius: height/2
                color: Qt.alpha(panel.accent,0.075)
                border.color: Qt.alpha(panel.accent,0.16)
                Row {
                    anchors.centerIn: parent
                    height: transport.playSize
                    spacing: transport.spacing
                    Transport {
                        objectName: "replayPrevious"; text: "上一步"; symbol: "chevron"; backwards: true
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
                        objectName: "replayNext"; text: "下一步"; symbol: "chevron"
                        enabled: panel.session.replayPosition < panel.session.replayLength
                        onClicked: { panel.session.playReplay(false); panel.session.stepReplay() }
                    }
                }
            }
            ClipBoundary {
                id: endMark
                objectName: "clipEnd"; start: false; step: panel.endStep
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
                objectName: "replayPreviousTurn"; text: "上一回合"; symbol: "turn-prev"; caption: true; iconSize: 20
                enabled: panel.session.info.turn > 1
                onClicked: panel.session.seekReplayTurn(panel.session.info.turn - 1)
            }
            PairButton {
                objectName: "replayNextTurn"; text: "下一回合"; symbol: "turn-next"; caption: true; iconAfter: true; iconSize: 20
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
            id: exportRow
            Layout.fillWidth: !withChat.visible
            Layout.alignment: Qt.AlignHCenter
            Layout.leftMargin: -4; Layout.rightMargin: -4
            spacing: withChat.visible ? 18 : 6
            IconAction {
                id: exportButton
                objectName: "exportVideo"
                Rectangle {
                    z: -2
                    readonly property real pad: withChat.visible ? Math.min(8,Math.max(0,(panel.width-exportRow.width)/2-4)) : 0
                    x: -pad; y: 0
                    width: exportRow.width+2*pad
                    height: exportButton.height; radius: 6
                    color: Qt.alpha(panel.accent,0.06); border.color: Qt.alpha(panel.accent,0.16)
                    Rectangle {
                        visible: withChat.visible
                        x: parent.pad+exportButton.width+exportRow.spacing/2
                        anchors.verticalCenter: parent.verticalCenter
                        width: 1; height: 16; color: Qt.alpha(panel.accent,0.27)
                    }
                }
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
