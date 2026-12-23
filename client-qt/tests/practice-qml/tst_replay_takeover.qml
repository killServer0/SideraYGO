import QtQuick
import QtTest
import "../../qml" as App

Item {
    App.Main { id: ui; width: 1440; height: 940; avatarLookupEnabled: false }
    TestCase {
        name: "ReplayTakeover"; when: windowShown
        function item(name) { const value=findChild(ui.contentItem,name) || findChild(ui,name); verify(value!==null,name); return value }
        function test_switchViewAndReturnToReplay() {
            if(!testDriver.practiceDataRoot()){skip("需要本地引擎资源");return}
            verify(client.loadData("file:///"+testDriver.practiceDataRoot().replace(/\\/g,"/")))
            client.enableHome()
            verify(client.engine.openReplay(testDriver.takeoverReplayFixture()))
            tryVerify(()=>!client.engine.busy && client.session.replayMode,15000)
            client.session.seekReplay(1)
            tryVerify(()=>!item("homeTransition").moving)
            const tray=item("pileTray")
            for(const player of [0,1]) {
                waitForRendering(ui.contentItem)
                mouseClick(item("pile-"+player+"-64"))
                tryVerify(()=>tray.visible && tray.extra)
                compare(tray.player,player)
                compare(tray.cards.length,1)
                verify(tray.cards[0].faceDown)
                compare(tray.cards[0].code,23995346)
                tray.close()
            }
            client.session.swapReplayView();client.session.replaySpeed=2
            const start=item("replayTakeover")
            tryVerify(()=>start.visible && start.enabled,5000)
            if(captureDirectory)grabImage(ui.contentItem).save(captureDirectory+"/takeover-entry.png")
            mouseClick(start)
            tryVerify(()=>client.session.takeoverMode && !client.engine.busy,15000)
            tryVerify(()=>item("practiceControls").visible)
            compare(client.session.info.ownName,"后攻玩家")
            compare(item("playerName-0").text,"后攻玩家")
            compare(item("playerName-1").text,"先攻玩家")
            compare(client.session.request.actingPlayer,1)
            compare(item("takeoverPlayer").text,"当前操作：上方玩家")
            verify(!item("practiceEditOpening").visible)
            verify(!item("practiceRestart").visible)
            verify(item("practiceSaveReplay").enabled)
            const interaction=item("duelInteraction")
            compare(interaction.pileCards(1,64).length,1)
            interaction.browseZone(1,64)
            tryVerify(()=>tray.visible)
            compare(tray.cards.length,1);verify(tray.extra)
            tray.close()
            if(captureDirectory)grabImage(ui.contentItem).save(captureDirectory+"/takeover-fixed-view.png")
            // 实际点击上方手牌，验证固定视角没有挡住对方的操作菜单。
            compare(client.session.request.message,11)
            const upper=item("opponentHandRow")
            const center=upper.pointFor(0,ui.contentItem).center
            mouseClick(ui.contentItem,center.x,center.y)
            tryVerify(()=>interaction.menu.visible)
            const summon=interaction.menuOptions.find(o=>o.action==="通常召唤")
            verify(summon!==undefined)
            mouseClick(findChild(interaction.menu.contentItem,"cardAction-"+summon.index))
            tryVerify(()=>!client.engine.busy && client.session.request.message===18,15000)
            const pendingSerial=client.session.request.serial
            const swap=item("takeoverSwap")
            tryVerify(()=>swap.visible && swap.enabled)
            mouseClick(swap)
            compare(client.session.request.serial,pendingSerial)
            compare(client.session.request.actingPlayer,0)
            compare(client.session.info.ownName,"先攻玩家")
            compare(item("takeoverPlayer").text,"当前操作：下方玩家")
            if(captureDirectory)grabImage(ui.contentItem).save(captureDirectory+"/takeover-switched.png")
            verify(client.session.answer(client.session.request.serial,[0]))
            tryVerify(()=>!client.engine.busy && client.scene.ownMonsters.some(c=>!c.empty),15000)
            tryVerify(()=>item("homeUndo").enabled)
            mouseClick(item("homeUndo"))
            tryVerify(()=>!client.engine.busy && client.scene.ownMonsters.every(c=>c.empty),15000)
            compare(client.session.info.ownName,"先攻玩家")
            const retry=item("practiceRetry")
            tryVerify(()=>retry.enabled)
            mouseClick(retry)
            tryVerify(()=>!client.engine.busy,15000)
            compare(client.session.info.ownName,"先攻玩家")
            verify(!client.engine.canUndo)
            mouseClick(item("homeRestart"))
            tryVerify(()=>client.session.replayMode && !client.session.takeoverMode)
            verify(client.session.active)
            compare(client.session.replayPosition,1)
            compare(client.session.info.firstPlayer,1)
            compare(client.session.replaySpeed,2)
            compare(client.session.info.ownName,"后攻玩家")
            verify(!client.session.replayPlaying)
            tryVerify(()=>start.visible && start.enabled)
            if(captureDirectory)grabImage(ui.contentItem).save(captureDirectory+"/takeover-return.png")
            mouseClick(start)
            tryVerify(()=>client.session.takeoverMode && !client.engine.busy,15000)
            compare(client.session.info.ownName,"后攻玩家")
        }
        function cleanup(){client.engine.stopPractice();client.session.leave()}
    }
}
