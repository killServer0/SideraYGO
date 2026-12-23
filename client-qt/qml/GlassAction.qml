import QtQuick
import QtQuick.Templates as T
import "Theme.js" as Theme

// 实心底表示执行动作。互斥选项仅标记当前值，不与主操作争夺注意力。
Rectangle {
    id: face
    required property T.AbstractButton control
    property bool primary: false
    property bool dangerous: false
    property bool outlined: false
    readonly property bool selected: control.checked
    readonly property bool filled: primary && !dangerous && !selected
    readonly property bool lit: control.enabled && (control.hovered || control.visualFocus)
    property color tone: dangerous ? Theme.danger : Theme.accent(Window.window)
    readonly property color ink: !control.enabled ? Theme.disabledText : filled ? Theme.primaryInk
        : dangerous ? tone : lit ? "white" : selected ? tone : Theme.text
    radius: Math.min(height / 2, Theme.actionRadius)
    color: filled ? (!control.enabled ? "#30435b" : control.down ? Qt.darker(tone, 1.18)
            : lit ? Qt.lighter(tone, 1.09) : tone)
        : outlined ? (control.down ? Theme.buttonDown : lit ? Theme.buttonHover : Theme.button)
        : control.down ? Qt.alpha(tone, 0.16) : lit ? Qt.alpha(tone, 0.08) : "transparent"
    border.color: outlined ? Qt.alpha(tone, !control.enabled ? 0.12 : lit ? 0.95 : 0.50) : "transparent"
    Behavior on color { ColorAnimation { duration: 90 } }
    Rectangle {
        visible: face.selected && face.control.enabled
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        width: Math.min(108, parent.width * 0.56)
        height: 2
        color: face.tone
    }
}
