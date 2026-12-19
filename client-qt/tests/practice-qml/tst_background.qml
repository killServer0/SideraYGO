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
            compare(decodeURIComponent(photo.source.toString()), decodeURIComponent(local))
            mouseClick(control("showBackground"))
            tryCompare(photo, "opacity", 0)
            compare(sky.backgroundFile, local)
            mouseClick(control("showBackground"))
            tryVerify(() => photo.opacity > 0)
            verify(sky.customBackground && !field.visible)
            verify(toggle.x + toggle.width <= control("restoreStarfield").x)
            if (captureDirectory) {
                wait(250)
                grabImage(ui.contentItem).save(captureDirectory + "/custom-background.png")
            }
            mouseClick(control("restoreStarfield"))
            verify(field.visible && sky.stars && !sky.backgroundFile)
            compare(sky.variant, 2)
            sky.chooseBackground(local + ".missing")
            tryCompare(photo, "status", Image.Error)
            verify(field.visible && !sky.customBackground)
            mouseClick(control("appearanceReset"))
            compare(sky.backgroundFile, "")
            compare(sky.variant, 0)
            verify(!control("appearanceReset").enabled)
            dialog.close()
            tryCompare(dialog, "visible", false)
        }
    }
}
