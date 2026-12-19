import QtQuick
import QtQuick.Controls

Item {
    id: controls
    property var session: client.session
    property bool compact: false
    property bool vertical: false
    property bool handDock: false
    property var shuffleOption
    readonly property int buttonCount: handDock ? 4 : 3
    signal shuffleRequested(int index, int serial)
    property real buttonHeight: 30
    property real textSize: compact ? 11 : 13
    property real spacing: 5
    implicitWidth: grid.implicitWidth
    implicitHeight: grid.implicitHeight
    readonly property real unit: handDock ? width / 176 : 1
    Rectangle {
        visible: controls.handDock
        x: 37 * controls.unit
        width: Math.max(0.75, 0.65 * controls.unit)
        height: 15 * controls.unit
        y: parent.height - 23 * controls.unit
        gradient: Gradient {
            GradientStop { position: 0; color: "#0087abc9" }
            GradientStop { position: 0.5; color: "#b087abc9" }
            GradientStop { position: 1; color: "#0087abc9" }
        }
    }
    Grid {
        id: grid
        columns: controls.vertical ? 1 : controls.buttonCount
        spacing: controls.handDock ? 0 : controls.spacing
        Repeater {
            model: (controls.handDock ? [{mode: "shuffle", label: "整理手牌"}] : []).concat([
                {mode: 1, label: "忽略时点"},
                {mode: 2, label: "全部时点"},
                {mode: 3, label: "可用时点"}])
            delegate: Button {
                id: button
                required property var modelData
                readonly property bool shuffle: modelData.mode === "shuffle"
                property int pressedSerial: -1
                objectName: shuffle ? "shuffleHandButton" : "timingMode-" + modelData.mode
                text: controls.handDock ? "" : modelData.label
                Accessible.name: modelData.label
                implicitHeight: controls.buttonHeight
                width: controls.handDock ? (shuffle ? 37 : (176-37)/3) * controls.unit
                    : controls.vertical ? controls.width : controls.compact ? (controls.width - controls.spacing * (controls.buttonCount-1)) / controls.buttonCount : implicitWidth
                padding: 0
                focusPolicy: Qt.NoFocus
                font.pixelSize: controls.textSize
                font.letterSpacing: controls.handDock ? 0.5 * controls.unit : 0
                font.weight: highlighted ? Font.DemiBold : Font.Medium
                hoverEnabled: true
                highlighted: controls.session.chainMode === modelData.mode
                enabled: !shuffle || !!controls.shuffleOption
                readonly property color controlInk: down ? "#ffffff" : highlighted ? "#9ce5ff"
                    : hovered ? "#ecf8ff" : shuffle ? "#bdd5ed" : "#b5c7dd"
                background: ActionBeam {
                    objectName: "timingBeam-" + button.modelData.mode
                    unit: controls.unit
                    opacity: !button.enabled ? 0 : button.down || button.highlighted ? 1 : button.hovered ? 0.55 : 0
                }
                contentItem: Item {
                    implicitWidth: caption.implicitWidth + 24
                    readonly property real center: controls.handDock ? height - 15.5 * controls.unit : height / 2
                    Text {
                        id: caption
                        objectName: "timingCaption-" + button.modelData.mode
                        visible: !button.shuffle
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: parent.center - height/2
                        text: controls.handDock ? button.modelData.label.slice(0, 2) : button.text
                        font: button.font
                        color: button.controlInk
                    }
                    ControlIcon {
                        objectName: "controlIcon-shuffle"
                        visible: button.shuffle
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: parent.center - height/2
                        width: button.shuffle ? 67.5 * controls.unit : 0
                        height: width; scale: 1/3
                        kind: "shuffle"
                        ink: button.controlInk
                        opacity: button.enabled ? 1 : 0.38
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
