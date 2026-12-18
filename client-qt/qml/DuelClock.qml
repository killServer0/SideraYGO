import QtQuick
import "Theme.js" as Theme

// 两处读数共用房间时钟。回合归属和正在扣时的玩家可能不同。
Rectangle {
    id: clock
    required property var info
    property int side: 0
    property bool onTable: false
    property bool timed: info.timeLimit > 0
    readonly property int seconds: Math.max(0, (side ? info.opponentTime : info.ownTime) || 0)
    readonly property string value: timed ? seconds + "s" : "—"
    readonly property bool running: timed && info.timePlayer === side && !info.finished
    readonly property color accent: side ? Theme.opponent : Theme.own
    readonly property color ink: !timed ? Theme.muted : seconds <= 10 ? "#ff737c"
        : seconds <= 30 ? "#ffbd61" : running ? accent : Theme.secondary
    readonly property bool urgent: running && seconds <= 30
    readonly property bool filled: running && (onTable || urgent)
    readonly property color foreground: filled ? "#101b2f" : ink
    radius: height * 0.22
    color: filled ? ink : onTable ? Theme.badge : Qt.alpha(ink, running ? 0.17 : 0.055)
    border.color: Qt.alpha(ink, running ? 0.65 : 0.19)
    visible: timed
    Accessible.name: (side ? "对方" : "我方") + "剩余 " + seconds + " 秒"
    FontLoader { id: numberFont; source: "art/Oxanium.ttf" }
    Item {
        id: dial
        anchors.left: parent.left; anchors.leftMargin: parent.height * 0.16
        anchors.verticalCenter: parent.verticalCenter
        width: height; height: parent.height * 0.62
        ControlIcon {
            anchors.centerIn: parent
            width: parent.width * 2; height: width; scale: 0.5
            kind: "waiting"; ink: clock.foreground
        }
    }
    Text {
        objectName: "clockSeconds"
        anchors.left: dial.right; anchors.leftMargin: parent.height * 0.06
        anchors.right: parent.right; anchors.rightMargin: parent.height * 0.13
        height: parent.height
        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
        text: clock.value; color: clock.foreground
        font.family: numberFont.name; font.weight: Font.Bold
        font.pixelSize: Math.round(height * 0.80)
        fontSizeMode: Text.Fit; minimumPixelSize: 1
    }
}
