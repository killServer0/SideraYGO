import QtQuick
import QtTest
import "../../qml" as App

Item {
    App.Main { id: ui; width: 1100; height: 760; avatarLookupEnabled: false }
    // Quick Test 按传入项的宽高截取物理像素，高 DPI 下要覆盖完整窗口。
    Item {
        id: capture
        parent: ui.contentItem
        width: ui.width * ui.screen.devicePixelRatio
        height: ui.height * ui.screen.devicePixelRatio
    }
    Component {
        id: hiddenCard
        App.CardTile {
            x: 80; y: 180; z: 500; width: 177; height: 254
            cardData: ({ kind: "hidden", location: 2, relativePlayer: 1 })
        }
    }
    TestCase {
        name: "CardBackCrop"
        when: windowShown
        readonly property string local: client.assets.cover.replace("textures/cover.jpg", encodeURIComponent("卡背 #1.png"))
        readonly property var backs: ui.appearance.cardBacks
        function init() {
            client.enableHome()
            mouseClick(findChild(ui.contentItem, "homeSettings"))
            tryCompare(findChild(ui, "appearanceDialog"), "opened", true)
        }
        function cleanup() {
            backs.choices = backs.defaults
            ui.appearance.closeSettings()
            tryCompare(findChild(ui, "appearanceDialog"), "visible", false)
        }
        function checkPreview(left, right) {
            const preview = findChild(backs, "backPreview-local")
            tryCompare(preview, "status", Image.Ready)
            checkPixels(preview, left, right)
        }
        function checkPixels(item, left, right) {
            waitForRendering(item)
            const image = grabImage(capture)
            if (captureDirectory) image.save(captureDirectory + "/" + item.objectName + ".png")
            function pixel(x) {
                const p = item.mapToItem(ui.contentItem, item.width * x, item.height / 2)
                const scale = ui.screen.devicePixelRatio
                return image.pixel(Math.round(p.x * scale), Math.round(p.y * scale))
            }
            compare(pixel(0.2), left)
            compare(pixel(0.8), right)
        }
        function test_independentSides() {
            backs.choices = ["classic", "stardust", "classic", "classic"]
            mouseClick(findChild(backs, "backChoice-stardust-opponent"))
            compare(backs.choices, ["classic", "stardust", "stardust", "stardust"])
            backs.editLocal(local, 1)
            const dialog = findChild(backs, "backCropDialog")
            const apply = findChild(dialog.contentItem, "backCropApply")
            tryCompare(apply, "enabled", true)
            mouseClick(apply)
            tryCompare(dialog, "visible", false)
            const saved = backs.choices[2]
            verify(saved.startsWith(local))
            tryVerify(() => backs.sourceFor(3) === saved)
            backs.editLocal(local, 0)
            tryCompare(apply, "enabled", true)
            const area = findChild(dialog.contentItem, "backCropArea")
            mouseWheel(area, area.width / 2, area.height / 2, 0, 360)
            mouseClick(apply)
            tryCompare(dialog, "visible", false)
            const own = backs.choices[0]
            verify(own.startsWith(local) && own !== saved)
            compare(backs.choices, [own, own, saved, saved])
            ui.appearance.closeSettings()
            tryCompare(findChild(ui, "appearanceDialog"), "visible", false)
            init()
            compare(backs.choices, [own, own, saved, saved])
            mouseClick(findChild(backs, "backChoice-local-opponent"))
            tryCompare(dialog, "opened", true)
            compare(dialog.zoom, 1)
            mouseClick(findChild(dialog.contentItem, "backCropCancel"))
            tryCompare(dialog, "visible", false)
            compare(backs.choices, [own, own, saved, saved])
            backs.choose("invalid", 1)
            tryCompare(findChild(backs, "backSlot-2"), "failed", true)
            compare(backs.sourceFor(2), backs.opponentStardust)
            tryVerify(() => backs.sourceFor(0) === own)
        }
        function test_existingLocalBack() {
            backs.choose(local)
            tryVerify(() => backs.sourceFor(0) === local)
            checkPreview("#00ff00", "#070e22")
        }
        function test_adjustAndReopen() {
            backs.editLocal(local)
            const dialog = findChild(backs, "backCropDialog")
            tryCompare(dialog, "opened", true)
            const control = name => findChild(dialog.contentItem, name)
            const area = control("backCropArea")
            const apply = control("backCropApply")
            tryCompare(apply, "enabled", true)
            if (captureDirectory) grabImage(capture).save(captureDirectory + "/crop.png")
            mouseWheel(area, area.width / 2, area.height / 2, 0, 360)
            const slider = control("backCropZoom")
            verify(slider.value > 1)
            const zoom = slider.value
            mouseDrag(area, area.width * 0.1, area.height / 2, area.width * 0.8, 0)
            checkPixels(area, "#ff0000", "#00ff00")
            compare(backs.selected, "stardust")
            mouseClick(apply)
            tryCompare(dialog, "visible", false)
            const saved = backs.selected
            verify(saved.startsWith(local))
            for (let i = 0; i < 4; ++i) tryVerify(() => backs.sourceFor(i) === saved)
            checkPreview("#ff0000", "#00ff00")
            mouseClick(findChild(backs, "backChoice-local"))
            tryCompare(dialog, "opened", true)
            fuzzyCompare(slider.value, zoom, 0.001)
            checkPixels(area, "#ff0000", "#00ff00")
            mouseClick(slider, slider.width - 1, slider.height / 2)
            compare(slider.value, 4)
            mouseClick(control("backCropReset"))
            compare(slider.value, 1)
            checkPixels(area, "#00ff00", "#070e22")
            mouseClick(control("backCropCancel"))
            tryCompare(dialog, "visible", false)
            compare(backs.selected, saved)
            checkPreview("#ff0000", "#00ff00")
            ui.appearance.closeSettings()
            tryCompare(findChild(ui, "appearanceDialog"), "visible", false)
            const card = createTemporaryObject(hiddenCard, ui.contentItem)
            tryCompare(card, "artworkReady", true)
            checkPixels(card, "#ff0000", "#00ff00")
        }
        function test_badFileKeepsPreviousChoice() {
            backs.choose("classic")
            backs.editLocal(local + ".missing")
            const dialog = findChild(backs, "backCropDialog")
            tryCompare(dialog, "opened", true)
            tryVerify(() => findChild(dialog.contentItem, "backCropError").visible)
            verify(!findChild(dialog.contentItem, "backCropApply").enabled)
            backs.editLocal(local)
            tryCompare(findChild(dialog.contentItem, "backCropApply"), "enabled", true)
            mouseClick(findChild(dialog.contentItem, "backCropCancel"))
            tryCompare(dialog, "visible", false)
            compare(backs.selected, "classic")
        }
        function test_pointerZoomAndPanLimits() {
            backs.editLocal(local)
            const dialog = findChild(backs, "backCropDialog")
            tryCompare(dialog, "opened", true)
            const control = name => findChild(dialog.contentItem, name)
            const area = control("backCropArea")
            tryCompare(control("backCropApply"), "enabled", true)
            // 鼠标在绿色一侧，放到最大时应只看见绿色。
            mouseWheel(area, area.width * 0.1, area.height / 2, 0, 2400)
            compare(control("backCropZoom").value, 4)
            checkPixels(area, "#00ff00", "#00ff00")
            mouseWheel(area, area.width * 0.1, area.height / 2, 0, -2400)
            compare(control("backCropZoom").value, 1)
            for (let i = 0; i < 3; ++i)
                mouseDrag(area, 10, 10, area.width - 20, area.height - 20)
            checkPixels(area, "#ff0000", "#ff0000")
            mouseClick(control("backCropApply"))
            tryCompare(dialog, "visible", false)
            checkPreview("#ff0000", "#ff0000")
        }
    }
}
