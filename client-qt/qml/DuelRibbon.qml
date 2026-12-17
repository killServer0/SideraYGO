import QtQuick
import "Theme.js" as Theme

Item {
    id: notice
    property point center
    property bool docked: false
    property bool occupied: false
    property string text: ""
    property string subtitle: ""
    property color accent: Theme.own
    property bool phase: false
    property bool light: false
    property int duration: 500
    property real rate: 1
    property real slide: 0
    property real chainOpacity: 1
    readonly property int enterTime: Math.round(Math.min(100/rate,duration/4))
    readonly property int exitTime: Math.round(Math.min(180/rate,duration/4))
    readonly property bool blocking: timeline.running && !phase
    signal phaseStarted(int duration, color tint)
    x: center.x-width/2
    y: center.y-height/2
    property real maximumWidth: parent.width-24
    property real maximumHeight: parent.height
    width: Math.min(maximumWidth,Math.max(light ? 284 : subtitle ? 358 : 300,heading.implicitWidth+(docked ? 280 : 164)))
    height: Math.min(maximumHeight,Math.max(light ? 68 : subtitle ? 90 : 62,words.height+18))
    enabled: false
    visible: opacity>0
    opacity: 0
    onOccupiedChanged: if (occupied && phase) clear()
    function stopText() {
        restoreChain.stop()
        timeline.stop()
        opacity=0
    }
    function clear() {
        stopText()
        chainOpacity=1
    }
    function play(event) {
        stopText()
        rate=event.playbackRate || 1
        phase=event.style==="phase"
        light=false
        text=event.text
        subtitle=""
        accent=Theme.own
        duration=event.duration ?? 500
        if (phase) {
            const p=event.phase
            // 兼容直接进入战斗步骤的录像。伤害计算后回到战斗步骤不重复播报。
            if (p===16 && (event.previousPhase & 0xf8)) return clear()
            subtitle=({1:"DRAW PHASE",2:"STANDBY PHASE",4:"MAIN PHASE 1",8:"BATTLE PHASE",
                       16:"BATTLE PHASE",256:"MAIN PHASE 2",512:"END PHASE"})[p] || ""
            if (!subtitle) return clear()
            light=p===1 || p===2
            if (p===8 || p===16) text="战斗阶段"
            accent=light ? "#b6daff" : p===512 ? "#ceb2ff" : (p===8 || p===16) ? "#ffb45e" : "#66edff"
            duration=Math.round((light ? 460 : 800)/rate)
            phaseStarted(Math.round(1000/rate),accent)
            if (occupied) return clear()
        } else if (event.style==="turn") {
            subtitle="TURN"
            accent=Theme.gold
        } else if (event.resetOverlays) {
            accent=Theme.gold
        }
        timeline.start()
    }
    DockAccent {
        visible: notice.docked
        anchors.centerIn: parent
        width: Math.max(heading.contentWidth,caption.contentWidth)+48
        ink: notice.accent
        reach: Math.max(12,(notice.width-width)/2)
        progress: 1-notice.slide*0.88
        opacity: notice.light ? 0.65 : 1
    }
    DuelPromptFrame {
        visible: !notice.docked
        anchors.fill: parent
        accent: notice.accent
        ribbon: true
        compact: parent.light
        transform: Scale {
            origin.x: notice.width/2
            xScale: 1-notice.slide*0.72
        }
    }
    Column {
        id: words
        anchors.centerIn: parent
        width: Math.max(0,parent.width-(notice.docked ? 90 : 160))
        spacing: notice.docked ? 5 : 1
        Text {
            id: heading
            objectName: "duelBannerTitle"
            width: parent.width
            text: notice.text
            textFormat: Text.PlainText
            horizontalAlignment: Text.AlignHCenter
            font.pixelSize: notice.docked ? (notice.light ? 34 : notice.subtitle ? 44 : 32)
                : notice.light ? 24 : notice.subtitle ? 32 : 23
            fontSizeMode: notice.docked && !notice.subtitle ? Text.Fit : Text.FixedSize
            minimumPixelSize: 22
            font.weight: Font.ExtraBold
            font.letterSpacing: notice.subtitle ? (notice.docked ? 4 : 2) : 1
            color: "#f8fcff"
            style: Text.Raised
            styleColor: "#050b19"
            wrapMode: Text.Wrap
            maximumLineCount: Math.max(1,Math.floor((notice.maximumHeight-18-(notice.subtitle ? 20 : 0))/lineMetrics.lineSpacing))
            elide: Text.ElideRight
            FontMetrics { id: lineMetrics; font: heading.font }
        }
        Text {
            width: parent.width
            id: caption
            visible: text.length>0
            text: notice.subtitle
            font.family: numbers.name
            font.pixelSize: notice.docked ? (notice.light ? 15 : 18) : notice.light ? 11 : 13
            font.letterSpacing: 3
            font.weight: Font.DemiBold
            horizontalAlignment: Text.AlignHCenter
            color: notice.accent
            FontLoader { id: numbers; source: "art/Oxanium.ttf" }
        }
    }
    SequentialAnimation {
        id: timeline
        onFinished: restoreChain.start()
        ParallelAnimation {
            NumberAnimation { target: notice; property: "chainOpacity"; to: 0; duration: Math.round(notice.enterTime*0.58) }
            SequentialAnimation {
                PauseAnimation { duration: Math.round(notice.enterTime*0.4) }
                NumberAnimation { target: notice; property: "opacity"; from: 0; to: 1; duration: Math.round(notice.enterTime*0.6) }
            }
            NumberAnimation { target: notice; property: "slide"; from: 1; to: 0; duration: notice.enterTime; easing.type: Easing.OutCubic }
        }
        PauseAnimation { duration: notice.duration-notice.enterTime-notice.exitTime }
        NumberAnimation { target: notice; property: "opacity"; to: 0; duration: notice.exitTime }
    }
    // 下一条录像消息可能在 blocking 解除后的下一帧才送达。收尾不占用消息队列。
    SequentialAnimation {
        id: restoreChain
        PauseAnimation { duration: Math.round(100/notice.rate) }
        NumberAnimation { target: notice; property: "chainOpacity"; to: 1; duration: Math.round(80/notice.rate) }
    }
}
