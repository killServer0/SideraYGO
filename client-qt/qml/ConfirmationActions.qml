import QtQuick
import QtQuick.Layouts
import "Theme.js" as Theme

// 返回始终在左侧。即使确认操作暂不可用，两侧的命中区域也不移动。
RowLayout {
    id: actions
    property string cancelText: "返回"
    property string cancelName: ""
    property string confirmName: ""
    required property string confirmText
    required property string confirmIcon
    property bool confirmEnabled: true
    signal canceled()
    signal confirmed()
    Layout.fillWidth: true
    spacing: 20

    component Choice: IconAction {
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        implicitHeight: Theme.actionHeight
        caption: true
        font.pixelSize: Theme.actionFont
        font.weight: Font.DemiBold
        iconSize: 17
    }
    Choice {
        objectName: actions.cancelName
        symbol: "back"
        idleInk: accent
        background: ActionBeam {
            width: Math.min(parent.width, parent.implicitWidth)
            anchors.horizontalCenter: parent.horizontalCenter
            tone: parent.accent
            opacity: parent.down ? 0.4 : parent.hovered ? 1 : 0.82
        }
        text: actions.cancelText
        onClicked: actions.canceled()
    }
    Choice {
        objectName: actions.confirmName
        symbol: actions.confirmIcon
        text: actions.confirmText
        dangerous: true
        enabled: actions.confirmEnabled
        onClicked: actions.confirmed()
    }
}
