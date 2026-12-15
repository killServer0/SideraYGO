import QtQuick

// 同一张牌桌切换布局。只保留即将退场的画面，协议会话和后续消息照常推进。
Item {
    id: transition
    readonly property var nextScene: client.scene
    property var displayedScene: ({})
    property bool hadTable: false
    property bool wasReplay: false
    property bool collected: false
    // 房间等待阶段沿用首页镜头，收到第一局场面后才开始收起投影。
    property bool staged: false
    property real entryProgress: 1
    readonly property bool entering: entryProgress < 1
    readonly property bool retracting: entryProgress < 0.27
    readonly property real header: 1 - ease(0, 0.24)
    readonly property real pack: ease(0, 0.27)
    readonly property real tuck: ease(0.14, 0.49)
    readonly property real camera: ease(0.28, 0.91)
    readonly property real panels: ease(0.48, 0.96)
    readonly property real hands: ease(0.63, 1)
    signal entryStarted()

    function ease(start, end) {
        const t = Math.max(0, Math.min(1, (entryProgress - start) / (end - start)))
        return t * t * (3 - 2 * t)
    }
    function finishEntry() {
        entry.stop()
        entryProgress = 1
    }
    onRetractingChanged: if (!retracting && !departing) displayedScene = nextScene
    property real progress: 1
    readonly property bool departing: progress < 0.35
    readonly property real retreat: Math.min(1, progress / 0.35)
    readonly property real arrival: Math.max(0, (progress - 0.35) / 0.65)
    readonly property real veil: collected ? 0 : departing ? retreat * retreat : 1 - actions
    readonly property real projection: 1 - Math.pow(1 - Math.max(0, (arrival - 0.12) / 0.88), 3)
    readonly property real actions: 1 - Math.pow(1 - arrival, 3)

    function revealAfterCollection() {
        // 练习已经把牌收回原卡堆，只展开投影和操作栏。
        collected = true
        progress = 0.35
        timeline.restart()
    }
    onNextSceneChanged: {
        const session = client.session
        if (session.active) {
            // 新对局可以直接替换未播完的首页过渡。跳步、切换视角仍在原会话里。
            if (departing) staged = false
            if (progress < 1) {
                timeline.stop()
                progress = 1
            }
            collected = false
            wasReplay = session.replayMode
            if (staged && (session.practiceMode || wasReplay || session.inDuel)) {
                entryStarted()
                entry.duration = Math.round(800 / (wasReplay ? session.replaySpeed : 1))
                entryProgress = 0
                staged = false
                entry.restart()
            }
            hadTable = !session.practiceMode && (wasReplay || session.inDuel || hadTable)
        } else {
            staged = client.homeMode
            if (hadTable && staged) {
                progress = 0
                timeline.restart()
            }
            hadTable = false
            if (entering) finishEntry()
        }
        if (!departing && !retracting && !(staged && session.active)) displayedScene = nextScene
    }
    onDepartingChanged: if (!departing) displayedScene = nextScene
    NumberAnimation {
        id: timeline
        objectName: "homeReturnTimeline"
        target: transition; property: "progress"; to: 1; duration: transition.collected ? 300 : 460
    }
    NumberAnimation {
        id: entry
        objectName: "homeEntryTimeline"
        target: transition; property: "entryProgress"; from: 0; to: 1
    }
}
