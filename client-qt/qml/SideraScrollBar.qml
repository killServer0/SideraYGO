import QtQuick
import QtQuick.Controls
import "Theme.js" as Theme

ScrollBar {
    id: bar
    property bool largeTarget: false
    readonly property int thickness: largeTarget ? 8 : 5
    readonly property int hitSize: largeTarget ? 24 : 11
    readonly property real span: horizontal ? width : height
    policy: size > 0 && size < 1 ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
    minimumSize: Math.min(0.5, (largeTarget ? 48 : 28) / Math.max(1, span))
    hoverEnabled: true
    z: 2
    // 留白也接收按下和拖动，沿滚动方向仍可滑到两端。
    horizontalPadding: horizontal ? 0 : (hitSize - thickness) / 2
    verticalPadding: horizontal ? (hitSize - thickness) / 2 : 0
    contentItem: Rectangle {
        implicitWidth: bar.thickness
        implicitHeight: bar.thickness
        radius: bar.thickness / 2
        color: bar.pressed ? "#e5faff" : Theme.own
        opacity: bar.pressed ? 1 : bar.hovered || bar.active ? 0.91 : 0.58
    }
}
