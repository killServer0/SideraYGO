import QtQuick
import QtTest
import "../../qml" as App

Item {
    App.Main { id: ui; width: 1920; height: 1080; avatarLookupEnabled: false }
    TestCase {
        name: "EffectJournal"
        when: windowShown
        function test_rollAndTokenResults() {
            if(!testDriver.practiceDataRoot()){skip("需要本地卡库");return}
            verify(client.loadData("file:///"+testDriver.practiceDataRoot().replace(/\\/g,"/")))
            const s=client.session
            verify(testDriver.startEffectResultFixture(),s.error)
            s.seekReplay(s.replayLength)
            const list=findChild(ui.contentItem,"historyEntries")
            tryCompare(list,"count",s.historyGroups.length)
            if(captureDirectory) {
                wait(350)
                grabImage(ui.contentItem).save(captureDirectory+"/effects.png")
            }
            for(let view=0;view<2;++view) {
                const rows=s.historyGroups
                const branches=code=>rows.find(row=>row.source===code).branches || []
                compare(branches(76630812).map(row=>row.label),["骰子 1 · 5"])
                compare(branches(40235813).map(row=>row.label),["已选择：正面","硬币 反"])
                compare(rows.filter(row=>row.kind==="roll").length,0)
                const sheep=branches(3129527)
                compare(sheep.map(row=>row.label),["特召","卡组特召"])
                compare(sheep[0].cards,[3129528,3129529,3129530])
                compare(sheep[1].cards,[77482666])
                compare(s.duelHistory.filter(row=>row.kind==="roll").map(row=>row.label),["硬币 反","骰子 1 · 5"])
                verify(s.duelHistory.some(row=>row.label==="已选择：3"))
                if(view===0)s.swapReplayView()
            }
        }
        function cleanup() { client.session.leave() }
    }
}
