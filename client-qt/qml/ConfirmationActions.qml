import QtQuick
import QtQuick.Layouts

// 返回始终在左侧。即使确认操作暂不可用，两侧的命中区域也不移动。
RowLayout {
    id: actions
    property string cancelText: "返回"
    property string cancelName: ""
    required property string confirmText
    required property string confirmIcon
    property bool confirmEnabled: true
    signal canceled()
    signal confirmed()
    Layout.fillWidth: true
    spacing: 12

    component Choice: IconAction {
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        implicitHeight: 38
        caption: true
        primary: true
        font.weight: Font.DemiBold
        iconSize: 17
    }
    Choice {
        objectName: actions.cancelName
        symbol: "back"
        text: actions.cancelText
        onClicked: actions.canceled()
    }
    Choice {
        symbol: actions.confirmIcon
        text: actions.confirmText
        dangerous: true
        enabled: actions.confirmEnabled
        onClicked: actions.confirmed()
    }
}
