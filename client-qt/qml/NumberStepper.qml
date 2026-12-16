import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

SpinBox {
    id: control
    Layout.fillWidth: true
    implicitWidth: 154
    implicitHeight: 36
    padding: 0
    leftPadding: 32; rightPadding: 32
    hoverEnabled: true
    font.pixelSize: 14
    background: Rectangle {
        radius: 8; color: Theme.input
        border.color: control.activeFocus ? Theme.own : Theme.borderSoft
    }
    contentItem: TextInput {
        text: control.displayText
        font: control.font
        color: control.enabled ? Theme.text : Theme.disabledText
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        readOnly: !control.editable
        validator: control.validator
        inputMethodHints: control.inputMethodHints
        selectByMouse: control.editable
        clip: true
    }
    component Step: Rectangle {
        required property bool increase
        readonly property bool held: increase ? control.up.pressed : control.down.pressed
        readonly property bool over: increase ? control.up.hovered : control.down.hovered
        implicitWidth: 30; height: control.height - 6
        x: increase ? control.width - width - 3 : 3
        y: 3; radius: 6
        color: !enabled ? "transparent" : held ? Theme.buttonDown : over ? Theme.buttonHover : Theme.button
        Rectangle {
            anchors.centerIn: parent
            width: 12; height: 2; radius: 1
            color: parent.enabled ? Theme.own : Theme.disabledText
            Rectangle { visible: parent.parent.increase; anchors.centerIn: parent; width: 2; height: 12; radius: 1; color: parent.color }
        }
    }
    down.indicator: Step { increase: false }
    up.indicator: Step { increase: true }
}
