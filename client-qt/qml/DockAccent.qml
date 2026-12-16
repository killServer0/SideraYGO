import QtQuick
import "Theme.js" as Theme

// 文字两侧的光束在底栏余量内展开，连锁并列时缩短，不占用点击区域。
Item {
    id: accent
    property color ink: Theme.own
    property real reach: 104
    property real progress: 1
    enabled: false
    Repeater {
        model: 2
        delegate: Item {
            id: wing
            required property int index
            width: Math.max(10,accent.reach*accent.progress)
            height: 18
            x: index ? accent.width : -width
            y: (accent.height-height)/2
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                x: wing.index ? 10 : 0
                width: parent.width-10; height: 2
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Qt.alpha(accent.ink,wing.index ? 0.68 : 0) }
                    GradientStop { position: 1; color: Qt.alpha(accent.ink,wing.index ? 0 : 0.68) }
                }
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                x: wing.index ? 3 : parent.width-6; width: 3; height: 12
                rotation: 24; color: accent.ink
            }
        }
    }
}
