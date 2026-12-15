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
            const dialog = findChild(ui, "connectionDialog")
            dialog.open()
            tryCompare(dialog, "opened", true)
            const form = dialog.contentItem
            const address = findChild(form, "serverAddress")
            address.text = ""
            mouseClick(findChild(form, "joinRoomButton"))
            const warning = findChild(form, "connectionError")
            verify(warning.visible && warning.text.includes("地址"))
            dialog.close()
            tryCompare(dialog, "visible", false)
            dialog.open()
            tryCompare(dialog, "opened", true)
            verify(!warning.visible)
            compare(warning.text, "")
            if (captureDirectory) grabImage(ui.contentItem).save(captureDirectory + "/reopen.png")
        }
    }
}
