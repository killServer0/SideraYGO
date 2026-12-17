import QtQuick
import QtTest
import "../../qml" as App

Item {
    App.Main { id: ui; width: 1920; height: 1080; avatarLookupEnabled: false }
    TestCase {
        name: "DuelJournal"
        when: windowShown
        function item(name) {
            const result=findChild(ui.contentItem,name) || findChild(ui,name)
            verify(!!result,name)
            return result
        }
        function cleanup() {
            item("cardReferenceDialog").close()
            item("duelLogDialog").close()
            client.session.leave()
        }
        function test_cardFlow() {
            if(testDriver.practiceDataRoot())
                verify(client.loadData("file:///"+testDriver.practiceDataRoot().replace(/\\/g,"/")))
            client.enableHome()
            const s=client.session
            testDriver.startSideLobby()
            tryCompare(s,"inLobby",true)
            testDriver.sideTransition(true)
            const send=hex=>testDriver.roomPacket(1,hex)
            const u32=n=>[0,8,16,24].map(b=>((n>>b)&255).toString(16).padStart(2,"0")).join("")
            const move=(code,from,to,reason)=>send("32"+u32(code)+from+to+u32(reason||0))
            const link=(code,at,index)=>send("46"+u32(code)+at+"00"+at+"000000000"+index)
            send("040005401f0000401f000028000f0028000f00")
            tryCompare(s,"inDuel",true)
            tryVerify(()=>!item("homeTransition").moving)
            send("5a010100000000")
            send("2801");send("2800");send("290100");send("5a0001"+u32(71039903));send("290400")
            move(48800175,"00000000","00080001")
            link(48800175,"000800",1)
            move(71039903,"00020000","00100001",0x4080);send("4701")
            link(14558127,"010200",2)
            move(14558127,"01020000","01100001",0x4080);send("4702")
            move(24224830,"00000000","00080101")
            link(24224830,"000801",3)
            send("530101100000");send("4703");send("4803")
            move(14558127,"01100000","01200001",64)
            send("4903");send("4c02");send("4902");send("4801")
            move(89631139,"00012600","00020008",64)
            move(38517737,"00012500","00020108",64)
            send("1f010002"+u32(89631139)+"000200"+u32(38517737)+"000201")
            send("4901");send("4a")
            move(38517737,"00020100","00040201",0x800)
            send("3e"+u32(38517737)+"00040201");send("3f")
            send("291000");send("6e0004020100000000");send("71");send("5b01b80b0000");send("72")
            tryVerify(()=>s.info.opponentLP===5000,15000)
            const view=item("historyEntries"),panel=item("duelHistory")
            tryVerify(()=>view.atYEnd && view.count>5)
            const links=panel.messages.filter(r=>r.kind==="chain")
            compare(links.length,3)
            verify(links[1].invalid)
            compare(links[2].cards[0],14558127)
            verify(!panel.messages.some(r=>r.kind==="draw" && r.side===0))
            compare(panel.messages[panel.messages.length-1].amount,-3000)
            waitForRendering(ui.contentItem)
            wait(240)
            const last=view.itemAtIndex(view.count-1)
            const card=findChild(last,"historyCard-38517737")
            verify(!!card)
            mouseMove(card,12,12)
            tryVerify(()=>client.detail.code===38517737)
            mouseClick(card)
            const detail=item("cardReferenceDialog")
            tryCompare(detail,"opened",true)
            compare(detail.targetCode,38517737)
            detail.close()
            tryCompare(detail,"visible",false)
            mouseMove(ui.contentItem,5,5)
            for(const w of [1100,2560]){
                ui.width=w;ui.height=w===1100?760:1377
                waitForRendering(ui.contentItem)
                view.showLatest()
                wait(240)
                if(captureDirectory)grabImage(ui.contentItem).save(captureDirectory+"/history-flow-"+w+".png")
            }
            mouseClick(item("duelLogButton"))
            const dialog=item("duelLogDialog")
            tryCompare(dialog,"opened",true)
            const all=findChild(dialog.contentItem,"duelLogList")
            compare(all.count,s.duelHistory.length)
            verify(all.count>view.count)
            const picker=findChild(dialog.contentItem,"logTurnPicker")
            tryCompare(picker,"count",2)
            wait(200)
            if(captureDirectory)grabImage(ui.contentItem).save(captureDirectory+"/history-full.png")
            picker.activated(1)
            tryVerify(()=>all.indexAt(1,all.contentY+1)===picker.model[1].index)
        }
    }
}
