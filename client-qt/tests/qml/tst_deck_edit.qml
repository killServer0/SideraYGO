import QtQuick
import QtTest
import "../../qml" as App

Item {
    App.Main { id: ui; width: 1440; height: 940; avatarLookupEnabled: false }
    TestCase {
        name: "DeckEditing"
        when: windowShown && ui.visible
        function item(name) {
            const obj = findChild(ui.contentItem, name)
            verify(!!obj, name)
            return obj
        }
        function init() {
            client.deckEditor.clear()
            verify(client.deckEditor.add(46986414))
            item("deckEditorDialog").open()
            waitForRendering(ui.contentItem)
        }
        function cleanup() {
            item("deckEditorDialog").close()
            client.deckEditor.clear()
        }
        function test_shortcutsAndUndo() {
            const editor = client.deckEditor
            mouseClick(item("editorCardMouse-0-0"), 10, 10, Qt.LeftButton, Qt.ControlModifier)
            compare(editor.data.main.length, 3)
            mouseClick(item("undoDeckEdit"))
            compare(editor.data.main.length, 1)
            waitForRendering(ui.contentItem)
            mouseClick(item("editorCardMouse-0-0"), 10, 10, Qt.LeftButton, Qt.ShiftModifier)
            compare(editor.data.side.length, 1)
            waitForRendering(ui.contentItem)
            mouseClick(item("editorCardMouse-2-0"), 10, 10, Qt.LeftButton, Qt.ShiftModifier)
            compare(editor.data.main.length, 1)
            waitForRendering(ui.contentItem)
            mouseClick(item("editorCardMouse-0-0"), 10, 10, Qt.RightButton)
            compare(editor.data.main.length, 0)
            keyClick(Qt.Key_Z, Qt.ControlModifier)
            tryCompare(editor, "data", {main:[46986414], extra:[], side:[]})
        }
        function test_dragKeepsSectionsInPlace_data() {
            return [{tag:"fromDeck",search:false}, {tag:"fromSearch",search:true}]
        }
        function test_dragKeepsSectionsInPlace(data) {
            const main = item("editorDrop-0"), side = item("editorDrop-2")
            const from = data.search ? item("deckSearchResults").itemAtIndex(0) : item("editorCardMouse-0-0")
            verify(!!from)
            const height = main.height, y = side.mapToItem(ui.contentItem,0,0).y
            const start = from.mapToItem(ui.contentItem,from.width/2,from.height/2)
            const end = side.mapToItem(ui.contentItem,side.width/2,side.height/2)
            mousePress(from)
            try {
                for (let i=1; i<=6; ++i) {
                    mouseMove(ui.contentItem,start.x+(end.x-start.x)*i/6,start.y+(end.y-start.y)*i/6,20,Qt.LeftButton)
                    waitForRendering(ui.contentItem)
                    compare(main.height,height)
                    compare(side.mapToItem(ui.contentItem,0,0).y,y)
                }
                tryCompare(side,"containsDrag",true,1000)
                if (captureDirectory) grabImage(ui.contentItem).save(captureDirectory+"/deck-drag-"+data.tag+".png")
            } finally {
                mouseRelease(ui.contentItem,end.x,end.y)
            }
            tryVerify(() => client.deckEditor.data.side.length === 1)
            compare(client.deckEditor.data.main.length,data.search ? 1 : 0)
            mouseClick(item("undoDeckEdit"))
            compare(client.deckEditor.data,{main:[46986414],extra:[],side:[]})
        }
    }
}
