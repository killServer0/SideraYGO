import QtQuick
import QtQuick.Controls
import "Theme.js" as Theme

TextField {
    id: field
    property string clearName: ""
    signal cleared()
    readonly property color accent: Theme.accent(Window.window)
    implicitHeight: 38
    leftPadding: 36; rightPadding: 34
    font.pixelSize: 14
    color: Theme.text; placeholderTextColor: Theme.muted
    selectionColor: accent; selectedTextColor: Theme.primaryInk
    selectByMouse: true
    Accessible.name: placeholderText
    background: Rectangle {
        radius: 8; color: Theme.input
        border.color: field.activeFocus ? field.accent : field.hovered ? Theme.muted : Theme.borderSoft
    }
    ControlIcon {
        x: 10; anchors.verticalCenter: parent.verticalCenter
        width: 17; height: width; kind: "search"
        ink: field.activeFocus ? field.accent : Theme.muted
    }
    IconAction {
        objectName: field.clearName
        anchors.right: parent.right; anchors.rightMargin: 2; anchors.verticalCenter: parent.verticalCenter
        width: 30; height: Math.min(30,field.height-4)
        text: "清空搜索"; symbol: "close"; iconSize: 15
        visible: field.text.length > 0
        onClicked: { field.clear(); field.forceActiveFocus(); field.cleared() }
    }
}
