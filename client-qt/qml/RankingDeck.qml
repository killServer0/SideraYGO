import QtQuick
import QtQuick.Controls
import "Theme.js" as Theme
import "CardGeometry.js" as Geometry

Item {
    id: panel
    required property var entry
    required property string digits
    signal viewDeck()
    readonly property bool narrow: width < 695
    readonly property real titleHeight: Math.max(56, height * 0.1)
    readonly property bool available: !!entry?.main?.length
    readonly property real margin: narrow ? 51 : 67
    // 窄窗的牌宽受横向空间限制。按实际卡高把各区收拢，预留相等的区间距。
    readonly property real boardHeight: Math.min(height - titleHeight, (width - margin) * 0.91)
    readonly property real boardTop: titleHeight + (height - titleHeight - boardHeight) / 2

    Rectangle {
        id: banner
        width: openDeck.x - 12
        height: panel.titleHeight
        color: "#142a43"
        RankingArt {
            objectName: "rankBannerArt"
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width * 0.49
            height: parent.height
            paper: banner.color
            headline: true
            candidates: panel.entry?.art || []
        }
        Text {
            id: player
            x: 12
            width: Math.min(implicitWidth, banner.width * 0.39)
            height: banner.height
            text: panel.entry?.player || ""
            textFormat: Text.PlainText
            verticalAlignment: Text.AlignVCenter
            font.pixelSize: panel.narrow ? 18 : 22
            font.weight: Font.Bold
            color: Theme.text
            fontSizeMode: Text.Fit
            minimumPixelSize: 13
            wrapMode: Text.WrapAnywhere
            elide: Text.ElideRight
        }
        Text {
            x: player.x + player.width + 14
            width: banner.width * 0.74 - x
            height: banner.height
            text: panel.entry?.deck || ""
            textFormat: Text.PlainText
            color: Theme.secondary
            verticalAlignment: Text.AlignVCenter
            font.pixelSize: panel.narrow ? 15 : 18
            wrapMode: Text.WrapAnywhere
            fontSizeMode: Text.Fit
            minimumPixelSize: 13
            elide: Text.ElideRight
            style: Text.Outline
            styleColor: banner.color
        }
        HoverHandler { id: overTitle }
        ToolTip.visible: overTitle.hovered
        ToolTip.delay: 450
        ToolTip.text: player.text + " · " + (panel.entry?.deck || "")
    }
    IconAction {
        id: openDeck
        objectName: "rankViewDeck"
        anchors.right: parent.right
        anchors.verticalCenter: banner.verticalCenter
        width: panel.narrow ? 112 : 134
        height: 40
        caption: true
        iconAfter: true
        primary: true
        text: "查看卡组"
        symbol: "forward"
        font.pixelSize: panel.narrow ? 14 : 16
        enabled: panel.available && !!panel.entry.link
        background: Rectangle {
            x: 5
            width: openDeck.width - 10
            color: !openDeck.enabled ? Theme.buttonDisabled : openDeck.down ? Theme.primaryDown
                : openDeck.hovered ? "#edfaff" : "#c9e7f4"
            transform: Matrix4x4 { matrix: Qt.matrix4x4(1,-0.22,0,4, 0,1,0,0, 0,0,1,0, 0,0,0,1) }
        }
        onClicked: panel.viewDeck()
    }
    Text {
        objectName: "rankUnavailable"
        visible: !panel.available
        anchors.centerIn: parent
        text: "暂时没有可查看的牌表"
        color: Theme.secondary
        font.pixelSize: 16
    }
    Repeater {
        model: panel.available ? 3 : 0
        delegate: Item {
            id: section
            required property int index
            readonly property var cards: panel.entry?.[["main", "extra", "side"][index]] || []
            readonly property int columns: index === 0 ? Geometry.deckColumns(cards.length, true) : 15
            readonly property real gap: panel.narrow ? 2 : 3
            readonly property real pitch: (width - panel.margin + gap) / columns
            readonly property real tileWidth: Math.min(pitch - gap, (height / (index ? 1 : 4) - gap) * 177 / 254)
            readonly property real tileHeight: tileWidth * 254 / 177
            readonly property int rows: Math.ceil(cards.length / columns)
            y: panel.boardTop + panel.boardHeight * [0.03, 0.69, 0.85][index]
            width: panel.width
            height: panel.boardHeight * (index ? 0.15 : 0.63)
            Column {
                width: panel.margin
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: ["主卡组", "额外", "Side"][section.index]
                    font.pixelSize: panel.narrow ? 13 : 15
                    color: Theme.secondary
                }
                Text {
                    objectName: "rankZoneCount" + section.index
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: section.cards.length
                    font.pixelSize: panel.narrow ? 18 : 23
                    font.family: panel.digits
                    font.bold: true
                    color: Theme.number
                }
            }
            Repeater {
                model: section.cards.length
                delegate: DeckThumbnail {
                    id: tile
                    required property int index
                    readonly property int code: section.cards[index] || 0
                    x: panel.margin + (index % section.columns) * section.pitch + (section.pitch - width - section.gap) / 2
                    y: (section.height - section.rows * (height + section.gap) + section.gap) / 2
                       + Math.floor(index / section.columns) * (height + section.gap)
                    width: section.tileWidth
                    height: section.tileHeight
                    cardData: client.cardInfo(code)
                    scale: inspect.containsMouse ? 1.075 : 1
                    z: inspect.containsMouse ? 1 : 0
                    edgeColor: inspect.containsMouse ? Theme.own : Theme.input
                    DeckLimitMarker {
                        limit: {
                            const banlist = client.deckEditor.banlistIndex
                            return client.deckEditor.cardLimit(tile.code, tile.cardData.alias || 0)
                        }
                    }
                    MouseArea {
                        id: inspect
                        objectName: "rankCard-" + section.index + "-" + tile.index
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Window.window.showCardReference(panel, tile.code)
                    }
                }
            }
        }
    }
}
