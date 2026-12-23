import QtQuick
import QtTest
import "../../qml" as App

Item {
    App.Main { id: ui; width: 1100; height: 760; avatarLookupEnabled: false }
    TestCase {
        name: "SoundSettings"
        when: windowShown
        function test_soundVolume(){
            client.enableHome()
            const settings=findChild(ui,"appearanceDialog"), previous=client.audio.soundVolume
            const openSettings=()=>{
                mouseClick(findChild(ui,"homeSettings"))
                tryCompare(settings,"opened",true)
            }
            try {
                openSettings()
                const tabs=[0,5,6,4,3,1,2].map(i=>findChild(settings.contentItem,"settingsTab-"+i))
                compare(tabs.map(tab=>tab.text),["外观","显示","音效","辅助功能","卡片显示","数据与资源","关于"])
                for(let i=1;i<tabs.length;++i) verify(tabs[i-1].x+tabs[i-1].width<=tabs[i].x)
                mouseClick(tabs[2])
                const volume=findChild(settings.contentItem,"soundVolume")
                tryVerify(()=>volume.visible && volume.width>300)
                waitForRendering(ui.contentItem)
                mouseClick(volume,1,volume.height/2)
                compare(client.audio.soundVolume,0)
                mouseClick(volume,volume.width-1,volume.height/2)
                compare(client.audio.soundVolume,100)
                mouseDrag(volume,volume.width-8,volume.height/2,8-volume.width/2,0)
                verify(Math.abs(client.audio.soundVolume-50)<=1)
                const chosen=client.audio.soundVolume
                mouseClick(tabs[0])
                tryVerify(()=>!volume.visible)
                mouseClick(tabs[2])
                tryCompare(volume,"value",chosen)
                settings.close()
                tryCompare(settings,"visible",false)
                openSettings()
                mouseClick(tabs[2])
                tryCompare(volume,"value",chosen)
            } finally {
                client.audio.soundVolume=previous
                settings.close()
                tryCompare(settings,"visible",false)
            }
        }
    }
}
