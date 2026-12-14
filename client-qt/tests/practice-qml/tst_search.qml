import QtQuick
import QtTest
import "../../qml" as App

Item {
    App.Main { id: ui; width: 1440; height: 940; avatarLookupEnabled: false }
    TestCase {
        name: "DeckSearch"
        when: windowShown && ui.visible

        function item(name) {
            const result = findChild(ui.contentItem, name)
            verify(!!result, name)
            return result
        }
        function initTestCase() {
            if (testDriver.practiceDataRoot())
                verify(client.loadData("file:///" + testDriver.practiceDataRoot().replace(/\\/g, "/")))
        }
        function init() {
            item("deckEditorDialog").open()
            waitForRendering(ui.contentItem)
        }
        function cleanup() {
            mouseClick(item("resetDeckFilters"))
            const advanced = item("advancedDeckFilters")
            if (advanced.checked) mouseClick(advanced)
            item("deckEditorDialog").close()
            ui.width = 1440
            ui.height = 940
        }
        function choose(name) {
            const button = item(name)
            verify(button.visible && button.enabled, name)
            mouseClick(button)
            verify(button.selected, name)
        }
        function test_categoryThenSubtype() {
            const dialog = item("deckEditorDialog")
            const initial = dialog.matches.length
            verify(initial > 0)
            verify(item("deckType-0").selected)
            verify(!item("deckSubtypes").visible && !item("deckLevel-8").visible)
            if (captureDirectory) grabImage(ui.contentItem).save(captureDirectory + "/search-all.png")
            for (const [type, subtypes] of [[1, [0x10, 0x2000, 0x80]], [2, [0x80, 0x20000, 0]], [4, [0x20000, 0, 0x100000]]]) {
                choose("deckType-" + type)
                waitForRendering(ui.contentItem)
                verify(item("deckSubtypes").visible)
                compare(item("deckLevel-8").visible, type === 1)
                compare(item("advancedDeckFilters").visible, type === 1)
                verify(dialog.matches.every(card => card.type & type))
                const count = dialog.matches.length
                for (const other of [1, 2, 4]) {
                    if (other !== type)
                        verify(!findChild(dialog, "deckSubtype-" + other + "-" + (other === 1 ? 0x10 : 0)))
                }
                for (const subtype of subtypes) {
                    const button = "deckSubtype-" + type + "-" + subtype
                    choose(button)
                    if (testDriver.practiceDataRoot()) verify(dialog.matches.length > 0, button)
                    verify(dialog.matches.every(card => (card.type & type)
                        && (subtype ? (card.type & subtype) : card.type === type)))
                    mouseClick(item(button))
                    verify(!item(button).selected && item("deckType-" + type).selected)
                    compare(dialog.matches.length, count)
                }
            }
            choose("deckType-0")
            verify(!item("deckSubtypes").visible)
            compare(dialog.matches.length, initial)
        }
        function test_combineAndSwitch() {
            if (!testDriver.practiceDataRoot()) skip("需要带种族与属性的本地测试卡库")
            const dialog = item("deckEditorDialog")
            const results = item("deckSearchResults")
            for (const size of [[1100, 760], [1440, 940], [1920, 1080]]) {
                ui.width = size[0]
                ui.height = size[1]
                waitForRendering(ui.contentItem)
                choose("deckType-1")
                waitForRendering(ui.contentItem)
                choose("deckSubtype-1-8192")
                verify(dialog.matches.length > 0)
                choose("deckAttribute-16")
                choose("deckLevel-8")
                choose("deckRace-8192")
                verify(dialog.matches.length > 0)
                verify(dialog.matches.every(card => (card.type & 0x2000) && card.level === 8
                    && (card.baseRace & 8192) && (card.baseAttribute & 16)))
                waitForRendering(ui.contentItem)
                if (captureDirectory) grabImage(ui.contentItem).save(captureDirectory + "/filters-" + ui.width + ".png")

                verify(results.height >= results.cellHeight * 2, results.height + " / " + results.cellHeight)
                mouseClick(item("advancedDeckFilters"))
                tryCompare(item("attackMinFilter"), "visible", true)
                item("attackMinFilter").text = "4000"
                waitForRendering(ui.contentItem)
                verify(results.height >= results.cellHeight)
                if (captureDirectory) grabImage(ui.contentItem).save(captureDirectory + "/advanced-" + ui.width + ".png")
                item("deckSearchInput").text = "仪式"
                choose("deckType-2")
                waitForRendering(ui.contentItem)
                verify(!item("attackMinFilter").visible)
                choose("deckSubtype-2-128")
                compare(item("attackMinFilter").text, "")
                compare(item("deckSearchInput").text, "仪式")
                verify(!item("deckRace-8192").selected && !item("deckAttribute-16").selected && !item("deckLevel-8").selected)
                verify(dialog.matches.length > 0 && dialog.matches.every(card => card.type === 0x82))
                mouseClick(item("clearDeckQuery"))
                compare(item("deckSearchInput").text, "")
                waitForRendering(ui.contentItem)
                if (captureDirectory) grabImage(ui.contentItem).save(captureDirectory + "/spells-" + ui.width + ".png")
                mouseClick(item("resetDeckFilters"))
                verify(!item("deckType-2").selected)
            }
        }
    }
}
