import QtQuick
import QtQuick.Controls
import "OpeningArt.js" as Art

// 牌面移动，点击区始终留在展开后的落点。请求换轮时丢弃旧的按下动作。
AbstractButton {
    id: card
    required property int index
    required property int serial
    required property bool shown
    required property int submitted
    required property int leavingChoice
    signal chosen(int requestSerial, int option)

    readonly property bool order: index >= 3
    readonly property int option: order ? index - 3 : index
    readonly property real side: order ? (option ? 1 : -1) : index - 1
    readonly property real offsetX: side * (order ? 68 : 127)
    property int pressedSerial: -1
    objectName: (order ? "openingOrder-" : "openingChoice-") + option
    text: ["剪刀", "石头", "布", "先攻", "后攻"][index]
    focusPolicy: Qt.NoFocus
    hoverEnabled: true
    onPressed: pressedSerial = serial
    onClicked: chosen(pressedSerial, option)
    onHoveredChanged: if (enabled && hovered) sweep.restart()
    HoverHandler { cursorShape: Qt.PointingHandCursor; enabled: card.enabled }

    width: 110; height: 158
    x: (parent.width - width)/2 + offsetX
    y: order ? 78 : 84
    z: (order ? 5 : 0) + hot + raised * 2
    visible: shown || progress > 0

    property real progress: shown ? 1 : 0
    Behavior on progress {
        NumberAnimation {
            duration: card.shown ? (card.order ? 200 : 250) : (card.order ? 180 : 133)
            easing.type: card.shown ? Easing.OutBack : Easing.InOutQuad
            easing.overshoot: 1.4
        }
    }
    property real hot: enabled && hovered ? 1 : 0
    property real squeeze: down ? 1 : 0
    property real raised: !order && submitted === index + 1 ? 1 : 0
    property real dim: !order && submitted && submitted !== index + 1 ? 1 : 0
    Behavior on hot { NumberAnimation { duration: 116; easing.type: Easing.InOutQuad } }
    Behavior on squeeze { NumberAnimation { duration: 50 } }
    Behavior on raised { NumberAnimation { duration: 130 } }
    Behavior on dim { NumberAnimation { duration: 116 } }

    Item {
        id: face
        width: card.width; height: card.height
        readonly property real entry: card.shown ? card.progress : 1
        readonly property real out: card.shown ? 0 : 1 - card.progress
        readonly property real light: Math.min(1, card.hot + card.raised + card.squeeze)
        x: -card.offsetX * (1-entry) + card.side * 14 * out
        y: 86 - card.y - (card.index === 1 ? 15 : 12) * card.hot + (1-entry) * (card.order ? 33 : 64)
           + 8 * card.dim - 11 * card.raised * (1-card.hot) + card.squeeze * 5
           + out * (card.order && card.option === card.leavingChoice ? -56 : 38)
        rotation: card.side * (card.order ? 5 : 8) * entry * (1-.55*card.raised) - (1-entry)*6
        scale: 1-.055*card.squeeze-.08*card.dim-.055*card.raised
        opacity: Math.min(1, entry*1.8) * (1-out) * (1-.5*card.dim)
        Rectangle { y: 4+4*card.hot; width: 110; height: 160; radius: 8; color: "#63071221" }
        Image {
            objectName: "openingFace"
            anchors.fill: parent
            source: Art.card(card.index, false)
            sourceSize: Qt.size(440,632)
            mipmap: true
        }
        Image {
            anchors.fill: parent
            source: Art.card(card.index, true)
            sourceSize: Qt.size(440,632)
            mipmap: true
            opacity: face.light
        }
        Text {
            objectName: "orderEnglish"
            anchors.horizontalCenter: parent.horizontalCenter
            y: 49-height/2
            visible: card.order
            text: card.option === 0 ? "GO FIRST" : "GO SECOND"
            color: card.option === 0 ? "#a0eaff" : "#ffbac9"
            font.family: "Bahnschrift"
            font.pixelSize: 11; font.letterSpacing: 1; font.weight: Font.DemiBold
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: (card.order ? 85 : 120)-height/2
            text: card.text
            color: card.order ? "#f4fbff" : face.light > .5 ? "white" : "#e2f3ff"
            font.pixelSize: card.order ? 31 : 21
            font.letterSpacing: 1
            font.weight: card.order || face.light > .5 ? Font.DemiBold : Font.Normal
        }
        Rectangle { anchors.fill: parent; radius: 8; color: "#84cdf6ff"; opacity: .3*card.squeeze }
        Item {
            anchors.fill: parent; anchors.margins: 3
            visible: sweep.running
            opacity: card.hot
            clip: true
            Rectangle {
                id: gleam
                y: -32; rotation: 21; width: 54; height: 211
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: "transparent" }
                    GradientStop { position: .52; color: "#2fe6fbff" }
                    GradientStop { position: 1; color: "transparent" }
                }
                NumberAnimation { id: sweep; target: gleam; property: "x"; from: -82; to: 153; duration: 283 }
            }
        }
    }
}
