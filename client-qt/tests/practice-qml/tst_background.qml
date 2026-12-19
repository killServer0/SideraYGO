import QtQuick
import QtTest
import "../../qml" as App

Item {
    App.Main { id: ui; width: 1100; height: 760; avatarLookupEnabled: false }
    TestCase {
        name: "CustomBackground"
        when: windowShown
        function test_backgroundSelection() {
            client.enableHome()
            const sky = ui.appearance
            const dialog = findChild(ui, "appearanceDialog")
            const control = name => findChild(dialog.contentItem, name)
            const field = findChild(sky, "defaultStarfield")
            const photo = findChild(sky, "customWallpaper")
            const local = client.assets.cover.replace("textures/cover.jpg", encodeURIComponent("卡背 #1.png"))
            mouseClick(findChild(ui.contentItem, "homeSettings"))
            tryCompare(dialog, "opened", true)
            verify(dialog.y >= 0 && dialog.y + dialog.height <= dialog.parent.height)
            verify(control("chooseBackground").visible && !control("restoreStarfield").visible)
            const toggle = control("showBackground")
            const slider = control("fieldTransparency")
            const reset = control("resetFieldTransparency")
            const base = findChild(ui.contentItem, "fieldBase")
            const grid = findChild(ui.contentItem, "fieldGrid")
            function checkTransparency(percent) {
                compare(sky.fieldTransparency, percent)
                compare(slider.value, percent)
                fuzzyCompare((1 - base.color.a) * (1 - grid.cellOpacity), percent / 100, 0.003)
            }
            checkTransparency(50)
            verify(!reset.enabled && !control("appearanceReset").enabled)
            mouseClick(slider, 1, slider.height / 2)
            checkTransparency(0)
            verify(reset.enabled && control("appearanceReset").enabled)
            mouseClick(slider, slider.width - 1, slider.height / 2)
            checkTransparency(100)
            mouseClick(reset)
            checkTransparency(50)
            compare(toggle.parent, control("chooseBackground").parent)
            compare(toggle.parent, control("restoreStarfield").parent)
            mouseClick(control("showBackground"))
            verify(!sky.stars)
            sky.chooseBackground(local)
            tryCompare(photo, "status", Image.Ready)
            verify(sky.stars && !field.visible && control("restoreStarfield").visible)
            compare(photo.fillMode, Image.PreserveAspectCrop)
            compare(photo.width, sky.width)
            compare(photo.height, sky.height)
            mouseClick(control("themeChoice-2"))
            mouseClick(slider, (slider.width + slider.handle.width) / 4, slider.height / 2)
            checkTransparency(25)
            compare(decodeURIComponent(photo.source.toString()), decodeURIComponent(local))
            mouseClick(control("showBackground"))
            tryCompare(photo, "opacity", 0)
            compare(sky.backgroundFile, local)
            mouseClick(control("showBackground"))
            tryVerify(() => photo.opacity > 0)
            verify(sky.customBackground && !field.visible)
            checkTransparency(25)
            mouseClick(reset)
            checkTransparency(50)
            verify(sky.customBackground && sky.variant === 2)
            verify(toggle.x + toggle.width <= control("restoreStarfield").x)
            if (captureDirectory) {
                wait(250)
                grabImage(ui.contentItem).save(captureDirectory + "/custom-background.png")
            }
            mouseClick(control("restoreStarfield"))
            verify(field.visible && sky.stars && !sky.backgroundFile)
            compare(sky.variant, 2)
            sky.chooseBackground(local + ".missing")
            mouseClick(slider, (slider.width + slider.handle.width) / 4, slider.height / 2)
            tryCompare(photo, "status", Image.Error)
            verify(field.visible && !sky.customBackground)
            mouseClick(control("appearanceReset"))
            checkTransparency(50)
            compare(sky.backgroundFile, "")
            compare(sky.variant, 0)
            verify(!control("appearanceReset").enabled)
            dialog.close()
            tryCompare(dialog, "visible", false)
        }
    }
}
