import QtQuick
import QtQuick.Controls
import "Theme.js" as Theme

Item {
    id: bar
    required property string caption
    required property int lower
    required property int upper
    signal chosen(int first, int last)
    implicitHeight: 58
    readonly property int maximum: 13

    readonly property int low: pointer.pressed ? Math.min(pointer.start, pointer.end) : lower
    readonly property int high: pointer.pressed ? Math.max(pointer.start, pointer.end) : upper
    function select(first, last) {
        if (first === last && first === lower && last === upper) chosen(-1, -1)
        else chosen(Math.min(first, last), Math.max(first, last))
    }

    Row {
        spacing: 9
        Label { text: bar.caption; color: Theme.secondary; font.pixelSize: 13 }
        Label {
            objectName: "deckLevelSummary"
            text: bar.low < 0 ? "" : bar.low === bar.high ? String(bar.low) : bar.low + " – " + bar.high
            color: Theme.gold
            font.bold: true
            font.pixelSize: 13
        }
    }
    Label {
        anchors.right: parent.right
        visible: bar.lower < 0 || pointer.pressed
        height: 21
        text: "点选或拖动选择范围"
        color: Theme.muted; font.pixelSize: 12; verticalAlignment: Text.AlignVCenter
    }
    IconAction {
        objectName: "clearDeckLevel"
        anchors.right: parent.right
        height: 23; iconSize: 14
        visible: bar.lower >= 0 && !pointer.pressed
        text: "清除"; hint: "清除等级筛选"
        caption: true; compactCaption: true; iconAfter: true; symbol: "close"
        font.pixelSize: 12
        onClicked: bar.chosen(-1, -1)
    }
    Rectangle {
        id: track
        anchors.bottom: parent.bottom
        width: parent.width; height: 32; radius: 2
        color: Qt.alpha(Theme.canvas, 0.5)
        readonly property real step: width / bar.maximum
        Rectangle {
            visible: bar.low >= 0 && bar.high >= 1 && bar.low <= bar.maximum
            x: (Math.max(1, bar.low) - 1) * track.step + 2; y: 2
            width: Math.max(0, Math.min(bar.high, bar.maximum) * track.step - x - 2)
            height: track.height - 4; radius: 3
            color: Qt.alpha(Theme.gold, 0.21)
        }
        Repeater {
            model: bar.maximum
            delegate: AbstractButton {
                id: cell
                required property int index
                readonly property int number: index + 1
                readonly property bool selected: number >= bar.low && number <= bar.high
                readonly property bool endpoint: number === bar.low || number === bar.high
                objectName: "deckLevel-" + number
                x: index * track.step; width: track.step; height: track.height
                text: number
                Accessible.name: bar.caption + number
                Accessible.checked: selected
                background: Rectangle {
                    anchors.fill: parent; anchors.margins: 2; radius: 3
                    color: cell.endpoint ? Theme.gold : cell.visualFocus ||
                        (pointer.containsMouse && !pointer.pressed && pointer.at(pointer.mouseX) === cell.number)
                        ? Theme.buttonHover : "transparent"
                }
                contentItem: Text {
                    text: cell.text; font.pixelSize: 13; font.bold: cell.selected
                    color: cell.endpoint ? Theme.primaryInk : cell.selected ? Theme.gold : Theme.secondary
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                }
                onClicked: bar.select(number, number)
            }
        }
        // 整条共用一次按压，越过格子或拖出边界都保留起点。松手才查询卡库。
        MouseArea {
            id: pointer
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            cursorShape: Qt.PointingHandCursor
            property int start: 1
            property int end: 1
            function at(x) { return Math.max(1, Math.min(bar.maximum, Math.floor(x / track.step) + 1)) }
            onPressed: event => { start = end = at(event.x) }
            onPositionChanged: event => { if (pressed) end = at(event.x) }
            onReleased: event => bar.select(start, at(event.x))
        }
    }
}
