import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

Switch {
    readonly property color accent: Theme.accent(Window.window)
    id:toggle
    property bool compact: false
    implicitHeight:36
    Layout.fillWidth:true
    Layout.preferredWidth:1
    leftPadding: compact ? 0 : 12
    rightPadding: compact ? 40 : 56
    hoverEnabled:true
    background:Rectangle {
        radius:4
        color:toggle.hovered ? Theme.buttonHover : "transparent"
        border.color:toggle.visualFocus ? toggle.accent : "transparent"
    }
    indicator:Rectangle {
        width: toggle.compact ? 32 : 42
        height: toggle.compact ? 18 : 22
        radius: height/2
        x: toggle.width-width-(toggle.compact ? 0 : 12)
        y: (toggle.height-height)/2
        color: toggle.checked ? toggle.accent : toggle.compact ? Qt.alpha(Theme.secondary,0.22) : Theme.input
        border.color: toggle.checked ? toggle.accent : toggle.compact ? Qt.alpha(Theme.secondary,0.44) : Theme.border
        Rectangle {
            width: parent.height-6; height: width; radius: width/2; y: 3
            x: toggle.checked ? parent.width-width-3 : 3
            color: toggle.checked ? Theme.primaryInk : toggle.compact ? Theme.secondary : Theme.muted
            Behavior on x {NumberAnimation {duration:100}}
        }
    }
    contentItem:Text {text:toggle.text;color:Theme.text;font.pixelSize:14;verticalAlignment:Text.AlignVCenter}
}
