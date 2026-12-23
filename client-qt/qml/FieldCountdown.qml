import QtQuick
import "Theme.js" as Theme

// 只读房间时钟。提交后短暂保留上一帧，补时按新读数直接替换。
Item {
    id: clock
    objectName: "fieldClock"
    property var info: ({})
    property bool playing: false
    readonly property bool available: playing && info.timeLimit > 0 && !!info.started && !info.finished
    readonly property int seconds: Math.max(0, info.ownTime || 0)
    readonly property bool running: available && info.timePlayer === 0
    readonly property bool urgent: running && seconds <= 30
    readonly property color ink: seconds <= 5 ? Theme.danger : Theme.caution
    property int countdownTurn: -1
    readonly property bool active: available && countdownTurn === info.turn
        && (running || (info.timePlayer === -1 && hold.running))
    visible: active
    enabled: false

    function updateClock() {
        // 整份快照一次读取，不依赖其他属性绑定的刷新顺序。
        if (!playing || !(info.timeLimit > 0) || !info.started || info.finished
                || info.timePlayer === 1 || info.ownTime > 20) {
            countdownTurn = -1
            hold.stop()
            return
        }
        // 到 15 秒进入，补到 20 秒以内不重复开关。换方、换回合立即清除。
        if (countdownTurn !== info.turn) {
            countdownTurn = -1
            hold.stop()
        }
        if (info.timePlayer === 0) {
            hold.stop()
            if (info.ownTime <= 15) countdownTurn = info.turn
        } else if (countdownTurn >= 0 && !hold.running) {
            hold.start()
        }
    }
    onInfoChanged: updateClock()
    onPlayingChanged: updateClock()
    Component.onCompleted: updateClock()
    Timer { id: hold; interval: 380; onTriggered: clock.countdownTurn = -1 }

    Rectangle {
        anchors.fill: parent
        radius: 18
        border.width: 2
        border.color: Qt.alpha(clock.ink, 0.65)
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.alpha(clock.ink, 0.12) }
            GradientStop { position: 0.22; color: "transparent" }
            GradientStop { position: 0.78; color: "transparent" }
            GradientStop { position: 1; color: Qt.alpha(clock.ink, 0.14) }
        }
    }
    FontLoader { id: numberFont; source: "art/Oxanium.ttf" }
    Text {
        objectName: "fieldCountdownNumber"
        anchors.centerIn: parent
        anchors.verticalCenterOffset: 28
        font.family: numberFont.name
        font.weight: Font.DemiBold
        font.pixelSize: 670
        renderType: Text.CurveRendering
        color: clock.ink
        opacity: 0.68
        text: clock.active ? clock.seconds : ""
    }
}
