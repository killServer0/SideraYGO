import QtQuick
import QtTest
import "../../qml" as App

Item {
    App.Main { id: ui; width: 1100; height: 760; avatarLookupEnabled: false }
    TestCase {
        name: "ReplayDeck"
        when: windowShown && ui.visible
        function test_openBothPlayersAndReturn() {
            const library=findChild(ui,"replayLibrary")
            const editor=findChild(ui,"deckEditorDialog")
            const draft=client.deckEditor
            const before=JSON.stringify(draft.data)
            const file=String(draft.file)
            const count=client.deckFiles().length
            verify(draft.add(89631139))
            const modified=JSON.stringify(draft.data)
            try {
                library.open()
                tryCompare(library,"opened",true)
                const search=findChild(library.contentItem,"replayFilter")
                const list=findChild(library.contentItem,"localReplayList")
                tryCompare(list.model,"busy",false)
                search.text="Sirius"
                tryCompare(list,"count",1)
                for(const seat of [0,1]) {
                    tryVerify(()=>!!list.itemAtIndex(0))
                    const button=findChild(list.itemAtIndex(0),"replayDeck-"+seat)
                    verify(button.visible && button.enabled)
                    mouseMove(button)
                    if(captureDirectory && !seat){
                        wait(200)
                        grabImage(ui.contentItem).save(captureDirectory+"/replay-deck-link.png")
                    }
                    mouseClick(button)
                    tryCompare(editor,"opened",true)
                    verify(!library.visible && !client.engine.busy && !library.loading)
                    const copy=editor.editor
                    verify(copy!==draft && !copy.dirty && !copy.canUndo)
                    compare(String(copy.file),"")
                    verify(editor.title.includes(seat ? "Sirius" : "辰星"))
                    compare(copy.data.main.slice().sort(),seat
                        ? [23434538,23434538,23434538,23434538,83764718]
                        : [14558127,53129443,53129443,53129443,53129443,89631139])
                    compare(copy.data.extra,seat ? [] : [46986414])
                    compare(copy.data.side,[])
                    if(captureDirectory && !seat){
                        wait(200)
                        grabImage(ui.contentItem).save(captureDirectory+"/replay-deck-editor.png")
                    }
                    verify(copy.remove(0,0))
                    const back=findChild(editor,"returnToReplayLibrary")
                    mouseClick(back)
                    const confirm=findChild(editor,"discardDeckChanges")
                    tryCompare(confirm,"opened",true)
                    confirm.close()
                    tryCompare(confirm,"visible",false)
                    verify(copy.undo())
                    verify(!copy.dirty)
                    mouseClick(back)
                    tryCompare(library,"opened",true)
                    compare(editor.editor,draft)
                    compare(search.text,"Sirius")
                    compare(list.count,1)
                    compare(String(draft.file),file)
                    compare(JSON.stringify(draft.data),modified)
                    verify(draft.dirty && draft.canUndo)
                    compare(client.deckFiles().length,count)
                }
                library.close()
                tryCompare(library,"visible",false)
                compare(list.model.scanned,0)
            } finally {
                verify(draft.undo())
                compare(JSON.stringify(draft.data),before)
            }
        }
    }
}
