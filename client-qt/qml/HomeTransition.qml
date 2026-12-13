import QtQuick

// 会话立即退出。只让画面多保留一小段时间，在牌桌淡出后切换到本地卡组。
Item {
    id: transition
    readonly property var nextScene: client.scene
    property var displayedScene: ({})
    property bool hadTable: false
    property bool wasReplay: false
    property bool collected: false
    property real entryShade: 0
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
            if (progress < 1) {
                timeline.stop()
                progress = 1
            }
            collected = false
            wasReplay = session.replayMode
            if (!hadTable && !session.practiceMode && (wasReplay || session.inDuel)) {
                entry.duration = 200 / (wasReplay ? session.replaySpeed : 1)
                entry.restart()
            }
            hadTable = !session.practiceMode && (wasReplay || session.inDuel || hadTable)
        } else if (hadTable) {
            entry.stop()
            entryShade = 0
            hadTable = false
            if (client.homeMode) {
                progress = 0
                timeline.restart()
            }
        }
        if (!departing) displayedScene = nextScene
    }
    onDepartingChanged: if (!departing) displayedScene = nextScene
    NumberAnimation {
        id: timeline
        objectName: "homeReturnTimeline"
        target: transition; property: "progress"; to: 1; duration: transition.collected ? 300 : 460
    }
    NumberAnimation {
        id: entry
        target: transition; property: "entryShade"; from: 0.65; to: 0
        easing.type: Easing.OutCubic
    }
}
