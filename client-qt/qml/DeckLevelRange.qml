import QtQuick
import QtQuick.Controls
import "Theme.js" as Theme

Item {
    id: bar
    required property string caption
    required property int lower
    required property int upper
    signal chosen(int first, int last)
    implicitHeight: 53
    property int minimum: 1
    property string field: "Level"
    property bool showHint: true
    property color captionColor: Theme.secondary
    readonly property int maximum: 13

    readonly property int low: pointer.pressed ? Math.min(pointer.start, pointer.end) : lower
    readonly property int high: pointer.pressed ? Math.max(pointer.start, pointer.end) : upper
    function select(first, last) {
        if (first === last && first === lower && last === upper) chosen(-1, -1)
        else chosen(Math.min(first, last), Math.max(first, last))
    }

    Row {
        spacing: 9
        Label { text: bar.caption; color: bar.captionColor; font.pixelSize: 13 }
        Label {
            objectName: "deck" + bar.field + "Summary"
            text: bar.low < 0 ? "" : bar.low === bar.high ? String(bar.low) : bar.low + " – " + bar.high
            color: Theme.gold
            font.bold: true
            font.pixelSize: 13
        }
    }
    Label {
        anchors.right: parent.right
        visible: bar.showHint && bar.lower < 0 && !pointer.pressed
        height: 21
        text: "点选或拖动选择范围"
        color: Theme.muted; font.pixelSize: 12; verticalAlignment: Text.AlignVCenter
    }
    IconAction {
        objectName: "clearDeck" + bar.field
        anchors.right: parent.right
        height: 21; iconSize: 14
        visible: bar.lower >= 0 && !pointer.pressed
        text: "清除"; hint: "清除" + bar.caption + "筛选"
        caption: true; compactCaption: true; iconAfter: true; symbol: "close"
        font.pixelSize: 12
        onClicked: bar.chosen(-1, -1)
    }
    Rectangle {
        id: track
        anchors.bottom: parent.bottom
        width: parent.width; height: 32; radius: 2
        color: Qt.alpha(Theme.canvas, 0.5)
        readonly property int count: bar.maximum - bar.minimum + 1
        readonly property real step: width / count
        Rectangle {
            visible: bar.low >= bar.minimum && bar.high <= bar.maximum
            x: (bar.low - bar.minimum) * track.step + 2; y: 2
            width: Math.max(0, (bar.high - bar.low + 1) * track.step - 4)
            height: track.height - 4; radius: 3
            color: Qt.alpha(Theme.gold, 0.21)
        }
        Repeater {
            model: track.count
            delegate: AbstractButton {
                id: cell
                required property int index
                readonly property int number: index + bar.minimum
                readonly property bool selected: number >= bar.low && number <= bar.high
                readonly property bool endpoint: number === bar.low || number === bar.high
                objectName: "deck" + bar.field + "-" + number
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
                    text: cell.text; font.pixelSize: track.step < 18 ? 12 : 13; font.bold: cell.selected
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
            property int start: bar.minimum
            property int end: bar.minimum
            function at(x) { return Math.max(bar.minimum, Math.min(bar.maximum, Math.floor(x / track.step) + bar.minimum)) }
            onPressed: event => { start = end = at(event.x) }
            onPositionChanged: event => { if (pressed) end = at(event.x) }
            onReleased: event => bar.select(start, at(event.x))
        }
    }
}
