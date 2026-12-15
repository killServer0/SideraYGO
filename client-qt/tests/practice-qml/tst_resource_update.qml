import QtQuick
import QtTest
import "../../qml" as App

Item {
    App.Main { id: ui; width: 1440; height: 940; avatarLookupEnabled: false }
    SignalSpy { id: installs; target: ui; signalName: "installResources" }
    TestCase {
        name: "ResourcePrompt"
        when: windowShown
        function test_promptAndProgress() {
            client.enableHome()
            const dialog = findChild(ui,"resourceNotice")
            verify(dialog)
            ui.resourceItems = ["超先行卡包  30.10"]
            ui.resourcePhase = "available"
            tryCompare(dialog,"opened",true)
            if (captureDirectory) grabImage(ui.contentItem).save(captureDirectory+"/resource-available.png")
            const later = findChild(dialog.contentItem,"dismissResourceUpdate")
            const install = findChild(dialog.contentItem,"installResourceUpdate")
            mouseClick(later)
            tryCompare(dialog,"visible",false)
            compare(installs.count,0)
            ui.resourcePhase = "available"
            tryCompare(dialog,"opened",true)
            mouseClick(install)
            compare(installs.count,1)
            ui.resourceStatus = "正在下载超先行卡包  8.7 / 19.1 MB"
            ui.resourceProgress = 0.455
            wait(200)
            if (captureDirectory) grabImage(ui.contentItem).save(captureDirectory+"/resource-progress.png")
            verify(!install.visible)
            mouseClick(later)
            tryCompare(dialog,"visible",false)
            ui.resourcePhase = "failed"
            tryCompare(dialog,"opened",true)
            mouseClick(install)
            compare(installs.count,2)
            ui.resourcePhase = "ready"
            tryCompare(later,"text","知道了")
            mouseClick(later)
            tryCompare(dialog,"visible",false)
        }
    }
}
