import QtQuick
import QtTest
import "../../qml" as App

Item {
    App.Main { id: ui; width: 1440; height: 940; avatarLookupEnabled: false }
    TestCase {
        name: "DeckSearch"
        when: windowShown && ui.visible

        function item(name) {
            const result = findChild(ui.contentItem, name) || findChild(ui, name)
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
        function dragRange(first, last, field = "deckLevel") {
            const from = item(field + "-" + first), to = item(field + "-" + last)
            mousePress(from)
            mouseMove(to, to.width/2, to.height/2, 15, Qt.LeftButton)
            compare(item(field + "Summary").text, Math.min(first,last) + " – " + Math.max(first,last))
            mouseRelease(to)
        }
        function searchText(text) {
            const input = item("deckSearchInput")
            input.text = text
            input.accepted()
        }
        function test_deckSearchOrder() {
            const dialog = item("deckEditorDialog")
            for (const word of ["", "光与暗"]) {
                searchText(word)
                const codes = dialog.matches.map(card => card.code)
                compare(codes,Array.from(dialog.editor.sortedCodes(codes)))
            }
        }
        function test_referenceFromOwnEffect() {
            const code = 33599853
            if (!testDriver.practiceDataRoot() || client.cardInfo(code).kind === "unknown")
                skip("需要收录光与暗的仪式的测试卡库")
            const editor = item("deckEditorDialog")
            const body = findChild(editor, "editorEffectText")
            searchText("光与暗")
            client.inspectCode(code)
            waitForRendering(ui.contentItem)
            const index = body.getText(0,body.length).indexOf("光与暗的仪式")
            verify(index >= 0)
            const pos = body.positionToRectangle(index)
            mouseClick(body,pos.x+4,pos.y+pos.height/2)
            verify(!item("cardReferenceDialog").visible)
            compare(item("deckSearchInput").text,"")
            const ids = editor.matches.map(card => card.code)
            compare(ids,[code].concat(client.cardsMentioning(code).map(card => card.code)))
            verify(ids.includes(2372506))
            verify(!ids.includes(47297616))
            if (captureDirectory) {
                waitForRendering(ui.contentItem)
                grabImage(ui.contentItem).save(captureDirectory+"/deck-self-reference.png")
            }
            choose("deckType-1")
            verify(editor.matches.length > 0 && editor.matches.every(card => ids.includes(card.code) && (card.type & 1)))
            mouseClick(item("resetDeckFilters"))
            compare(item("deckSeriesFilter").visible,false)
            compare(editor.matches.length,200)
        }
        function test_statRangeRecovery() {
            choose("deckType-1")
            waitForRendering(ui.contentItem)
            choose("deckSubtype-1-32")
            choose("deckType-1")
            verify(item("deckSubtype-1-32").selected)
            mouseClick(item("advancedDeckFilters"))
            const min=item("attackMinFilter"), max=item("attackMaxFilter")
            min.text="3000"; max.text="1000"
            const hint=item("deckRangeError")
            tryCompare(hint,"visible",true)
            verify(hint.text.includes("ATK"))
            if(captureDirectory){wait(220);grabImage(ui.contentItem).save(captureDirectory+"/range-error.png")}
            max.text="3500"
            tryCompare(hint,"visible",false)
            min.text="?"
            tryCompare(hint,"visible",true)
            max.clear()
            tryCompare(hint,"visible",false)
        }
        function test_effectAndLevelRange() {
            if (!testDriver.practiceDataRoot()) skip("需要含多种等级与召唤方式的本地测试卡库")
            const dialog = item("deckEditorDialog")
            choose("deckType-1")
            waitForRendering(ui.contentItem)
            choose("deckSubtype-1-32")
            const excluded = 0x80 | 0x1000000 | 0x40 | 0x2000 | 0x800000 | 0x4000000
            verify(dialog.matches.length > 0 && dialog.matches.every(c => (c.type & 0x20) && !(c.type & excluded)))
            // 按等级降序后，收窄范围让两端的等级都能进入前 200 张。
            searchText("魔术师")
            for (const [first,last] of [[4,8],[8,4]]) {
                dragRange(first, last)
                verify(!item("deckLevel-3").selected && !item("deckLevel-9").selected)
                for (let i = 4; i <= 8; ++i) verify(item("deckLevel-" + i).selected)
                verify(dialog.matches.length > 0 && dialog.matches.every(c => c.level >= 4 && c.level <= 8))
                verify(dialog.matches.some(c => c.level === 4) && dialog.matches.some(c => c.level === 8))
                if (captureDirectory) {
                    waitForRendering(ui.contentItem)
                    grabImage(ui.contentItem).save(captureDirectory + "/effect-levels.png")
                }
                choose("deckLevel-6")
                verify(dialog.matches.length > 0 && dialog.matches.every(c => c.level === 6))
                mouseClick(item("deckLevel-6"))
                compare(item("deckLevelSummary").text, "")
            }
            dragRange(1,12)
            mouseClick(item("clearDeckLevel"))
            compare(item("deckLevelSummary").text, "")
            choose("deckLevel-13")
            compare(item("deckLevelSummary").text, "13")
            verify(dialog.matches.every(c => c.level === 13))
        }
        function test_scaleRange_data() {
            return [{tag:"small",w:1100,h:760}, {tag:"wide",w:2560,h:1370}]
        }
        function test_scaleRange(data) {
            if (!testDriver.practiceDataRoot()) skip("需要含灵摆卡的本地测试卡库")
            ui.width=data.w
            ui.height=data.h
            waitForRendering(ui.contentItem)
            const dialog=item("deckEditorDialog")
            choose("deckType-1")
            waitForRendering(ui.contentItem)
            const picker=item("deckRacePicker")
            verify(picker.width <= 110)
            const attribute=item("deckAttribute-16")
            const advanced=item("advancedDeckFilters")
            const bar=item("scaleFilter")
            verify(!bar.visible && !item("deckLinkPicker").visible)
            const racePos=picker.mapToItem(ui.contentItem,0,picker.height/2)
            fuzzyCompare(racePos.y,attribute.mapToItem(ui.contentItem,0,attribute.height/2).y,1)
            const results=item("deckSearchResults")
            const compactHeight=results.height
            const levelEnd=item("deckLevel-13")
            const levelEdge=levelEnd.mapToItem(ui.contentItem,levelEnd.width,0).x
            mouseClick(advanced)
            waitForRendering(bar)
            verify(bar.visible && item("deckLinkPicker").visible)
            verify(results.height < compactHeight)
            compare(picker.mapToItem(ui.contentItem,0,picker.height/2),racePos)
            const level=item("deckLevel-1")
            const zero=item("deckScale-0")
            fuzzyCompare(level.mapToItem(bar,0,0).x,zero.mapToItem(bar,0,0).x,0.1)
            const last=item("deckScale-13")
            verify(last.width >= last.contentItem.implicitWidth)
            fuzzyCompare(last.mapToItem(ui.contentItem,last.width,0).x,levelEdge,0.5)
            fuzzyCompare(levelEnd.mapToItem(ui.contentItem,levelEnd.width,0).x,levelEdge,0.5)
            const arrows=item("deckLinkPicker")
            const atk=item("attackMaxFilter"), def=item("defenseMaxFilter")
            for (const input of [atk, def]) {
                verify(input.mapToItem(arrows,input.width,0).x < 0)
                input.text="1234567"
                const space=input.width-input.leftPadding-input.rightPadding
                verify(input.contentWidth <= space, input.contentWidth + " / " + space)
                input.clear()
            }
            fuzzyCompare((atk.mapToItem(arrows,0,0).y + def.mapToItem(arrows,0,def.height).y)/2,
                         arrows.height/2,1)
            function check(low,high) {
                const inside = v => low <= v && v <= high
                verify(dialog.matches.length > 0)
                verify(dialog.matches.every(c => (c.type & 0x1000000) &&
                       (inside(c.leftScale) || inside(c.rightScale))))
                for (let n=0; n<=13; ++n) compare(item("deckScale-"+n).selected, inside(n))
            }
            for (const n of [0,8,13]) {
                choose("deckScale-"+n)
                check(n,n)
                mouseClick(advanced)
                verify(!bar.visible && advanced.filtered && picker.visible && attribute.visible)
                check(n,n)
                mouseClick(advanced)
                waitForRendering(bar)
                mouseClick(item("deckScale-"+n))
                verify(!advanced.filtered)
                compare(item("deckScaleSummary").text,"")
            }
            dragRange(0,4,"deckScale")
            check(0,4)
            dragRange(8,3,"deckScale")
            check(3,8)
            choose("deckLevel-4")
            check(3,8)
            verify(dialog.matches.every(c=>c.level===4))
            mouseClick(item("clearDeckScale"))
            compare(bar.lower,-1)
            verify(item("deckLevel-4").selected)
            choose("deckScale-8")
            choose("deckType-2")
            compare(bar.lower,-1)
            compare(bar.upper,-1)
            verify(!bar.visible)
        }
        function test_monsterMultiSelection_data() {
            return [
                {tag: "frames", prefix: "deckSubtype-1-", bits: [64,16777216,16,32,128,8192,8388608,67108864]},
                {tag: "traits", prefix: "deckSubtype-1-", bits: [4096,2097152,33554432,512,1024,2048,4194304]},
                {tag: "attributes", prefix: "deckAttribute-", bits: [16,32,1,2,4,8,64]}
            ]
        }
        function test_monsterMultiSelection(data) {
            choose("deckType-1")
            waitForRendering(ui.contentItem)
            const buttons = data.bits.map(bit => item(data.prefix + bit))
            for (const button of buttons) mouseClick(button)
            waitForRendering(ui.contentItem)
            for (const button of buttons) verify(button.selected, button.objectName)
            mouseClick(buttons[1])
            for (const button of buttons) compare(button.selected, button !== buttons[1], button.objectName)
            if (data.tag === "attributes") {
                for (const button of buttons)
                    compare(findChild(button, "attributeCheck").visible, button.selected, button.objectName)
            }
        }
        function test_anyFrameAllTraits() {
            if (!testDriver.practiceDataRoot()) skip("需要带复合类型的本地测试卡库")
            const dialog = item("deckEditorDialog")
            choose("deckType-1")
            waitForRendering(ui.contentItem)
            choose("deckSubtype-1-64")
            choose("deckSubtype-1-16777216")
            verify(dialog.matches.every(c => c.type & (0x40 | 0x1000000)))
            // 大类按卡框分组，取同时包含两种卡框的样本核对并集。
            searchText("魔术师")
            verify(dialog.matches.every(c => c.type & (0x40 | 0x1000000)))
            verify(dialog.matches.some(c => (c.type & 0x1000040) === 0x40))
            verify(dialog.matches.some(c => (c.type & 0x1000040) === 0x1000000))
            choose("deckAttribute-16")
            choose("deckAttribute-32")
            for (const name of ["deckSubtype-1-64","deckSubtype-1-16777216","deckAttribute-16","deckAttribute-32"])
                verify(item(name).selected, name)
            verify(dialog.matches.some(c => c.baseAttribute === 16))
            verify(dialog.matches.some(c => c.baseAttribute === 32))
            verify(dialog.matches.every(c => (c.type & 0x1000040) && (c.baseAttribute & 48)))
            mouseClick(item("resetDeckFilters"))
            choose("deckType-1")
            waitForRendering(ui.contentItem)
            choose("deckSubtype-1-4096")
            choose("deckSubtype-1-2097152")
            verify(item("deckSubtype-1-4096").selected)
            verify(dialog.matches.length > 0 && dialog.matches.every(c => (c.type & 0x201000) === 0x201000))
            choose("deckType-2")
            waitForRendering(ui.contentItem)
            choose("deckSubtype-2-0")
            choose("deckSubtype-2-65536")
            verify(dialog.matches.every(c => c.type === 2 || c.type === 0x10002))
            searchText("魔术师")
            verify(dialog.matches.some(c => c.type === 2) && dialog.matches.some(c => c.type === 0x10002))
            verify(dialog.matches.every(c => c.type === 2 || c.type === 0x10002))
        }
        function test_categoryThenSubtype() {
            const dialog = item("deckEditorDialog")
            const initial = dialog.matches.length
            verify(initial > 0)
            verify(item("deckType-0").selected)
            verify(!item("deckSubtypes").visible && !item("deckLevel-8").visible)
            if (captureDirectory) grabImage(ui.contentItem).save(captureDirectory + "/search-all.png")
            for (const [type, subtypes] of [[1, [0x10, 0x2000, 0x80]],
                                             [2, [0x10000, 0x20000, 0x40000, 0x80000, 0x80, 0]],
                                             [4, [0x100000, 0x20000, 0]]]) {
                choose("deckType-" + type)
                waitForRendering(ui.contentItem)
                verify(item("deckSubtypes").visible)
                compare(item("deckLevel-8").visible, type === 1)
                verify(item("advancedDeckFilters").visible) // 各大类都能按禁限筛选
                verify(!item("deckScale-8").visible && !item("deckLinkPicker").visible)
                verify(dialog.matches.every(card => card.type & type))
                const count = dialog.matches.length
                for (const other of [1, 2, 4]) {
                    if (other !== type)
                        verify(!findChild(dialog, "deckSubtype-" + other + "-" + (other === 1 ? 0x10 : 0)))
                }
                for (const subtype of subtypes) {
                    const button = "deckSubtype-" + type + "-" + subtype
                    const badge = findChild(item(button), "spellTrapBadge")
                    compare(badge.visible, type !== 1 && subtype !== 0, button)
                    choose(button)
                    if (captureDirectory && type !== 1 && subtype === subtypes[0]) {
                        waitForRendering(ui.contentItem)
                        let saved = false
                        verify(item("deckSubtypes").grabToImage(image => {
                            saved = image.saveToFile(captureDirectory + "/subtypes-" + type + ".png")
                        }))
                        tryVerify(() => saved)
                    }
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
                dragRange(7,8)
                verify(item("deckLevel-7").selected && item("deckLevel-8").selected)
                choose("deckLevel-8")
                verify(!item("deckLevel-7").selected)
                const picker = item("deckRacePicker")
                verify(!picker.selected)
                mouseClick(picker)
                const popup = item("deckRacePopup")
                tryCompare(popup,"opened",true)
                waitForRendering(ui.contentItem)
                const dragon = findChild(popup.contentItem, "deckRace-8192")
                verify(dragon && dragon.visible)
                const corner = popup.background.mapToItem(ui.contentItem, popup.width, popup.height)
                verify(corner.x <= ui.width && corner.y <= ui.height)
                if (captureDirectory) grabImage(ui.contentItem).save(captureDirectory + "/races-" + ui.width + ".png")
                mouseClick(dragon)
                verify(popup.opened && dragon.selected)
                const warrior = findChild(popup.contentItem,"deckRace-1")
                mouseClick(warrior)
                verify(warrior.selected && dragon.selected)
                verify(dialog.matches.some(c => c.baseRace === 1) && dialog.matches.some(c => c.baseRace === 8192))
                mouseClick(warrior)
                verify(!warrior.selected && dragon.selected)
                mouseClick(findChild(popup.contentItem,"finishDeckRaces"))
                tryCompare(popup,"opened",false)
                verify(picker.selected)
                verify(dialog.matches.length > 0)
                verify(dialog.matches.every(card => (card.type & 0x2000) && card.level === 8
                    && (card.baseRace & 8192) && (card.baseAttribute & 16)))
                waitForRendering(ui.contentItem)
                if (captureDirectory) grabImage(ui.contentItem).save(captureDirectory + "/filters-" + ui.width + ".png")

                verify(results.height >= results.cellHeight * 2, results.height + " / " + results.cellHeight)
                mouseClick(item("clearDeckRace"))
                verify(!picker.selected && item("deckLevel-8").selected && item("deckAttribute-16").selected)
                mouseClick(picker)
                tryCompare(popup,"opened",true)
                waitForRendering(ui.contentItem)
                mouseClick(dragon)
                verify(popup.opened && dragon.selected)
                mouseClick(findChild(popup.contentItem,"finishDeckRaces"))
                tryCompare(popup,"opened",false)
                verify(picker.selected)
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
                verify(item("deckLimitFilter-0").visible)
                mouseClick(item("advancedDeckFilters"))
                choose("deckSubtype-2-128")
                compare(item("attackMinFilter").text, "")
                compare(item("deckSearchInput").text, "仪式")
                verify(!picker.selected && !item("deckAttribute-16").selected && !item("deckLevel-8").selected)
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
