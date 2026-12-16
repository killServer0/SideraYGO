import QtQuick
import QtQuick.Controls
import "Theme.js" as Theme

Grid {
    id: controls
    property var session: client.session
    property bool compact: false
    property bool vertical: false
    property bool squareButtons: false
    property bool showSurrender: false
    property bool surrenderEnabled: false
    property var shuffleOption
    readonly property int buttonCount: (showSurrender ? 4 : 3) + (squareButtons ? 1 : 0)
    signal surrenderRequested()
    signal shuffleRequested(int index, int serial)
    property real buttonHeight: 30
    property real textSize: compact ? 11 : 13
    columns: vertical ? 1 : buttonCount
    spacing: 5
    Repeater {
        model: (controls.showSurrender ? [{mode: 0, label: "投降", icon: "surrender", surrender: true}] : [])
            .concat(controls.squareButtons ? [{mode: "shuffle", label: "整理手牌", icon: "shuffle"}] : [], [
            {mode: 1, label: "忽略时点", icon: "ignore"},
            {mode: 2, label: "全部时点", icon: "all"},
            {mode: 3, label: "可用时点", icon: "available"}])
        delegate: UiButton {
            id: button
            required property var modelData
            readonly property bool shuffle: modelData.mode === "shuffle"
            property int pressedSerial: -1
            objectName: shuffle ? "shuffleHandButton" : modelData.surrender ? "surrenderButton" : "timingMode-" + modelData.mode
            text: controls.squareButtons ? "" : modelData.label
            Accessible.name: modelData.label
            dangerous: modelData.surrender === true
            implicitHeight: controls.buttonHeight
            width: controls.squareButtons ? controls.buttonHeight : controls.vertical ? controls.width : controls.compact ? (controls.width - controls.spacing * (controls.buttonCount-1)) / controls.buttonCount : implicitWidth
            topPadding: 0; bottomPadding: 0
            leftPadding: controls.compact ? 2 : 12
            rightPadding: leftPadding
            font.pixelSize: controls.textSize
            font.weight: controls.squareButtons ? Font.DemiBold : Font.Normal
            highlighted: !modelData.surrender && controls.session.chainMode === modelData.mode
            enabled: shuffle ? !!controls.shuffleOption : !modelData.surrender || controls.surrenderEnabled
            readonly property bool timing: controls.squareButtons && !shuffle && !modelData.surrender
            flat: timing
            contentItem: Item {
                implicitWidth: caption.implicitWidth; implicitHeight: caption.implicitHeight
                Text {
                    id: caption
                    anchors.fill: parent; visible: !controls.squareButtons
                    text: button.text; font: button.font
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                    color: !button.enabled ? Theme.disabledText : button.highlighted ? Theme.primaryInk : Theme.text
                }
                Text {
                    objectName: "timingCaption-" + button.modelData.mode
                    visible: button.timing
                    anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom
                    anchors.bottomMargin: controls.buttonHeight * 0.05
                    text: button.modelData.label.slice(0, 2)
                    font.pixelSize: Math.round(controls.buttonHeight * 0.35)
                    font.weight: Font.DemiBold
                    color: button.highlighted ? Theme.primaryInk : Theme.secondary
                }
                ControlIcon {
                    objectName: "controlIcon-" + button.modelData.mode
                    anchors.centerIn: parent; visible: controls.squareButtons
                    anchors.verticalCenterOffset: button.timing ? -controls.buttonHeight * 0.19 : 0
                    width: controls.buttonHeight * (button.timing ? 0.47 : 0.62); height: width
                    kind: button.modelData.icon
                    ink: button.modelData.surrender ? "#ffffff" : button.highlighted ? Theme.primaryInk : Theme.text
                    opacity: button.enabled ? 1 : 0.45
                }
            }
            onPressed: if(shuffle) pressedSerial = controls.session.request.serial
            onClicked: {
                if(shuffle) {
                    if(controls.shuffleOption && pressedSerial === controls.session.request.serial)
                        controls.shuffleRequested(controls.shuffleOption.index, pressedSerial)
                } else if(modelData.surrender) controls.surrenderRequested()
                else controls.session.chainMode = controls.session.chainMode === modelData.mode ? 0 : modelData.mode
            }
            ToolTip.visible: hovered; ToolTip.text: modelData.label
        }
    }
}
