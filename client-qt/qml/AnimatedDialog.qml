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
    property bool duelPanel:false
    background: AstralGlass {
        floating: true
        tintOpacity: dialog.duelPanel ? 0.89 : 0.84
    }
    header: Item {
        implicitHeight: dialog.inlineHeading ? 10 : heading.implicitHeight + 24
        Text {
            id: heading
            visible: !dialog.inlineHeading
            x: 18; y: 12; width: parent.width - 36
            text: dialog.title; color: Theme.text; font.pixelSize: 18; font.weight: Font.DemiBold
            wrapMode: Text.Wrap
        }
        Rectangle {
            visible: !dialog.inlineHeading
            anchors.bottom: parent.bottom
            x: 18; width: parent.width - 36; height: 1
            color: Qt.alpha(Theme.accent(Window.window), 0.20)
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
