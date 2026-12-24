import QtQuick
import QtTest
import "../../qml" as App

Item {
    App.Main { id: ui; width: 1440; height: 940; avatarLookupEnabled: false }
    SignalSpy { id: available; target: client.engine; signalName: "replayAvailable" }
    SignalSpy { id: failed; target: client.engine; signalName: "replayFailed" }
    TestCase {
        name: "ReplayOpen"
        when: windowShown
        function item(name) { return findChild(ui.contentItem,name) || findChild(ui,name) }
        function initTestCase() {
            if(!testDriver.practiceDataRoot())return
            verify(client.loadData("file:///"+testDriver.practiceDataRoot().replace(/\\/g,"/")))
            client.enableHome()
            verify(testDriver.usePlayableReplayLibrary(true))
        }
        function cleanupTestCase() { testDriver.usePlayableReplayLibrary(false) }
        function test_secondClick_data() {
            return [{tag:"loading",duringExit:false},{tag:"closing",duringExit:true}]
        }
        function test_secondClick(data) {
            // Qt Test 的数据行分别执行，缺少引擎资源时每行都需单独跳过。
            if(!testDriver.practiceDataRoot()){skip("需要本地引擎资源");return}
            available.clear()
            failed.clear()
            const library=item("replayLibrary"), failure=item("replayFailure")
            const list=findChild(library.contentItem,"localReplayList")
            let clicked=false
            // 从加载成功到弹窗完全消失之间，模拟同一位置的第二次点击。
            function repeat() {
                Qt.callLater(function(){
                    if(!library.visible || !client.session.replayMode)return
                    mouseClick(list,30,35,Qt.LeftButton,Qt.NoModifier,0)
                    clicked=true
                })
            }
            try {
                tryVerify(()=>item("homeReplay").visible && !item("homeTransition").moving)
                mouseClick(item("homeReplay"))
                tryCompare(library,"opened",true)
                tryCompare(list,"count",1)
                tryVerify(()=>!!list.itemAtIndex(0))
                if(data.duringExit)library.aboutToHide.connect(repeat)
                mouseClick(list,30,35,Qt.LeftButton,Qt.NoModifier,0)
                if(!data.duringExit) {
                    verify(library.loading)
                    mouseClick(list,30,35,Qt.LeftButton,Qt.NoModifier,0)
                    clicked=true
                }
                tryCompare(client.session,"replayMode",true,15000)
                tryCompare(library,"visible",false)
                verify(clicked)
                tryVerify(()=>!item("homeTransition").moving)
                if(captureDirectory && data.duringExit)grabImage(ui.contentItem).save(captureDirectory+"/second-click.png")
                compare(available.count,1)
                compare(failed.count,0)
                verify(!failure.visible,failure.reason)
                verify(client.session.replayMode && !client.engine.busy)
                mouseClick(item("replayExit"))
                tryCompare(library,"opened",true)
                tryCompare(list,"count",1)
                verify(list.enabled && library.acceptingInput)
            } finally {
                if(data.duringExit)library.aboutToHide.disconnect(repeat)
                failure.close()
                library.restorePlayback=false
                library.close()
                tryCompare(library,"visible",false)
                client.session.leave()
                tryVerify(()=>!item("homeTransition").moving)
            }
        }
    }
}
