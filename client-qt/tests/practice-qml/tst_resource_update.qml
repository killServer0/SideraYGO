import QtQuick
import QtTest
import "../../qml" as App

Item {
    App.Main { id: ui; width: 1440; height: 940; avatarLookupEnabled: false }
    SignalSpy { id: installs; target: ui; signalName: "installResources" }
    SignalSpy { id: switches; target: client; signalName: "catalogChanged" }
    TestCase {
        name: "ResourcePrompt"
        when: windowShown
        function test_waitForEditorAndReplay() {
            client.enableHome()
            const editor = findChild(ui,"deckEditorDialog")
            editor.open()
            verify(testDriver.queueResourceFixture())
            switches.clear()
            ui.resourcePhase = "pending"
            wait(100)
            compare(switches.count,0)
            editor.close()
            tryCompare(ui,"resourcePhase","")
            compare(switches.count,1)
            tryCompare(findChild(ui,"resourceNotice"),"visible",false)
            verify(testDriver.startFastReplayFixture())
            verify(testDriver.queueResourceFixture())
            ui.resourcePhase = "pending"
            wait(100)
            compare(switches.count,1)
            verify(!client.applyResourceUpdate())
            client.session.leave()
            tryCompare(ui,"resourcePhase","")
            compare(switches.count,2)
            verify(!findChild(ui,"resourceNotice").visible)
        }
        function test_promptAndProgress() {
            client.enableHome()
            const dialog = findChild(ui,"resourceNotice")
            verify(dialog)
            ui.startupAnimation = true
            const movie = findChild(ui,"startupLogo")
            const homeLogo = findChild(ui,"homeLogo")
            tryCompare(movie,"status",Image.Ready)
            ui.resourceItems = ["超先行卡包  30.10"]
            ui.resourcePhase = "available"
            tryVerify(() => movie.currentFrame > 0)
            verify(!dialog.visible)
            verify(!homeLogo.visible)
            const moving = findChild(ui,"startupWordmark")
            tryVerify(() => moving.parent.travel > 0.1)
            verify(homeLogo.parent.visible)
            verify(!homeLogo.visible && !dialog.visible)
            tryCompare(ui,"startupAnimation",false,5000)
            verify(homeLogo.visible)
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
            compare(ui.updateState,"installing")
            ui.appearance.configureResources()
            const progress=findChild(ui,"settingsResourceProgress")
            tryVerify(()=>progress.visible && progress.text.includes("46%"))
            compare(installs.count,1)
            if(captureDirectory){wait(180);grabImage(ui.contentItem).save(captureDirectory+"/resource-settings.png")}
            ui.appearance.closeSettings()
            ui.resourcePhase = "failed"
            tryCompare(dialog,"opened",true)
            mouseClick(install)
            compare(installs.count,2)
            verify(testDriver.queueResourceFixture())
            switches.clear()
            ui.resourcePhase = "pending"
            tryCompare(ui,"resourcePhase","")
            compare(switches.count,1)
            tryCompare(dialog,"visible",false)
        }
    }
}
