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
            verify(dialog.x >= 0 && dialog.x + dialog.width <= dialog.parent.width)
            verify(dialog.y >= 0 && dialog.y + dialog.height <= dialog.parent.height)
            const field = control("fieldTransparency")
            const side = control("sidebarTransparency")
            const sky = ui.appearance
            verify(sky.glass && sky.light && side.enabled && field.enabled)
            compare(control("glassSwitch"), null)
            function verifyRemoved(node) {
                for (const child of node.children) {
                    verify(child.text !== "半透明面板" && child.text !== "星光装饰")
                    verifyRemoved(child)
                }
            }
            verifyRemoved(dialog.contentItem)
            const left = findChild(item("cardInformationPanel"), "detailGlass")
            const right = item("activityGlass")
            function check(fieldPercent, sidePercent, glass = true) {
                compare(field.value, fieldPercent)
                compare(side.value, sidePercent)
                compare(sky.glass, glass)
                const through = (1 - item("fieldBase").color.a) * (1 - item("fieldGrid").cellOpacity)
                fuzzyCompare(through, fieldPercent / 100, 0.003)
                for (const pane of [left, right]) {
                    fuzzyCompare(pane.color.a, glass ? 1 - sidePercent / 100 : 1, 0.003)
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
            // 模拟沿用旧设置。仅打开、翻页或改变场地不应改写面板偏好。
            sky.glass = false
            sky.light = false
            mouseClick(control("settingsClose"))
            tryCompare(dialog, "visible", false)
            mouseClick(item("homeSettings"))
            tryCompare(dialog, "opened", true)
            mouseClick(control("settingsTab-4"))
            mouseClick(control("settingsTab-0"))
            verify(side.enabled && field.enabled && !sky.light)
            check(50, 100, false)
            mouseClick(field, 1, field.height / 2)
            check(0, 100, false)
            mouseClick(control("resetFieldTransparency"))
            check(50, 100, false)
            mouseClick(side, 1, side.height / 2)
            check(50, 0)
            verify(!sky.light)
            mouseClick(control("resetSidebarTransparency"))
            check(50, 50)
            sky.glass = false
            check(50, 50, false)
            verify(control("resetSidebarTransparency").enabled)
            mouseClick(control("resetSidebarTransparency"))
            check(50, 50)
            verify(!control("resetSidebarTransparency").enabled && !sky.light)
            mouseClick(side, (side.width + side.handle.width) / 4, side.height / 2)
            check(50, 25)
            sky.glass = false
            verify(control("appearanceReset").enabled)
            mouseClick(control("appearanceReset"))
            check(50, 50)
            verify(sky.light && !control("appearanceReset").enabled)
            dialog.close()
            tryCompare(dialog, "visible", false)
            compare(item("fieldBase").color.a, 1)
            compare(ui.appearance.fieldTransparency, 50)
        }
    }
}
