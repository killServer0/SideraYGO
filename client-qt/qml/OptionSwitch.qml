import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

Switch {
    readonly property color accent: Theme.accent(Window.window)
    id:toggle
    implicitHeight:36
    Layout.fillWidth:true
    Layout.preferredWidth:1
    leftPadding:12;rightPadding:56
    hoverEnabled:true
    background:Rectangle {
        radius:4
        color:toggle.hovered ? Theme.buttonHover : "transparent"
        border.color:toggle.visualFocus ? toggle.accent : "transparent"
    }
    indicator:Rectangle {
        width:42;height:22;radius:11;x:toggle.width-width-12;y:(toggle.height-height)/2
        color:toggle.checked?toggle.accent:Theme.input
        border.color:toggle.checked?toggle.accent:Theme.border
        Rectangle {
            width:16;height:16;radius:8;y:3
            x:toggle.checked?23:3;color:toggle.checked?Theme.primaryInk:Theme.muted
            Behavior on x {NumberAnimation {duration:100}}
        }
    }
    contentItem:Text {text:toggle.text;color:Theme.text;font.pixelSize:14;verticalAlignment:Text.AlignVCenter}
}
