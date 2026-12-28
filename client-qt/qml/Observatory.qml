import QtQuick
import QtQuick.Controls

// 美术底图的 1920 × 1080 坐标系。牌表、对局和卡组名都来自运行时。
Item {
    id: room
    objectName: "observatory"
    required property var box
    required property real illumination
    required property bool canChoose
    readonly property real sx: width / 1920
    readonly property real sy: height / 1080
    readonly property point lens: Qt.point(x + 1541 * sx, y + 330 * sy)
    visible: opacity > 0

    Image {
        anchors.fill: parent
        source: "art/observatory/reading.webp"
        mipmap: true
    }
    Image {
        source: "art/observatory/rays.webp"
        x: 1090 * room.sx; y: 63 * room.sy
        width: 565 * room.sx; height: 529 * room.sy
        opacity: room.illumination
        mipmap: true
    }
    AbstractButton {
        id: choose
        objectName: "observatoryCase"
        x: 587 * room.sx; y: 683 * room.sy
        width: 746 * room.sx; height: 180 * room.sy
        enabled: room.canChoose
        hoverEnabled: true
        padding: 0
        text: room.box.deckName
        Accessible.name: "更换卡组，当前卡组为" + text
        onClicked: room.box.clicked()
        ToolTip.visible: hovered && room.box.showTitleTip && title.text !== text
        ToolTip.text: text
        ToolTip.delay: 450
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        background: Item {
            Image {
                x: -157 * room.sx; y: -48 * room.sy
                width: 1060 * room.sx; height: 285 * room.sy
                source: "art/observatory/carrier.webp"
                mipmap: true
            }
        }
        contentItem: Item {
            DeckTitle {
                id: title
                x: parent.width * 0.07; width: parent.width * 0.86
                y: parent.height * 0.535; height: parent.height * 0.26
                fullName: choose.text
                maximumLineCount: 1
                font.pixelSize: Math.round(30 * room.sy)
                font.bold: true
                color: "#ffedc5"
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                y: parent.height * 0.78
                text: "更换卡组"
                color: choose.hovered || choose.visualFocus ? "#fff8e3" : "#ecd1a1"
                font.pixelSize: Math.round(19 * room.sy)
                font.letterSpacing: 1
                Repeater {
                    model: 2
                    Rectangle {
                        required property int index
                        anchors.verticalCenter: parent.verticalCenter
                        width: 35; height: 1
                        x: index ? parent.width + 9 : -width - 9
                        color: "#a8d9ae71"
                    }
                }
            }
        }
        transform: Translate {
            y: choose.down ? 2 : choose.hovered || choose.visualFocus ? -3 : 0
            Behavior on y { NumberAnimation { duration: 105 } }
        }
    }
}
