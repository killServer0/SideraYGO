import QtQuick
import "Theme.js" as Theme

// 记分牌始终保留双方读数，回合归属和正在扣时的玩家可能不同。
Rectangle {
    id: clock
    required property var info
    property int side: 0
    property bool timed: info.timeLimit > 0
    readonly property int seconds: Math.max(0, (side ? info.opponentTime : info.ownTime) || 0)
    readonly property string value: timed ? seconds + "s" : "—"
    readonly property bool running: timed && info.timePlayer === side && !info.finished
    readonly property color accent: side ? Theme.opponent : Theme.own
    readonly property color ink: !timed ? Theme.muted : seconds <= 5 ? Theme.danger
        : seconds <= 30 ? Theme.caution : running ? accent : Theme.secondary
    readonly property bool urgent: running && seconds <= 30
    readonly property bool filled: urgent
    readonly property color foreground: filled ? "#101b2f" : ink
    radius: height * 0.22
    color: filled ? ink : "transparent"
    visible: timed
    Accessible.name: (side ? "对方" : "我方") + "剩余 " + seconds + " 秒"
    FontLoader { id: numberFont; source: "art/Oxanium.ttf" }
    Item {
        id: dial; visible: clock.urgent
        anchors.left: parent.left; anchors.leftMargin: parent.height * 0.16
        anchors.verticalCenter: parent.verticalCenter
        width: height; height: parent.height * 0.62
        ControlIcon {
            anchors.centerIn: parent
            width: parent.width * 2; height: width; scale: 0.5
            kind: "waiting"; ink: clock.foreground
        }
    }
    Item {
        anchors.left: dial.visible ? dial.right : parent.left; anchors.leftMargin: dial.visible ? parent.height * 0.06 : 0
        anchors.right: parent.right; anchors.rightMargin: dial.visible ? parent.height * 0.13 : 0
        height: parent.height
        Text {
            id: digits
            objectName: "clockSeconds"
            x: (parent.width - width - suffix.width) / 2
            width: Math.min(implicitWidth, Math.max(0, parent.width - suffix.width))
            height: parent.height
            verticalAlignment: Text.AlignVCenter
            text: clock.seconds; color: clock.foreground
            font.family: numberFont.name; font.weight: clock.urgent ? Font.Bold : Font.DemiBold
            font.pixelSize: Math.round(height * (clock.urgent ? 0.79 : 0.74))
            fontSizeMode: Text.Fit; minimumPixelSize: 1
        }
        Text {
            id: suffix
            anchors.left: digits.right; anchors.baseline: digits.baseline
            text: "s"; color: clock.foreground
            font.family: numberFont.name; font.weight: digits.font.weight
            font.pixelSize: Math.round(digits.font.pixelSize * 0.75)
        }
    }
}
