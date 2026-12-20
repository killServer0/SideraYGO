import QtQuick
import QtTest
import "../../qml" as App

Item {
    App.Main { id: ui; width: 1100; height: 760; avatarLookupEnabled: false }
    TestCase {
        name: "DuelTransparency"
        when: windowShown
        function test_independentSliders() {
            client.enableHome()
            const item = name => findChild(ui.contentItem, name)
            const dialog = findChild(ui, "appearanceDialog")
            const control = name => findChild(dialog.contentItem, name)
            compare(item("fieldBase").color.a, 1)
            mouseClick(item("homeSettings"))
            tryCompare(dialog, "opened", true)
            verify(dialog.y >= 0 && dialog.y + dialog.height <= dialog.parent.height)
            const field = control("fieldTransparency")
            const side = control("sidebarTransparency")
            const glass = control("glassSwitch")
            const left = findChild(item("cardInformationPanel"), "detailGlass")
            const right = item("activityGlass")
            function check(fieldPercent, sidePercent) {
                compare(field.value, fieldPercent)
                compare(side.value, sidePercent)
                const through = (1 - item("fieldBase").color.a) * (1 - item("fieldGrid").cellOpacity)
                fuzzyCompare(through, fieldPercent / 100, 0.003)
                for (const pane of [left, right]) {
                    fuzzyCompare(pane.color.a, glass.checked ? 1 - sidePercent / 100 : 1, 0.003)
                    compare(pane.opacity, 1)
                }
            }
            check(50, 50)
            mouseClick(control("settingsTab-1"))
            compare(item("fieldBase").color.a, 1)
            mouseClick(control("settingsTab-0"))
            check(50, 50)
            verify(!control("resetFieldTransparency").enabled && !control("resetSidebarTransparency").enabled)
            if (captureDirectory) grabImage(ui.contentItem).save(captureDirectory + "/transparency.png")
            mouseClick(side, side.width - 1, side.height / 2)
            check(50, 100)
            mouseClick(field, 1, field.height / 2)
            check(0, 100)
            mouseClick(control("resetFieldTransparency"))
            check(50, 100)
            mouseClick(glass)
            verify(!side.enabled && field.enabled)
            check(50, 100)
            mouseClick(glass)
            check(50, 100)
            mouseClick(side, 1, side.height / 2)
            check(50, 0)
            mouseClick(control("resetSidebarTransparency"))
            check(50, 50)
            mouseClick(side, (side.width + side.handle.width) / 4, side.height / 2)
            check(50, 25)
            verify(control("appearanceReset").enabled)
            mouseClick(control("appearanceReset"))
            check(50, 50)
            dialog.close()
            tryCompare(dialog, "visible", false)
            compare(item("fieldBase").color.a, 1)
            compare(ui.appearance.fieldTransparency, 50)
        }
    }
}
