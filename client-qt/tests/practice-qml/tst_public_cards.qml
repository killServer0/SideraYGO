import QtQuick
import QtTest
import "../../qml" as App

Item {
    App.Main { id: ui; width: 1100; height: 760; avatarLookupEnabled: false }
    TestCase {
        name: "PublicCards"
        when: windowShown
        function item(name) {
            const result = findChild(ui.contentItem,name) || findChild(ui,name)
            verify(result !== null, name)
            return result
        }
        function reveal(player, codes) {
            const hexByte = n => (n & 255).toString(16).padStart(2,"0")
            const entry = (code,i) => hexByte(code)+hexByte(code>>8)+hexByte(code>>16)+hexByte(code>>24)+hexByte(player)+"01"+hexByte(i)
            testDriver.roomPacket(1,"1f0001"+hexByte(codes.length)+codes.map(entry).join(""))
        }
        function cleanup() {
            item("homeCardSearch").close()
            item("cardReferenceDialog").close()
            client.session.leave()
        }
        function test_searchAndSide() {
            if(testDriver.practiceDataRoot())
                verify(client.loadData("file:///"+testDriver.practiceDataRoot().replace(/\\/g,"/")))
            client.enableHome()
            const lookup=item("homeCardSearch"), session=client.session
            testDriver.startSideLobby()
            tryCompare(session,"inLobby",true)
            const cards=[10045474,14558127,23995346,46986414,53129443,83764718,89631139]
            const main=[89631139,46986414,14558127,83764718,53129443,10045474]
            verify(session.submitDeckData({main:Array.from({length:40},(_,i)=>main[Math.floor(i/3)%main.length]),
                extra:Array(15).fill(23995346),side:Array.from({length:15},(_,i)=>main[i%main.length])}))
            testDriver.sideTransition(true)
            testDriver.roomPacket(1,"040005401f0000401f000028000f0028000f00")
            tryCompare(session,"inDuel",true)
            tryVerify(()=>session.info.gameNumber===1)
            tryVerify(()=>!item("homeTransition").moving)
            lookup.open()
            tryCompare(lookup,"opened",true)
            verify(lookup.height<110,"无记录时只保留搜索栏")
            if(captureDirectory)grabImage(ui.contentItem).save(captureDirectory+"/lookup-empty.png")
            reveal(1,cards)
            reveal(0,cards.slice(0,4))
            const other=findChild(lookup.contentItem,"recentOpponent")
            const own=findChild(lookup.contentItem,"recentOwn")
            tryCompare(other,"visible",true)
            tryCompare(own,"visible",true)
            verify(other.y<own.y)
            const tile=findChild(other,"publicCard-89631139")
            waitForRendering(ui.contentItem)
            if(captureDirectory)grabImage(ui.contentItem).save(captureDirectory+"/lookup-recent.png")
            mouseClick(tile)
            const detail=item("cardReferenceDialog")
            tryCompare(detail,"opened",true)
            compare(detail.targetCode,89631139)
            const preview=findChild(detail.contentItem,"referencePreview")
            if(preview.card.series?.length) {
                waitForRendering(ui.contentItem)
                mouseClick(findChild(preview,"detailSeries-0"))
                const series=item("seriesDialog")
                tryCompare(series,"opened",true)
                compare(findChild(series.contentItem,"seriesPreview").card.code,89631139)
                series.close()
                tryCompare(series,"visible",false)
            } else detail.close()
            tryCompare(detail,"visible",false)
            const input=findChild(lookup.contentItem,"homeSearchInput")
            input.text="14558127"
            tryCompare(other,"visible",false)
            compare(lookup.matches[0].code,14558127)
            input.clear()
            tryCompare(other,"visible",true)
            lookup.close()
            tryCompare(lookup,"visible",false)
            testDriver.sideTransition(false)
            const editor=item("deckEditorDialog")
            tryCompare(editor,"opened",true)
            const before=client.deckEditor.data
            const side=item("sideOpponent")
            tryCompare(side,"visible",true)
            const mainGroup=item("sideOpponentMain"), extraGroup=item("sideOpponentExtra")
            compare(mainGroup.codes,[89631139,83764718,53129443,46986414,14558127,10045474])
            compare(extraGroup.codes,[23995346])
            verify(!item("sideOpponentOther").visible)
            waitForRendering(ui.contentItem)
            const hover=findChild(side,"publicCard-14558127")
            mouseMove(hover,10,10)
            tryCompare(hover,"hovered",true)
            tryVerify(()=>client.detail.code===14558127)
            mouseMove(editor,10,10)
            wait(150)
            for(const size of [[1100,760],[2560,1377]]) {
                ui.width=size[0];ui.height=size[1]
                waitForRendering(ui.contentItem)
                const main=item("editorZone-0")
                verify(main.mapToItem(side,main.width,0).x<=0)
                verify(side.mapToItem(editor,side.width,0).x<=editor.width)
                verify(mainGroup.y+mainGroup.height<=extraGroup.y)
                verify(extraGroup.y+extraGroup.height<=side.height+1)
                if(captureDirectory)grabImage(ui.contentItem).save(captureDirectory+"/side-public-"+ui.width+".png")
            }
            mouseClick(findChild(extraGroup,"publicCard-23995346"))
            tryCompare(detail,"opened",true)
            compare(detail.targetCode,23995346)
            detail.close()
            tryCompare(detail,"visible",false)
            const card=findChild(side,"publicCard-89631139")
            mouseClick(card,5,5,Qt.RightButton)
            mouseClick(card)
            tryCompare(detail,"opened",true)
            compare(detail.targetCode,89631139)
            compare(client.deckEditor.data,before)
            detail.close()
            tryCompare(detail,"visible",false)
            client.session.leave()
            editor.close()
            tryVerify(()=>!item("homeTransition").moving)
            lookup.open()
            tryCompare(lookup,"opened",true)
            tryCompare(other,"visible",true)
            if(captureDirectory)grabImage(ui.contentItem).save(captureDirectory+"/lookup-home.png")
        }
        function test_scrollAllOpponentCards() {
            client.enableHome()
            testDriver.startSideLobby()
            const session=client.session
            tryCompare(session,"inLobby",true)
            verify(session.submitDeckData({main:Array(40).fill(89631139),extra:[],side:[]}))
            testDriver.sideTransition(true)
            testDriver.roomPacket(1,"040005401f0000401f000028000f0028000f00")
            const cards=Array.from({length:36},(_,i)=>90000000+i)
            reveal(1,cards)
            reveal(0,cards)
            tryVerify(()=>session.matchOpponentCards.length===36 && session.recentOwnCards.length===16
                && !item("homeTransition").moving)
            const lookup=item("homeCardSearch")
            lookup.open()
            tryCompare(lookup,"opened",true)
            const own=findChild(lookup.contentItem,"recentOwn")
            const oldest=findChild(own,"publicCard-90000020")
            verify(!!oldest)
            verify(oldest.mapToItem(ui.contentItem,0,oldest.height).y<=ui.height)
            mouseClick(oldest)
            const detail=item("cardReferenceDialog")
            tryCompare(detail,"opened",true)
            compare(detail.targetCode,90000020)
            detail.close()
            tryCompare(detail,"visible",false)
            lookup.close()
            tryCompare(lookup,"visible",false)
            testDriver.sideTransition(false)
            const editor=item("deckEditorDialog")
            tryCompare(editor,"opened",true)
            const side=item("sideOpponent")
            tryVerify(()=>side.codes.length===36)
            verify(!item("sideOpponentMain").visible)
            verify(!item("sideOpponentExtra").visible)
            compare(item("sideOpponentOther").codes.length,36)
            waitForRendering(ui.contentItem)
            mouseWheel(side,40,100,0,-2400)
            const last=()=>findChild(side,"publicCard-90000000")
            tryVerify(()=>!!last() && !last().GridView.view.moving && last().mapToItem(side,0,last().height).y<=side.height)
            waitForRendering(ui.contentItem)
            if(captureDirectory)grabImage(ui.contentItem).save(captureDirectory+"/side-public-scroll.png")
            mouseClick(last())
            tryCompare(detail,"opened",true)
            compare(detail.targetCode,90000000)
            editor.close()
        }
    }
}
