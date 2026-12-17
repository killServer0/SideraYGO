import QtQuick
import QtQuick.Controls
import "Theme.js" as Theme

AbstractButton {
    id: thumb
    required property int code
    required property int size
    property int nameWidth: 0
    readonly property var card: code ? client.cardInfo(code) : ({})
    readonly property string title: code ? card.name || "未知卡片" : "未公开"
    objectName: "historyCard-"+code
    width: size + (nameWidth ? 7 + nameWidth : 0)
    height: size
    enabled: !!code
    hoverEnabled: true
    focusPolicy: Qt.NoFocus
    Accessible.name: title
    onHoveredChanged: {
        Window.window?.trackReading(thumb,hovered)
        if (hovered) Window.window.previewOnHover(thumb,()=>client.inspectCode(code))
    }
    onClicked: Window.window.showCardReference(thumb,code)
    ToolTip.text: title
    ToolTip.visible: hovered && (!nameWidth || label.truncated)
    ToolTip.delay: 380
    background: null
    contentItem: Item {
        Rectangle {
            width: thumb.size; height: width
            radius: 4; color: Theme.canvas
            Item {
                anchors.fill: parent; anchors.margins: 1; clip: true
                Image {
                    id: art
                    // 截取卡面中部的插画，避开卡名、星级与效果框。
                    width: parent.width / 0.74
                    height: width * 1.44
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: -height * 0.18
                    source: thumb.code ? thumb.card.image || "" :
                        thumb.visible ? Theme.backSource(thumb.Window.window?.appearance?.cardBacks?.sourceFor(0) || "") : ""
                    sourceSize.width: 144
                    asynchronous: true
                    visible: status===Image.Ready
                }
                Text {
                    anchors.centerIn: parent
                    width: parent.width
                    visible: !art.visible
                    text: thumb.code ? thumb.title.slice(0,4) : "？"
                    font.pixelSize: thumb.code ? 12 : 18
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WrapAnywhere
                    color: Theme.secondary
                }
            }
            Rectangle {
                anchors.fill: parent; radius: 4; color: "transparent"
                border.color: thumb.hovered ? Theme.gold : Theme.borderSoft
                border.width: thumb.hovered ? 2 : 1
            }
        }
        Text {
            id: label
            x: thumb.size + 7; width: thumb.nameWidth
            anchors.verticalCenter: parent.verticalCenter
            visible: width > 0
            text: thumb.title; textFormat: Text.PlainText; elide: Text.ElideRight
            font.pixelSize: 14; color: thumb.hovered ? Theme.gold : Theme.text
        }
    }
}
