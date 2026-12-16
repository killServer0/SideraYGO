import QtQuick
import QtTest
import "../../qml" as App

Item {
    App.Main { id: ui; width: 1440; height: 940; avatarLookupEnabled: false }
    TestCase {
        name: "ConnectionFeedback"
        when: windowShown

        function init() {
            client.enableHome()
        }
        function cleanup() {
            findChild(ui, "deckEditorDialog").close()
            const dialog = findChild(ui, "connectionDialog")
            dialog.close()
            tryCompare(dialog, "visible", false)
            client.session.leave()
        }
        function test_roomDisconnectDoesNotFollowIntoEditor() {
            const editor = findChild(ui, "deckEditorDialog")
            testDriver.startSideLobby()
            tryCompare(client.session, "inLobby", true)
            testDriver.disconnectFixture()
            tryCompare(client.session, "active", false)
            editor.open()
            tryCompare(editor, "visible", true)
            if (captureDirectory) grabImage(ui.contentItem).save(captureDirectory + "/editor.png")
            verify(!client.session.error, client.session.error)
            verify(!findChild(editor, "deckEditError").visible)
            compare(findChild(ui, "duelStatusText").text, "")
        }
        function test_roomValidationStaysInRoom() {
            testDriver.startSideLobby()
            tryCompare(client.session, "inLobby", true)
            testDriver.roomPacket(0x02, "0200000001000000")
            const warning = findChild(ui, "roomError")
            tryCompare(warning, "visible", true)
            compare(warning.text, "请检查卡组是否符合房间规则。")
            const editor = findChild(ui, "deckEditorDialog")
            editor.open()
            verify(!findChild(editor, "deckEditError").visible)
            testDriver.disconnectFixture()
            tryCompare(client.session, "active", false)
            compare(client.session.error, "")
        }
        function test_joinFeedbackOnlyForCurrentAttempt() {
            ui.requestActivate()
            tryCompare(ui,"active",true)
            const dialog = findChild(ui, "connectionDialog")
            dialog.open()
            tryCompare(dialog, "opened", true)
            const form = dialog.contentItem
            const address = findChild(form, "serverAddress")
            address.text = ""
            mouseClick(findChild(form, "joinRoomButton"))
            const warning = findChild(form, "connectionError")
            verify(warning.visible && warning.text.includes("地址"))
            tryCompare(address,"activeFocus",true)
            keyClick(Qt.Key_A)
            tryCompare(warning,"visible",false)
            address.clear()
            mouseClick(findChild(form,"joinRoomButton"))
            verify(warning.visible)
            dialog.close()
            tryCompare(dialog, "visible", false)
            dialog.open()
            tryCompare(dialog, "opened", true)
            verify(!warning.visible)
            compare(warning.text, "")
            if (captureDirectory) grabImage(ui.contentItem).save(captureDirectory + "/reopen.png")
        }
        function test_roomDraftsStayWithLocation() {
            const dialog=findChild(ui,"connectionDialog")
            dialog.open();tryCompare(dialog,"opened",true)
            const field=name=>findChild(dialog.contentItem,name)
            const tabs=field("roomTabs"), location=field("roomLocation")
            const port=field("roomPort"), param=field("roomParameter")
            try {
                port.text="9876";param.text="入房参数"
                tabs.currentIndex=1
                compare(port.text,"7911")
                compare(param.text,"")
                port.text="7912";param.text="本机测试"
                location.currentIndex=1
                compare(port.text,"9876")
                compare(param.text,"")
                param.text="远程测试"
                tabs.currentIndex=0
                compare(param.text,"入房参数")
                tabs.currentIndex=1
                compare(param.text,"远程测试")
                location.currentIndex=0
                compare(port.text,"7912")
                compare(param.text,"本机测试")
            } finally {
                location.currentIndex=0;tabs.currentIndex=0
            }
        }
    }
}
