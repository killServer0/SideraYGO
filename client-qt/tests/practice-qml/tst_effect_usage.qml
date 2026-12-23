import QtQuick
import QtTest
import "../../qml" as App

Item {
    App.Main { id: ui; width: 1680; height: 1010; avatarLookupEnabled: false }
    TestCase {
        name: "DuelEffectUsage"
        when: windowShown
        readonly property int chief: 50486289
        function item(name) {
            const x=findChild(ui.contentItem,name) || findChild(ui,name)
            verify(!!x,name)
            return x
        }
        function le(v) {
            return [0,8,16,24].map(n=>("0"+((v>>>n)&255).toString(16)).slice(-2)).join("")
        }
        function send(...frames) { for (const frame of frames) testDriver.sendFixtureMessage(frame) }
        function ready() {
            tryCompare(item("homeTransition"),"moving",false)
            tryCompare(item("duelAnimations"),"presentationBusy",false)
            waitForRendering(ui.contentItem)
        }
        function init() {
            if (!testDriver.practiceDataRoot()) { skip("需要本地引擎资源"); return }
            verify(client.loadData("file:///"+testDriver.practiceDataRoot().replace(/\\/g,"/")))
            client.enableHome()
        }
        function cleanup() {
            item("duelLogDialog").close()
            item("cardReferenceDialog").close()
            if (client.session.practiceMode) client.engine.stopPractice()
            else client.session.leave()
        }
        function room() {
            testDriver.startSideLobby()
            tryCompare(client.session,"joined",true)
            testDriver.sideTransition(true)
            send("040005401f0000401f000028000f0028000f00","2801","290400",
                 "32"+le(chief)+"000000000004010100000000","32"+le(chief)+"000000000104030100000000")
            tryVerify(()=>ui.scene.opponentMonsters[3]?.code===chief,8000)
            ready()
        }
        function useSecond() {
            send("46"+le(chief)+"010403000104030000000001","4701","4801","4901","4a")
            tryVerify(()=>client.session.historyGroups.some(r=>r.source===chief && r.done))
            ready()
        }
        function checkMarks(numbers) {
            const panel=item("cardInformationPanel")
            tryVerify(()=>panel.visibleUsedSpans.map(s=>s.text[0]).join("")===numbers,1600,"应标记 "+numbers)
            for (const n of ["①","②"]) {
                const offset=panel.plainText.indexOf(n+"：")
                if (offset>=0) tryVerify(()=>!!findChild(panel,"usedEffect-"+offset)===numbers.includes(n))
            }
        }
        function hover(tile,code,numbers,shot="") {
            verify(!!tile && tile.visible)
            mouseMove(ui.contentItem,6,6)
            client.inspectCode(89631139)
            mouseMove(tile,tile.width/2,tile.height/2)
            tryVerify(()=>client.detail.code===code)
            waitForRendering(ui.contentItem)
            if (captureDirectory && shot) grabImage(ui.contentItem).save(captureDirectory+"/"+shot+".png")
            checkMarks(numbers)
        }
        function test_history_data() {
            return [{tag:"side",full:false},{tag:"expanded",full:true}]
        }
        function test_history(data) {
            room()
            useSecond()
            hover(item("card-"+ui.scene.opponentMonsters[3].instance),chief,"②","opp-field")
            hover(item("card-"+ui.scene.ownMonsters[1].instance),chief,"")
            let list=item("historyEntries")
            if (data.full) {
                mouseClick(item("duelLogButton"))
                const dialog=item("duelLogDialog")
                tryCompare(dialog,"opened",true)
                list=findChild(dialog.contentItem,"duelLogList")
            }
            tryVerify(()=>!!list.itemAtIndex(list.count-1))
            const row=list.itemAtIndex(list.count-1)
            compare(row.event.source,chief)
            const source=findChild(row,"historyCard-"+chief)
            hover(source,chief,"②",data.full?"expanded":"sidebar")
            compare(client.detail.effectInstance,ui.scene.opponentMonsters[3].instance)
            mouseClick(source)
            const dialog=item("cardReferenceDialog")
            tryCompare(dialog,"opened",true)
            const preview=findChild(dialog.contentItem,"referencePreview")
            tryVerify(()=>preview.visibleUsedSpans[0]?.text.startsWith("②"))
            send("2800")
            tryVerify(()=>preview.visibleUsedSpans.length===0)
        }
        function test_targetsKeepTheirOwnSide() {
            room()
            useSecond()
            // 同一环同时取双方的同名卡为对象，发动方的次数不能套在两个对象上。
            const spell=le(53129443)
            send("32"+spell+"000000000008000100000000","46"+spell+"000800000008000000000001",
                 "53020004010001040300","4701","4801","4901","4a")
            tryVerify(()=>client.session.historyGroups.some(r=>r.source===53129443 && r.done))
            ready()
            const list=item("historyEntries")
            tryVerify(()=>list.itemAtIndex(list.count-1)?.event.source===53129443)
            const row=list.itemAtIndex(list.count-1)
            const refs=row.event.branches[0].cardRefs
            compare(refs.map(r=>r.player),[0,1])
            compare(refs.map(r=>r.instance),[ui.scene.ownMonsters[1].instance,ui.scene.opponentMonsters[3].instance])
            const targets=[]
            function collect(parent) {
                for (const child of parent.children) {
                    if (child.objectName==="historyCard-"+chief && child.visible) targets.push(child)
                    collect(child)
                }
            }
            collect(row)
            compare(targets.length,2)
            hover(targets[0],chief,"")
            hover(targets[1],chief,"②")
        }
        function test_fieldAndGrave() {
            room()
            useSecond()
            const id=ui.scene.opponentMonsters[3].instance
            send("32"+le(chief)+"010403010110000101000000")
            tryVerify(()=>ui.scene.opponentGrave.length===1)
            ready()
            const pile=item("pile-1-16")
            hover(pile,chief,"②")
            mouseClick(pile)
            const tray=item("pileTray")
            tryCompare(tray,"opened",true)
            hover(findChild(tray,"card-"+id),chief,"②","tray16")
            tray.close()
            const list=item("historyEntries")
            tryVerify(()=>list.itemAtIndex(list.count-1)?.event.kind==="move")
            hover(findChild(list.itemAtIndex(list.count-1),"historyCard-"+chief),chief,"②")
            compare(client.detail.effectInstance,id)
        }
        function test_cardOperations() {
            room()
            const targets=[[37720300,"010400",603524800],[43355214,"010401",693683425],
                           [53246495,"011000",851943920],[71818935,"010402",0]]
            for (const [n,zone,desc] of targets)
                send("32"+le(n)+"00000000"+zone+"0100000000","46"+le(n)+zone+"00"+zone+le(desc)+"01",
                     "4701","4801","4901","4a")
            tryVerify(()=>ui.scene.opponentGrave.length===1)
            ready()
            for (const [n,zone] of targets) {
                const tile=zone==="011000" ? item("pile-1-16")
                    : item("card-"+ui.scene.opponentMonsters[Number(zone.slice(-1))].instance)
                hover(tile,n,"①","card"+n)
            }
        }
        function test_lockTracksUseAndReset() {
            room()
            hover(item("card-"+ui.scene.opponentMonsters[3].instance),chief,"")
            mouseClick(item("detailLock"))
            useSecond()
            mouseMove(item("card-"+ui.scene.ownMonsters[1].instance),28,30)
            tryVerify(()=>client.detail.instance===ui.scene.ownMonsters[1].instance)
            checkMarks("②")
            send("2800")
            checkMarks("")
            verify(ui.pinnedDetail)
            mouseClick(item("detailLock"))
        }
        function test_counter() {
            room()
            useSecond()
            send("16000100010001"+le(chief)+"0104030200")
            const dialog=item("responseDialog")
            tryCompare(dialog,"opened",true)
            hover(findChild(dialog.contentItem,"counterCard-0"),chief,"②","counter")
        }
        function test_otherPrint() {
            room()
            const a=le(14558127), b=le(14558128)
            send("5a0101"+a,"46"+a+"010200000102000000000001","32"+a+"010200010110000180000000",
                 "4701","4801","4901","4a","32"+b+"000000000110010101000000")
            tryVerify(()=>ui.scene.opponentGrave.length===2)
            ready()
            mouseClick(item("pile-1-16"))
            const tray=item("pileTray")
            tryCompare(tray,"opened",true)
            for (const card of ui.scene.opponentGrave)
                hover(findChild(tray,"card-"+card.instance),card.code,"①","art-"+card.code)
            tray.close()
        }
        function test_creation_data() {
            return [{tag:"search",grave:false},{tag:"recover",grave:true}]
        }
        function test_creation(data) {
            room()
            const code=57916305, card=le(code), zone=data.grave?"001000":"000800"
            send("32"+card+"00000000"+zone+"0100000000",
                 "46"+card+zone+"00"+zone+le(data.grave?code*16:0)+"01","4701","4801","4901","4a")
            tryVerify(()=>client.session.historyGroups.some(r=>r.source===code && r.done))
            ready()
            hover(data.grave?item("pile-0-16"):item("card-"+ui.scene.ownSpells[0].instance),
                  code,data.grave?"②":"①",data.grave?"creation-grave":"creation")
        }
        function test_viceMaster() {
            room()
            const code=9603252, card=le(code)
            send("32"+card+"000000000004020100000000")
            const order=[1,0,2]
            for(const [step,i] of order.entries()) {
                const desc=le(code*16+i)
                send("46"+card+"00040200000402"+desc+"01","020400"+desc,"4701","4801","4901","4a")
                tryVerify(()=>client.session.historyGroups.filter(r=>r.source===code && r.done).length===step+1)
                ready()
                hover(item("card-"+ui.scene.ownMonsters[2].instance),code,"●".repeat(step+1),"vice-"+i)
                const panel=item("cardInformationPanel")
                const options=panel.plainText.split("\n").filter(line=>line.startsWith("●"))
                compare(panel.visibleUsedSpans.map(s=>s.text).sort(),order.slice(0,step+1).map(n=>options[n]).sort())
            }
            send("2800")
            checkMarks("")
        }
        function test_terracotta_data() {
            return [{tag:"second",first:false},{tag:"both",first:true}]
        }
        function test_terracotta(data) {
            const code=70686400, card=le(code)
            if(!client.effectContext(code,0).source){skip("需要包含魔女术赤陶偶脚本的卡库");return}
            room()
            if(data.first){
                send("5a0001"+card,"46"+card+"00020000000200"+le(code*16)+"01","4701","4801",
                     "32"+card+"000200010004020101000000","4901","4a")
            } else send("32"+card+"000000000004020100000000")
            tryVerify(()=>ui.scene.ownMonsters[2]?.code===code)
            ready()
            if(data.first)hover(item("card-"+ui.scene.ownMonsters[2].instance),code,"①")
            send("46"+card+"00040200000402"+le(code*16+1)+"01","4701","4801","4901","4a")
            tryVerify(()=>client.session.historyGroups.filter(r=>r.source===code && r.done).length===(data.first?2:1))
            ready()
            hover(item("card-"+ui.scene.ownMonsters[2].instance),code,data.first?"①②":"②",data.first?"terra-both":"terra-second")
        }
        function test_continuousSpellActivation() {
            room()
            const code=897409, card=le(code)
            send("5a0001"+card,"32"+card+"000200010008020100000000",
                 "46"+card+"000802000008020000000001","4701","4801","4901","4a")
            tryVerify(()=>client.session.historyGroups.some(r=>r.source===code && r.done))
            ready()
            client.inspectCode(code)
            const spell=ui.scene.ownSpells[2]
            hover(item("card-"+spell.instance),code,"①","galaxy-first")
            send("46"+card+"000802000008020000000001","4701","4801","4901","4a")
            tryVerify(()=>client.session.historyGroups.filter(r=>r.source===code && r.done).length===2)
            ready()
            hover(item("card-"+spell.instance),code,"①②","galaxy-both")
        }
        function test_sameZoneCommand() {
            room()
            const code=62895219,card=le(code),session=client.session
            send("2800","290400","32"+card+"000000000004020100000000")
            tryVerify(()=>ui.scene.ownMonsters[2]?.code===code)
            const tile=item("card-"+ui.scene.ownMonsters[2].instance)
            // 索普拉诺的回收和融合在同一区域发动，描述号都是 0。
            function confirm(prompt,count) {
                send(prompt)
                tryVerify(()=>session.request.options?.some(o=>o.code===code))
                const request=session.request
                verify(session.answer(request.serial,[request.options.find(o=>o.code===code).index]))
                send("46"+card+"000402000004020000000001","4701","4801","4901","4a")
                tryVerify(()=>session.historyGroups.filter(r=>r.source===code && r.done).length===count)
                ready()
            }
            confirm("1000010100000000000000000000"+card+"0004020000000000",1)
            hover(tile,code,"①","soprano-chain")
            confirm("0b00000000000001"+card+"00040200000000000000",2)
            hover(tile,code,"①②","soprano-both")
        }
        function test_oldInlineLimit() {
            room()
            const code=770365,card=le(code)
            send("32"+card+"000000000004020100000000",
                 "46"+card+"00040200000402"+le(code*16)+"01","4701","4801","4901","4a")
            tryVerify(()=>client.session.historyGroups.some(r=>r.source===code && r.done))
            ready()
            hover(item("card-"+ui.scene.ownMonsters[2].instance),code,"1","legacy-inline")
            const panel=item("cardInformationPanel")
            verify(panel.visibleUsedSpans[0].start>panel.plainText.indexOf("攻击力"))
        }
        function test_distinguishLimitedDestruction() {
            // 两段都写了破坏，只有场上发动的①每回合限一次。
            room()
            const code=35699
            send("32"+le(code)+"000000000004020100000000",
                 "46"+le(code)+"00040200000402"+le(code*16)+"01","4701","4801","4901","4a")
            tryVerify(()=>client.session.historyGroups.some(r=>r.source===code && r.done))
            ready()
            hover(item("card-"+ui.scene.ownMonsters[2].instance),code,"①","limited-destroy")
        }
        function test_marshmaoSummonTrigger() {
            room()
            const cat=10966439
            send("32"+le(cat)+"000000000004020100000000",
                 "46"+le(cat)+"00040200000402"+le(cat*16+1)+"01","4701","4801","4901","4a")
            tryVerify(()=>client.session.historyGroups.some(r=>r.source===cat && r.done))
            ready()
            hover(item("card-"+ui.scene.ownMonsters[2].instance),cat,"②")
        }
        function test_marshmaoHandEffect() {
            const cat=10966439, engine=client.engine, session=client.session
            verify(engine.startCustomPractice({main:[cat].concat(Array(39).fill(89631139)),extra:[],side:[]},[cat]))
            for (const message of [11,18,19]) {
                tryVerify(()=>!engine.busy && session.request.message===message,10000)
                const r=session.request
                const choice=message===11 ? r.options.find(o=>o.code===cat && o.action==="发动效果")
                    : message===19 ? r.options[1] : r.options[0]
                verify(!!choice)
                verify(session.answer(r.serial,[choice.index]))
                tryVerify(()=>session.request.serial!==r.serial)
            }
            tryVerify(()=>!engine.busy && session.request.message===11,10000)
            ready()
            const monster=ui.scene.ownMonsters.find(o=>o?.code===cat)
            verify(!!monster)
            hover(item("card-"+monster.instance),cat,"①","marshmao")
        }
        function test_magiciansSouls() {
            const souls=97631303, spell=53129443, engine=client.engine, session=client.session
            const main=[souls,spell,46986414].concat(Array(37).fill(89631139))
            verify(engine.startCustomPractice({main,extra:[],side:[]},[souls,spell,89631139,89631139,89631139]))
            function activate(steps) {
                for (const message of steps) {
                    tryVerify(()=>!engine.busy && session.request.message===message,10000)
                    const r=session.request
                    const choice=message===11 ? r.options.find(o=>o.code===souls && o.action==="发动效果") : r.options[0]
                    verify(!!choice)
                    verify(session.answer(r.serial,[choice.index]))
                    tryVerify(()=>session.request.serial!==r.serial)
                }
                tryVerify(()=>!engine.busy && session.request.message===11,10000)
                ready()
            }
            // 两个发动都没有描述号。先送墓黑魔术师并特召自身，再送墓手卡的黑洞抽卡。
            activate([11,15,14,18,19])
            const monster=ui.scene.ownMonsters.find(o=>o?.code===souls)
            verify(!!monster)
            hover(item("card-"+monster.instance),souls,"①","souls-first")
            activate([11,15])
            hover(item("card-"+monster.instance),souls,"①②","souls-both")
        }
        function test_opening() {
            const engine=client.engine, session=client.session
            verify(engine.startCustomPractice({main:[chief,24094653].concat(Array(38).fill(89631139)),extra:[],side:[]},[chief]))
            for (const message of [11,18,19,12,15,18]) {
                tryVerify(()=>!engine.busy && session.request.message===message,10000)
                const r=session.request
                const c=message===11?r.options.find(o=>o.code===chief && o.action==="发动效果"):r.options[0]
                verify(session.answer(r.serial,[c.index]))
                tryVerify(()=>session.request.serial!==r.serial)
            }
            tryVerify(()=>!engine.busy && session.request.message===11,10000)
            ready()
            hover(item("openingPreview-0"),chief,"①②","opening")
            compare(client.detail.effectInstance,ui.scene.ownMonsters.find(o=>o?.code===chief).instance)
        }
    }
}
