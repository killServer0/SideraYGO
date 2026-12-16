import QtQuick
import "Theme.js" as Theme

// 底栏中只有可操作项使用实底。提交操作与普通候选保持不同的明度。
Rectangle {
    property color ink: Theme.own
    property bool primary: false
    property bool selected: false
    readonly property bool lit: parent.hovered || parent.visualFocus || selected
    radius: 6
    color: !enabled ? Theme.buttonDisabled
        : primary ? (parent.down ? Qt.darker(ink,1.18) : lit ? Qt.lighter(ink,1.22) : ink)
        : Qt.tint("#102139",Qt.alpha(ink,parent.down ? 0.08 : selected ? 0.31 : lit ? 0.22 : 0.10))
    border.color: Qt.alpha(ink,!enabled ? 0.12 : lit ? 1 : primary ? 0.7 : 0.38)
    border.width: selected ? 2 : 1
}
