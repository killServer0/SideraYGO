import QtQuick
import "Theme.js" as Theme

Item {
    id: heading
    required property string title
    property int seconds: -1
    property bool disconnected: false
    property bool cards: false
    property bool syncing: false
    readonly property bool slow: seconds>=3
    readonly property color accent: disconnected ? Theme.error : slow ? Theme.caution : Theme.own
    readonly property string text: title+(seconds>0 ? " "+seconds+" 秒" : "")
    implicitWidth: content.implicitWidth
    implicitHeight: content.implicitHeight+(cards || syncing ? 15 : 0)
    Accessible.role: Accessible.StaticText
    Accessible.name: text
    DuelPromptGlass {
        objectName: "waitHeadingBackground"
        visible: heading.cards
        anchors.centerIn: parent
        width: parent.width + 48
        height: parent.height + 28
        z: -1
    }
    Row {
        id: content
        spacing: 13
        anchors.horizontalCenter: parent.horizontalCenter
        Item {
            width: 30; height: 30
            anchors.verticalCenter: parent.verticalCenter
            Row {
                visible: !heading.cards
                anchors.centerIn: parent
                spacing: 3
                height: 23
                Repeater {
                    model: 4
                    Rectangle {
                        required property int index
                        width: 4; height: 5+index*6
                        anchors.bottom: parent.bottom
                        radius: 1.5
                        color: heading.accent
                        opacity: heading.disconnected ? (index>0 ? 0.2 : 1) : pulse
                        property real pulse: 1
                        SequentialAnimation on pulse {
                            running: heading.visible && !heading.cards && !heading.disconnected
                            loops: Animation.Infinite
                            PauseAnimation {duration: index*130}
                            NumberAnimation {to: 0.34; duration: 300}
                            NumberAnimation {to: 1; duration: 330}
                            PauseAnimation {duration: (3-index)*130}
                        }
                    }
                }
            }
            Repeater {
                model: heading.cards ? 3 : 0
                Rectangle {
                    required property int index
                    x: 1+index*6; y: 6-index*2
                    width: 17; height: 23; radius: 2
                    rotation: -14+index*12
                    color: "#172d49"
                    border.width: 1.6
                    border.color: Qt.alpha(heading.accent,0.48+index*0.26)
                }
            }
        }
        Text {
            text: heading.title
            font.pixelSize: 25; font.weight: Font.Bold; font.letterSpacing: 1
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.text
        }
        Text {
            visible: heading.seconds>0
            text: heading.seconds+" 秒"
            color: heading.accent
            font.pixelSize: 21; font.weight: Font.Bold
            anchors.verticalCenter: parent.verticalCenter
        }
    }
    // 无需操作时，用缓慢移动的细光线表示仍在等待。
    Item {
        visible: heading.cards || heading.syncing
        width: content.width; height: 2
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop {position: 0; color: "transparent"}
                GradientStop {position: 0.5; color: "#5584ddfd"}
                GradientStop {position: 1; color: "transparent"}
            }
        }
        Rectangle {
            id: beam
            objectName: "waitHeadingBeam"
            // 等待转为重连时标题会变短，逐帧按当前宽度计算行程。
            property real progress: 0
            x: progress * (parent.width - width)
            width: parent.width*0.45; height: 2
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop {position: 0; color: "transparent"}
                GradientStop {position: 0.5; color: Theme.own}
                GradientStop {position: 1; color: "transparent"}
            }
            SequentialAnimation on progress {
                running: beam.visible
                loops: Animation.Infinite
                NumberAnimation {from: 0; to: 1; duration: 1250; easing.type: Easing.InOutSine}
                NumberAnimation {to: 0; duration: 1250; easing.type: Easing.InOutSine}
            }
        }
    }
}
