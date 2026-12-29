import QtQuick
import QtQuick.Controls
import "Theme.js" as Theme

Item {
    id: panel
    required property var entry
    signal viewDeck()
    readonly property bool narrow: width < 695
    readonly property real titleHeight: Math.max(56, height * 0.1)
    readonly property bool available: !!entry?.main?.length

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
        text: "编辑卡组"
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
    DeckEditorGrid {
        id: grid
        objectName: "rankGrid"
        visible: panel.available
        y: panel.titleHeight + (panel.height - panel.titleHeight - height) / 2
        width: panel.width
        height: Math.min(implicitHeight, panel.height - panel.titleHeight - 8)
        editor: null
        dragLayer: null
        previewSections: {
            if (!panel.available) return []
            const banlist = client.deckEditor.banlistIndex
            return ["main", "extra", "side"].map((key, zone) => ({
                name: ["主卡组", "额外卡组", "副卡组"][zone],
                cards: (panel.entry[key] || []).map(code => {
                    const card = client.cardInfo(code)
                    return Object.assign({}, card, {code, limit: client.deckEditor.cardLimit(code, card.alias || 0)})
                })
            }))
        }
        onInspect: card => Window.window.showCardReference(panel, card.code)
    }
}
