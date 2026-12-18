import QtQuick
import QtTest
import "../../qml" as App

Item {
    id: scene
    width: 140
    height: 201
    QtObject {
        id: mockDisplay
        property string pictures: "ygopro"
        property var cache: ({})
        signal pictureReady(int code)
        function picture(code) { return cache[code] || "" }
    }
    Component {
        id: card
        App.CardTile {
            property var client: ({cardDisplay: mockDisplay})
            anchors.fill: parent
        }
    }
    Component {
        id: projection
        App.DeckProjection {
            property var client: ({cardDisplay: mockDisplay})
        }
    }
    TestCase {
        name: "CardLoading"
        when: windowShown
        function init() { mockDisplay.cache = ({}) }

        function test_reuseProjection() {
            const data = client.cardInfo(46986414)
            mockDisplay.cache[data.code] = client.assets.cover.replace("cover.jpg", "hd.webp")
            const home = createTemporaryObject(projection, scene, {sections: [{cards: [data]}]})
            tryVerify(() => findChild(home, "projectedDeckCard-0-0")?.artworkReady)
            const tile = createTemporaryObject(card, scene, {cardData: data})
            compare(findChild(tile, "cardArtwork").status, Image.Ready, "组卡复用首页的高清图")
        }

        function test_localUntilDecoded() {
            const first = client.cardInfo(14558127)
            const next = client.cardInfo(89631139)
            const tile = createTemporaryObject(card, scene, {cardData: first})
            verify(tile.artworkReady, "首次加载即有本地卡面")
            // 两种纯色分别代表标清和高清，用像素核对换图。
            mockDisplay.cache[first.code] = client.assets.cover.replace("cover.jpg", "hd.webp")
            mockDisplay.pictureReady(first.code)
            verify(tile.artworkReady, "切到高清时不露出文字占位")
            tryCompare(findChild(tile, "cardArtwork"), "status", Image.Ready)
            fuzzyCompare(grabImage(tile).pixel(70, 80).r, 0x49 / 255, 0.03)
            mockDisplay.cache[next.code] = Qt.resolvedUrl("../../qml/art/stardust.png").toString()
            tile.cardData = next
            verify(tile.artworkReady, "命中高清缓存时也先显示本地卡面")
            verify(grabImage(tile).pixel(70, 80).r > 0.55, "切卡不能沿用上一张图")
            if (captureDirectory) grabImage(tile).save(captureDirectory + "/card-local.png")
            tile.cardData = {kind: "hidden", known: false, code: next.code}
            wait(50)
            verify(!tile.artworkReady, "切到未知卡后不回填正面")
        }
    }
}
