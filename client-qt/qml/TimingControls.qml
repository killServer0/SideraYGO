import QtQuick
import QtQuick.Controls
import "Theme.js" as Theme

Item {
    id: controls
    property var session: client.session
    property bool compact: false
    property bool vertical: false
    property bool squareButtons: false
    property var shuffleOption
    readonly property int buttonCount: squareButtons ? 4 : 3
    signal shuffleRequested(int index, int serial)
    property real buttonHeight: 30
    property real textSize: compact ? 11 : 13
    property real spacing: 5
    implicitWidth: grid.implicitWidth
    implicitHeight: grid.implicitHeight
    AstralGlass {
        objectName: "handControlGlass"
        visible: controls.squareButtons
        anchors.fill: parent
        tintOpacity: Theme.glassControlOpacity
        radius: controls.buttonHeight * 0.16
        Rectangle {
            x: controls.buttonHeight + controls.spacing / 2
            width: 1; height: parent.height * 0.58
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.glassLine
        }
    }
    Grid {
        id: grid
        columns: controls.vertical ? 1 : controls.buttonCount
        spacing: controls.spacing
        Repeater {
            model: (controls.squareButtons ? [{mode: "shuffle", label: "整理手牌", icon: "shuffle"}] : []).concat([
                {mode: 1, label: "忽略时点", icon: "ignore"},
                {mode: 2, label: "全部时点", icon: "all"},
                {mode: 3, label: "可用时点", icon: "available"}])
            delegate: UiButton {
                id: button
                required property var modelData
                readonly property bool shuffle: modelData.mode === "shuffle"
                property int pressedSerial: -1
                objectName: shuffle ? "shuffleHandButton" : "timingMode-" + modelData.mode
                text: controls.squareButtons ? "" : modelData.label
                Accessible.name: modelData.label
                implicitHeight: controls.buttonHeight
                width: controls.squareButtons ? controls.buttonHeight : controls.vertical ? controls.width : controls.compact ? (controls.width - controls.spacing * (controls.buttonCount-1)) / controls.buttonCount : implicitWidth
                topPadding: 0; bottomPadding: 0
                leftPadding: controls.compact ? 2 : 12
                rightPadding: leftPadding
                font.pixelSize: controls.textSize
                font.weight: controls.squareButtons ? Font.DemiBold : Font.Normal
                highlighted: controls.session.chainMode === modelData.mode
                enabled: !shuffle || !!controls.shuffleOption
                readonly property bool timing: controls.squareButtons && !shuffle
                integrated: controls.squareButtons
                readonly property color controlInk: highlighted ? Theme.accent(Window.window) : hovered && enabled ? Theme.text : Theme.secondary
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
                        anchors.bottomMargin: controls.buttonHeight * 0.07
                        text: button.modelData.label.slice(0, 2)
                        font.pixelSize: Math.round(controls.buttonHeight * 0.30)
                        font.weight: Font.Medium
                        color: button.controlInk
                    }
                    ControlIcon {
                        objectName: "controlIcon-" + button.modelData.mode
                        anchors.centerIn: parent; visible: controls.squareButtons
                        anchors.verticalCenterOffset: button.timing ? -controls.buttonHeight * 0.19 : 0
                        width: controls.buttonHeight * (button.timing ? 0.94 : 1.24); height: width; scale: 0.5
                        kind: button.modelData.icon
                        ink: button.controlInk
                        opacity: button.enabled ? 1 : 0.45
                    }
                }
                onPressed: if(shuffle) pressedSerial = controls.session.request.serial
                onClicked: {
                    if(shuffle) {
                        if(controls.shuffleOption && pressedSerial === controls.session.request.serial)
                            controls.shuffleRequested(controls.shuffleOption.index, pressedSerial)
                    } else controls.session.chainMode = controls.session.chainMode === modelData.mode ? 0 : modelData.mode
                }
                ToolTip.visible: hovered; ToolTip.text: modelData.label
            }
        }
    }
}
