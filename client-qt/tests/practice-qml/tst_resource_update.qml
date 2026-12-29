import QtQuick
import QtTest
import "../../qml" as App
import "../../qml/Theme.js" as Theme

Item {
    App.Main { id: ui; width: 1440; height: 940; avatarLookupEnabled: false }
    SignalSpy { id: installs; target: ui; signalName: "installResources" }
    SignalSpy { id: switches; target: client; signalName: "catalogChanged" }
    SignalSpy { id: links; target: testDriver; signalName: "externalLinkRequested" }
    QtObject {
        id: updater
        property string phase: ""
        property int build: 3
        property string notes: ""
        property string mirror: ""
        function pause() { phase = "pausing" }
        property string installedNotes: ""
        property bool fullInstaller: false
        property int updateStep: 0
        property real receivedBytes: 0
        property real totalBytes: 0
        property bool enabled: true
        property string checkResult: ""
        property int checks: 0
        function checkNow() { checks++; checkResult=""; phase="checking" }
        property int downloads: 0
        property int restarts: 0
        function dismiss() { phase = "" }
        function install() {
            downloads++
            updateStep = 0
            receivedBytes = totalBytes = 0
            phase = "installing"
        }
        function restart() { restarts++; phase = "" }
    }
    TestCase {
        name: "ResourcePrompt"
        when: windowShown
        function test_autoInstallerWhileBusy() {
            client.enableHome()
            const dialog = findChild(ui,"clientUpdateNotice")
            const initial = updater.restarts
            ui.clientUpdater=updater
            try {
                updater.phase="installing"
                updater.receivedBytes=24800000
                updater.totalBytes=40000000
                tryCompare(dialog,"opened",true)
                verify(!findChild(ui,"homeExit").enabled)
                wait(200)
                if (captureDirectory) grabImage(ui.contentItem).save(captureDirectory+"/component.png")
                updater.fullInstaller=true
                updater.receivedBytes=12000000
                updater.totalBytes=46612389
                tryCompare(dialog,"title","正在使用完整安装包更新")
                compare(findChild(dialog.contentItem,"clientUpdatePercent").text,"25%")
                wait(200)
                if (captureDirectory) grabImage(ui.contentItem).save(captureDirectory+"/automatic.png")
                verify(testDriver.startFastReplayFixture())
                updater.phase="ready"
                wait(120)
                compare(updater.restarts,initial)
                client.session.leave()
                tryCompare(updater,"restarts",initial+1)
                tryCompare(dialog,"visible",false)
            } finally {
                updater.fullInstaller=false
                updater.phase=""
                updater.restarts=initial
                updater.receivedBytes=updater.totalBytes=0
                ui.clientUpdater=null
            }
        }
        function captureCheck(name) {
            if (!captureDirectory) return
            wait(230)
            grabImage(ui.contentItem).save(captureDirectory + "/" + name + ".png")
        }
        function openUpdateCheck(replay) {
            const dialog = findChild(ui, "clientUpdateNotice")
            tryCompare(dialog, "visible", false)
            ui.requestActivate()
            tryCompare(ui, "active", true)
            if (replay) {
                mouseClick(findChild(ui, "homeReplay"))
                tryCompare(findChild(ui, "replayLibrary"), "opened", true)
                const failure = findChild(ui, "replayFailure")
                failure.show("attempt to call a nil value (method 'IsCardType')", "")
                tryCompare(failure, "opened", true)
                return findChild(failure.contentItem, "replayCheckUpdate")
            }
            const settings = findChild(ui, "appearanceDialog")
            mouseClick(findChild(ui, "homeSettings"))
            tryCompare(settings, "opened", true)
            mouseClick(findChild(settings.contentItem, "settingsTab-2"))
            const check = findChild(settings.contentItem, "settingsCheckUpdate")
            tryCompare(check, "visible", true)
            waitForRendering(ui.contentItem)
            return check
        }
        function closeUpdateCheck() {
            updater.phase = updater.checkResult = ""
            findChild(ui, "appearanceDialog").close()
            findChild(ui, "replayLibrary").close()
            ui.clientUpdater = null
            tryCompare(findChild(ui, "appearanceDialog"), "visible", false)
            tryCompare(findChild(ui, "replayLibrary"), "visible", false)
            tryCompare(findChild(ui, "clientUpdateNotice"), "visible", false)
        }
        function test_manualClientUpdate() {
            client.enableHome()
            ui.clientUpdater = updater
            const dialog = findChild(ui, "clientUpdateNotice")
            const downloads = updater.downloads, restarts = updater.restarts, checks = updater.checks
            try {
                ui.runningBuild = 19
                updater.build = 20
                updater.installedNotes = "【录像】\n• 改善录像兼容性。"
                updater.notes = "【更新】\n• 手动检查发现新版本时，直接打开更新窗口。"
                const check = openUpdateCheck(false)
                compare(check.text, "检查更新")
                captureCheck("settings-start")
                mouseClick(check)
                compare(updater.phase, "checking")
                captureCheck("settings-checking")
                verify(!check.enabled)
                updater.checkResult = "error"
                updater.phase = ""
                compare(check.text, "检查失败，重试")
                compare(check.labelInk, Qt.color(Theme.error))
                mouseClick(check)
                updater.checkResult = "current"
                updater.phase = ""
                compare(check.text, "已是最新")
                verify(!Qt.colorEqual(check.labelInk, Theme.error))
                mouseClick(check)
                updater.phase = "available"
                tryCompare(dialog, "opened", true)
                verify(!ui.appearance.settingsOpen)
                captureCheck("settings-result")
                compare(updater.downloads, downloads)
                compare(updater.restarts, restarts)
                mouseClick(findChild(dialog.contentItem, "deferClientUpdate"))
                const retry = openUpdateCheck(true)
                verify(retry.visible)
                captureCheck("replay-start")
                mouseClick(retry)
                compare(updater.phase, "checking")
                captureCheck("replay-checking")
                updater.phase = "available"
                tryCompare(dialog, "opened", true)
                verify(!findChild(ui, "replayFailure").visible && !findChild(ui, "replayLibrary").visible)
                captureCheck("replay-result")
                compare(updater.downloads, downloads)
                compare(updater.restarts, restarts)
                compare(updater.checks, checks + 4)
            } finally {
                closeUpdateCheck()
                ui.runningBuild = 0
                updater.build = 3
                updater.notes = updater.installedNotes = ""
            }
        }
        function test_backgroundClientUpdate_data() {
            return [{ tag: "automatic", replay: false }, { tag: "engine", replay: true },
                    { tag: "tab", replay: false }, { tag: "log", replay: false },
                    { tag: "reopen", replay: false }, { tag: "back", replay: true }]
        }
        function test_backgroundClientUpdate(data) {
            client.enableHome()
            ui.clientUpdater = updater
            const dialog = findChild(ui, "clientUpdateNotice")
            const settings = findChild(ui, "appearanceDialog")
            const library = findChild(ui, "replayLibrary")
            const failure = findChild(ui, "replayFailure")
            const downloads = updater.downloads
            try {
                ui.runningBuild = 19
                updater.installedNotes = "【录像】\n• 改善录像兼容性。"
                const check = openUpdateCheck(data.replay)
                if (data.tag === "automatic") {
                    mouseClick(check)
                    updater.checkResult = "current"
                    updater.phase = ""
                    compare(check.text, "已是最新")
                    updater.checkNow()
                } else if (data.tag === "engine") {
                    updater.checkNow()
                } else {
                    mouseClick(check)
                }
                compare(updater.phase, "checking")
                if (data.tag === "tab") {
                    mouseClick(findChild(settings.contentItem, "settingsTab-0"))
                    tryCompare(check, "visible", false)
                    mouseClick(findChild(settings.contentItem, "settingsTab-2"))
                } else if (data.tag === "log") {
                    mouseClick(findChild(settings.contentItem, "installedNotesButton"))
                    tryCompare(findChild(ui, "installedLog"), "opened", true)
                } else if (data.tag === "reopen") {
                    mouseClick(findChild(settings.contentItem, "settingsClose"))
                    tryCompare(settings, "visible", false)
                    openUpdateCheck(false)
                } else if (data.tag === "back") {
                    mouseClick(findChild(failure.contentItem, "replayFailureBack"))
                    tryCompare(failure, "visible", false)
                }
                updater.phase = "available"
                wait(180)
                verify(!dialog.visible)
                verify(data.replay ? library.opened : settings.opened)
                if (data.tag === "back") {
                    verify(!failure.visible)
                    return
                }
                if (data.tag === "log") {
                    const history = findChild(ui, "installedLog")
                    verify(history.opened)
                    history.close()
                    tryCompare(history, "visible", false)
                }
                const checks = updater.checks
                compare(check.text, "查看更新")
                mouseClick(check)
                tryCompare(dialog, "opened", true)
                compare(updater.checks, checks)
                compare(updater.downloads, downloads)
            } finally {
                closeUpdateCheck()
                ui.runningBuild = 0
                updater.installedNotes = ""
            }
        }
        function test_manualClientUpdateWhenSafe() {
            client.enableHome()
            ui.clientUpdater = updater
            const dialog = findChild(ui, "clientUpdateNotice")
            const deck = client.deckEditor
            const downloads = updater.downloads, restarts = updater.restarts
            verify(deck.add(89631139))
            try {
                const draft = JSON.stringify(deck.data)
                const check = openUpdateCheck(false)
                mouseClick(check)
                compare(updater.phase, "checking")
                updater.phase = "available"
                wait(180)
                verify(ui.appearance.settingsOpen && !dialog.visible && !check.enabled)
                verify(deck.hasUnsavedDraft)
                compare(JSON.stringify(deck.data), draft)
                ui.resourcePhase = "installing"
                deck.undo()
                wait(180)
                verify(ui.appearance.settingsOpen && !dialog.visible && !check.enabled)
                ui.resourcePhase = ""
                tryCompare(dialog, "opened", true)
                compare(updater.downloads, downloads)
                compare(updater.restarts, restarts)
            } finally {
                if (deck.hasUnsavedDraft) deck.undo()
                ui.resourcePhase = ""
                closeUpdateCheck()
            }
        }
        function test_updateNotes() {
            client.enableHome()
            const dialog = findChild(ui, "clientUpdateNotice")
            const list = findChild(dialog.contentItem, "updateNotesList")
            const settings = findChild(ui,"appearanceDialog")
            const history = findChild(ui, "installedLog")
            const downloads = updater.downloads
            ui.clientUpdater = updater
            ui.runningBuild = 2
            try {
                updater.installedNotes = "【已安装】\n• 修复选卡问题。"
                compare(ui.appearance.buildLabel,"Build 2")
                updater.installedNotes = "【Build 1 Fix1】\n• 修复选卡问题。"
                compare(ui.appearance.buildLabel,"Build 1 Fix1  ·  Build 2")
                ui.appearance.configure()
                tryCompare(settings, "opened", true)
                mouseClick(findChild(settings.contentItem, "settingsTab-2"))
                const view = findChild(settings.contentItem, "installedNotesButton")
                tryCompare(view, "visible", true)
                waitForRendering(ui.contentItem)
                mouseClick(view)
                tryCompare(history, "opened", true)
                compare(findChild(history.contentItem, "updateNotesList").notes, updater.installedNotes)
                if (captureDirectory) grabImage(ui.contentItem).save(captureDirectory+"/installed.png")
                history.close()
                settings.close()
                tryCompare(settings, "visible", false)
                updater.notes = "【对局】\n" + "• 多选选满后自动确认。\n".repeat(40).trim()
                updater.phase = "available"
                tryCompare(dialog, "opened", true)
                verify(list.visible && list.contentHeight > list.height)
                list.contentY = 100
                updater.notes = "【组卡】\n• 点击卡名检索。"
                tryCompare(list, "contentY", 0)
                tryVerify(() => list.contentHeight <= list.height)
                updater.notes = ""
                verify(!list.visible)
                mouseClick(findChild(dialog.contentItem, "deferClientUpdate"))
                tryCompare(dialog, "visible", false)
                compare(updater.downloads, downloads)
            } finally {
                history.close()
                settings.close()
                updater.phase = updater.notes = updater.installedNotes = ""
                ui.runningBuild = 0
                ui.clientUpdater = null
            }
        }
        function test_inlineDownloadSources_data() {
            return [{tag: "notes", notes: true, mirror: true},
                    {tag: "small", notes: true, mirror: false},
                    {tag: "short", notes: false, mirror: true}]
        }
        function test_inlineDownloadSources(data) {
            client.enableHome()
            const dialog = findChild(ui, "clientUpdateNotice")
            const button = name => findChild(dialog.contentItem, name)
            const list = button("updateNotesList")
            const initial = updater.downloads, restarts = updater.restarts
            const original = Qt.size(ui.width, ui.height)
            links.clear()
            ui.clientUpdater = updater
            try {
                ui.width = data.tag === "notes" ? 1440 : 1100
                ui.height = data.tag === "notes" ? 940 : 760
                updater.build = 29
                updater.notes = data.notes ? "【对局】\n" + "• 多选选满后自动确认。\n".repeat(40).trim() : ""
                updater.mirror = data.mirror ? "demo/SideraYGO" : ""
                updater.phase = "available"
                tryCompare(dialog, "opened", true)
                compare(list.visible, data.notes)
                if (data.notes) list.contentY = 100
                const manual = button("manualClientUpdate"), later = button("deferClientUpdate")
                const install = button("installClientUpdate"), github = button("githubInstaller")
                const gitee = button("giteeInstaller")
                verify(manual.visible && later.visible && install.visible)
                verify(!github.visible && !gitee.visible)
                verify(manual.x + manual.width < later.x && later.x + later.width < install.x)
                const bounds = item => item.mapToItem(ui.contentItem, 0, 0, item.width, item.height)
                const start = bounds(manual), popup = bounds(dialog.background)
                verify(popup.x >= 0 && popup.y >= 0 && popup.x + popup.width <= ui.width
                       && popup.y + popup.height <= ui.height)
                captureCheck("available-" + data.tag)
                mouseClick(manual)
                tryCompare(github, "visible", true)
                waitForRendering(ui.contentItem)
                const back = button("backToUpdate")
                verify(back.visible && !later.visible && !install.visible)
                compare(gitee.visible, data.mirror)
                compare(bounds(dialog.background), popup)
                compare(bounds(back).x, start.x)
                compare(bounds(back).y, start.y)
                compare(list.contentY, data.notes ? 100 : 0)
                verify(back.x + back.width < github.x && github.x + github.width <= github.parent.width)
                captureCheck("sources-" + data.tag)
                compare(links.count, 0)
                if (data.mirror) {
                    verify(back.x + back.width < gitee.x && gitee.x + gitee.width < github.x)
                    mouseClick(gitee)
                    compare(links.count, 1)
                    compare(links.signalArguments[0][0].toString(), "https://gitee.com/demo/SideraYGO/releases/tag/build-29")
                }
                mouseClick(github)
                compare(links.count, data.mirror ? 2 : 1)
                compare(links.signalArguments[links.count - 1][0].toString(),
                        "https://github.com/srds-labs/SideraYGO/releases/latest/download/SideraYGO-Setup.exe")
                mouseClick(back)
                waitForRendering(ui.contentItem)
                verify(install.visible && later.visible && !github.visible && !gitee.visible)
                compare(bounds(dialog.background), popup)
                compare(list.contentY, data.notes ? 100 : 0)
                compare(updater.phase, "available")
                mouseClick(later)
                tryCompare(dialog, "visible", false)
                compare(updater.downloads, initial)
                compare(updater.restarts, restarts)
            } finally {
                updater.phase = updater.notes = updater.mirror = ""
                updater.build = 3
                ui.clientUpdater = null
                ui.width = original.width
                ui.height = original.height
            }
        }
        function test_manualFallbackDuringDownload() {
            client.enableHome()
            const dialog = findChild(ui, "clientUpdateNotice")
            const button = name => findChild(dialog.contentItem, name)
            const initial = updater.downloads
            ui.clientUpdater = updater
            try {
                updater.phase = "available"
                tryCompare(dialog,"opened",true)
                mouseClick(button("installClientUpdate"))
                updater.totalBytes = 40000000
                updater.receivedBytes = 24800000
                const progress = button("clientUpdateProgress")
                progress.speed = 56000
                verify(button("clientUpdateSpeed").text.includes("56 KB/s"))
                verify(button("clientUpdateSpeed").text.includes("分钟"))
                if (captureDirectory) {
                    wait(200)
                    grabImage(ui.contentItem).save(captureDirectory+"/downloading.png")
                }
                mouseClick(button("manualClientUpdate"))
                compare(updater.phase, "pausing")
                verify(!button("githubInstaller").visible)
                verify(!button("pauseClientUpdate").visible && !button("installClientUpdate").visible)
                captureCheck("pausing")
                updater.phase = "paused"
                tryCompare(button("githubInstaller"), "visible", true)
                verify(!button("giteeInstaller").visible)
                updater.mirror = "demo/SideraYGO"
                verify(button("giteeInstaller").visible)
                compare(button("clientUpdatePercent").text, "62%")
                verify(!button("clientUpdateSpeed").visible)
                verify(!button("installClientUpdate").visible && !button("deferClientUpdate").visible)
                if (captureDirectory) {
                    wait(200)
                    grabImage(ui.contentItem).save(captureDirectory+"/manual.png")
                }
                mouseClick(button("backToUpdate"))
                compare(updater.phase, "paused")
                compare(updater.downloads, initial + 1)
                verify(!button("githubInstaller").visible && !button("giteeInstaller").visible)
                verify(button("installClientUpdate").visible && button("deferClientUpdate").visible)
                compare(button("installClientUpdate").text,"继续下载")
                compare(button("clientUpdatePercent").text, "62%")
                captureCheck("returned-paused")
                mouseClick(button("installClientUpdate"))
                compare(updater.phase, "installing")
                compare(updater.downloads, initial+2)
                mouseClick(button("pauseClientUpdate"))
                compare(updater.phase, "pausing")
                updater.phase = "paused"
                verify(!button("githubInstaller").visible)
                mouseClick(button("installClientUpdate"))
                compare(updater.downloads, initial+3)
                mouseClick(button("manualClientUpdate"))
                compare(updater.phase, "pausing")
                updater.phase = "failed"
                verify(!button("githubInstaller").visible && button("installClientUpdate").visible)
                compare(button("installClientUpdate").text, "重试")
                mouseClick(button("installClientUpdate"))
                compare(updater.phase, "installing")
                compare(updater.downloads, initial+4)
                updater.updateStep = 1
                verify(!button("manualClientUpdate").visible)
                updater.phase = "failed"
                mouseClick(button("manualClientUpdate"))
                verify(button("githubInstaller").visible)
                verify(!button("installClientUpdate").visible && !button("deferClientUpdate").visible)
                mouseClick(button("backToUpdate"))
                compare(button("installClientUpdate").text, "重试")
                mouseClick(button("deferClientUpdate"))
                tryCompare(dialog, "visible", false)
                compare(updater.downloads, initial+4)
            } finally {
                updater.mirror = updater.phase = ""
                updater.updateStep = updater.receivedBytes = updater.totalBytes = 0
                updater.downloads = initial
                ui.clientUpdater = null
            }
        }
        function test_clientUpdateWithConsent() {
            client.enableHome()
            ui.clientUpdater = updater
            const dialog = findChild(ui,"clientUpdateNotice")
            const confirm = findChild(dialog.contentItem,"installClientUpdate")
            const later = findChild(dialog.contentItem,"deferClientUpdate")
            const resources = findChild(ui,"resourceNotice")
            const editor = findChild(ui,"deckEditorDialog")
            try {
                updater.phase = "checking"
                verify(!dialog.visible)
                editor.open()
                updater.phase = "available"
                ui.resourcePhase = "available"
                verify(!dialog.visible)
                editor.close()
                tryCompare(dialog,"opened",true)
                verify(!resources.visible)
                if (captureDirectory) grabImage(ui.contentItem).save(captureDirectory+"/client-update.png")
                mouseClick(later)
                compare(updater.downloads,0)
                tryCompare(resources,"opened",true)
                ui.resourcePhase = ""
                tryCompare(resources,"visible",false)
                updater.phase = "available"
                tryCompare(dialog,"opened",true)
                mouseClick(confirm)
                compare(updater.downloads,1)
                verify(!confirm.visible && !later.visible)
                const progress = findChild(dialog.contentItem,"clientUpdateProgress")
                const percent = findChild(dialog.contentItem,"clientUpdatePercent")
                const status = findChild(dialog.contentItem,"clientUpdateStatus")
                verify(progress.visible && !percent.visible)
                updater.totalBytes = 40000000
                updater.receivedBytes = 24800000
                compare(percent.text,"62%")
                compare(status.text,"24.8 / 40.0 MB")
                verify(percent.visible)
                for (let step = 1; step <= 3; ++step) {
                    updater.updateStep = step
                    compare(progress.step,step)
                    verify(!percent.visible)
                    verify(status.text.includes(["","校验","启动","应用"][step]))
                }
                updater.phase = "failed"
                verify(!progress.visible)
                compare(confirm.text,"重试")
                compare(updater.restarts,0)
                mouseClick(confirm)
                compare(updater.downloads,2)
                compare(progress.step,0)
                verify(!percent.visible)
                verify(testDriver.startFastReplayFixture())
                updater.phase = "ready"
                wait(150)
                compare(updater.restarts,0)
                client.session.leave()
                tryCompare(updater,"restarts",1)
                tryCompare(dialog,"visible",false)
            } finally {
                ui.resourcePhase = ""
                ui.clientUpdater = null
            }
        }
        function test_engineSwitchAfterReplay() {
            client.enableHome()
            verify(testDriver.startFastReplayFixture())
            const initial=testDriver.enginePath()
            const updated=testDriver.stageEngineUpdate()
            verify(updated && updated!==initial)
            tryCompare(client.engine,"engineUpdateReady",true)
            const dialog=findChild(ui,"resourceNotice")
            verify(!dialog.visible)
            verify(!client.engine.applyEngineUpdate())
            compare(testDriver.enginePath(),initial)
            client.session.leave()
            tryCompare(dialog,"opened",true)
            const install=findChild(dialog.contentItem,"installResourceUpdate")
            compare(install.text,"立即生效")
            if(captureDirectory) grabImage(ui.contentItem).save(captureDirectory+"/engine-ready.png")
            ui.resourceItems=["正式版卡库  1.036.2"]
            ui.resourcePhase="available"
            tryCompare(install,"text","下载并安装")
            wait(120)
            if(captureDirectory) grabImage(ui.contentItem).save(captureDirectory+"/engine-and-resources.png")
            ui.resourcePhase=""
            tryCompare(install,"text","立即生效")
            compare(testDriver.enginePath(),initial)
            mouseClick(install)
            tryCompare(client.engine,"engineUpdateReady",false)
            tryCompare(dialog,"visible",false)
            compare(testDriver.enginePath(),updated)
            compare(installs.count,0)
        }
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
