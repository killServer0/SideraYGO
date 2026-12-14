import "Theme.js" as Theme
import QtQuick
import QtQuick.Controls

Dialog {
    id: dialog
    // 中心点使用弹窗父项坐标。大窗口放不下时只沿越界的轴平移。
    property point presentationCenter: parent ? Qt.point(parent.width / 2, parent.height / 2) : Qt.point(0, 0)
    x: presentationCenter.x - width / 2
    y: presentationCenter.y - height / 2
    margins: 8
    padding: 16
    topPadding: 12
    property bool inlineHeading: false
    background: Rectangle {
        radius: 18; border.color: dialog.inlineHeading ? "#8272cce4" : Theme.border
        gradient: Gradient {
            GradientStop {position:0;color:"#fb26385b"}
            GradientStop {position:1;color:"#fb131d38"}
        }
    }
    header: Rectangle {
        implicitHeight: dialog.inlineHeading ? 10 : heading.implicitHeight + 26
        color: "transparent"
        Canvas {
            anchors.right:parent.right;anchors.rightMargin:8;y:2;width:134;height:44
            visible:!dialog.inlineHeading && heading.implicitWidth < heading.width-width
            onPaint:{
                const c=getContext("2d");c.reset()
                c.beginPath();c.strokeStyle="#6087b5";c.lineWidth=0.7
                for(const [x,y] of [[3,2],[55,21],[81,9],[102,31],[127,21]]){
                    c.lineTo(x,y);c.fillStyle="#d5edff";c.fillRect(x-1,y-1,2,2)
                }
                c.stroke()
                c.fillStyle="#d1f3ff";c.fillRect(102,24,1,14);c.fillRect(97,31,11,1)
            }
        }
        Text {
            id: heading
            visible: !dialog.inlineHeading
            x: 18; y: 12; width: parent.width - 36
            text: dialog.title; color: Theme.text; font.pixelSize: 15; font.weight: Font.DemiBold
            wrapMode: Text.Wrap
        }
    }
    property bool rightClickEnabled: false
    signal rightClicked()
    // 覆盖完整弹框，包括标题和内边距；只接收右键，左键仍交给原控件。
    MouseArea {
        parent: dialog.contentItem ? dialog.contentItem.parent : null
        anchors.fill: parent; z: 10000
        enabled: dialog.visible && dialog.rightClickEnabled
        acceptedButtons: Qt.RightButton
        onClicked: dialog.rightClicked()
    }
    enter: Transition {
        ParallelAnimation {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 140 }
            NumberAnimation { property: "scale"; from: 0.96; to: 1; duration: 140; easing.type: Easing.OutCubic }
        }
    }
    exit: Transition {
        ParallelAnimation {
            NumberAnimation { property: "opacity"; to: 0; duration: 90 }
            NumberAnimation { property: "scale"; to: 0.98; duration: 90 }
        }
    }
}
