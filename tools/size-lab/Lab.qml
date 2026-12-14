import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtCore
import "../../client-qt/qml" as App

QtObject {
    id: root
    readonly property bool checking: labChecking
    readonly property string output: labOutput
    property SampleClient fixture: SampleClient {
        id: client
        homeMode: screenMode===1
    }
    property Settings storage: Settings {
        location: Qt.resolvedUrl("file:///"+root.output+(root.checking?"/check.ini":"/presets.ini"))
        property string plans: "{}"
    }
    property App.Main preview: App.Main {
        id: lab
        title: "Sidera · 界面尺寸预览"
        avatarLookupEnabled: false
        exitApproved: true
        width: root.checking?1920:1440
        height: root.checking?1080:940
        // 工具可以比客户端更矮，标出最小窗口超出可用区域的部分。
        minimumHeight: 620
        property var parts: ({})
        property bool ready: false
        property int mode: 2
        property int frame: 0
        property bool fit: true
        property bool controls: true
        property bool onLeft: false
        property var custom: ({})
        property string notice: ""
        readonly property var frames: [
            [width,height,"当前窗口"],[2560,1440,"4K · 150%"],[1920,1080,"1080p · 100%"],
            [1536,864,"1080p · 125%"],[1280,720,"1080p · 150%"],[2048,1152,"1440p · 125%"],
            [3440,1440,"21∶9 超宽"],[1440,940,"默认窗口"],[1100,760,"最小窗口"]]
        readonly property real vw: frames[frame][0]
        readonly property real availableHeight: frames[frame][1]
        readonly property real vh: Math.max(760,availableHeight)
        readonly property real zoom: fit ? Math.min(1,width/vw,height/vh) : 1
        readonly property real proportional: Math.min(vw/1280,vh/940)*relative("all")
        readonly property real factor: mode===0 ? 1 : Math.min(vw/1100,vh/760,
            Math.max(mode===2 && custom.floor ? 0.85 : 0,proportional))
        readonly property var groups: [
            ["all","全局尺寸",60,120],["sidebar","两侧栏与小卡",80,120],["bottom","连锁底栏",75,120],
            ["hud","玩家面板",65,120],["chat","聊天区内容",60,125],["effect","左栏卡文",60,130],
            ["cue","中央询问",60,135],["clock","阶段和时点",60,130],["buttons","右下操作键",65,125],
            ["home","首页入口",65,120],["editor","组卡界面",70,120],["replay","录像操作区",75,115]]
        function relevant(key) {
            if(key==="all")return true
            if(client.screenMode===3)return key==="editor"
            if(client.screenMode===1)return key==="home" || key==="hud"
            if(key==="replay")return client.screenMode===2
            if(["clock","cue","buttons"].includes(key))return client.screenMode===0
            return key!=="home" && key!=="editor"
        }
        function setFloor(enabled) {
            custom=Object.assign({},custom,{floor:enabled})
            mode=2
        }
        function value(key) {return custom[key] ?? 100}
        function relative(key) {return mode===2 ? value(key)/100 : mode===0 && key==="chat" ? 0.75 : 1}
        function adjust(group,v) {
            const next=Object.assign({},custom)
            next[group[0]]=Math.max(group[2],Math.min(group[3],Math.round(v)))
            custom=next
            mode=2
        }
        function tell(s) {notice=s;clearNotice.restart()}
        Timer {id:clearNotice;interval:2600;onTriggered:lab.notice=""}
        function slotData() {
            try { return JSON.parse(root.storage.plans) || {} } catch(e) {return {}}
        }
        function save(slot) {
            const all=slotData()
            all[slot]=custom
            root.storage.plans=JSON.stringify(all)
            root.storage.sync()
            tell("已保存方案 "+slot)
        }
        function load(slot) {
            const values=slotData()[slot]
            if(!values){tell("方案 "+slot+" 还没有保存");return}
            custom=values
            mode=2
            tell("已载入方案 "+slot)
        }
        function copyPlan() {
            clipboard.text="Sidera 尺寸预览  "+vw+"×"+availableHeight+"\n"+groups.map(g=>g[1]+" "+value(g[0])+"%").join("\n")+"\n小窗下限 "+(custom.floor?"85%":"关闭")
            clipboard.selectAll()
            clipboard.copy()
            tell("已复制自调参数，可以直接粘贴到对话")
        }
        TextEdit {id:clipboard;visible:false}
        function find(parent,name) {
            if(parent.objectName===name)return parent
            for(let child of parent.children) {
                const result=find(child,name)
                if(result)return result
            }
            return null
        }
        // 使用正式界面的对象名，缺少目标时显式提示，避免在另一套布局上误调。
        function attach() {
            const p={}
            for(let name of ["workspace","duelStage","cardInformationPanel","cardEffectText","chatPanel",
                    "bottomReserve","fieldStatusPanel","timingCue","timingClock","handTimingControls",
                    "practicePreparation","deckEditorDialog","opponentHandRow","timingPhase","timingEvent",
                    "ownHandRow","replayPlay","opponentExtraPanel","opponentGravePanel","opponentBanishedPanel","ownGravePanel","ownBanishedPanel"]) {
                p[name]=find(contentItem,name)
                if(!p[name]){fail("缺少组件 "+name);return}
            }
            parts=p
            const ws=p.workspace
            ws.parent=viewport
            ws.scale=Qt.binding(()=>lab.factor*lab.zoom)
            ws.width=Qt.binding(()=>lab.vw/lab.factor)
            ws.height=Qt.binding(()=>lab.vh/lab.factor)
            function fixedHeight(item,fn) {
                item.Layout.minimumHeight=Qt.binding(fn)
                item.Layout.preferredHeight=Qt.binding(fn)
                item.Layout.maximumHeight=Qt.binding(fn)
            }
            fixedHeight(p.bottomReserve,()=>Math.round(lab.reserveHeight*lab.relative("bottom")))
            for(let side of [p.chatPanel.parent,p.cardInformationPanel.parent]) {
                const sideWidth=()=>Math.round(lab.sidePanelWidth*lab.relative("sidebar"))
                side.Layout.minimumWidth=Qt.binding(sideWidth)
                side.Layout.maximumWidth=Qt.binding(sideWidth)
                side.Layout.preferredWidth=Qt.binding(sideWidth)
            }
            for(let zone of [p.opponentExtraPanel,p.opponentGravePanel,p.opponentBanishedPanel,p.ownGravePanel,p.ownBanishedPanel]) {
                zone.cardHeight=Qt.binding(()=>lab.sideCardHeight*lab.relative("sidebar"))
            }
            const status=p.fieldStatusPanel,stage=p.duelStage
            status.targetPlayerHeight=Qt.binding(()=>lab.relative("hud")*(lab.preparingPractice?
                stage.opponentHandSize*stage.playScale:p.opponentHandRow.heightFor(p.opponentHandRow.cards.length)))
            const chat=p.chatPanel.children[0]
            // 内部按逆比例分配可用宽高，保留外框和换行边界。
            chat.scale=Qt.binding(()=>lab.relative("chat"))
            chat.anchors.leftMargin=Qt.binding(()=>9+(p.chatPanel.width-18)*(1-1/chat.scale)/2)
            chat.anchors.rightMargin=Qt.binding(()=>chat.anchors.leftMargin)
            chat.anchors.topMargin=Qt.binding(()=>9+(p.chatPanel.height-18)*(1-1/chat.scale)/2)
            chat.anchors.bottomMargin=Qt.binding(()=>chat.anchors.topMargin)
            p.cardEffectText.font.pixelSize=Qt.binding(()=>Math.round(18*lab.relative("effect")))
            for (const [obj,key,origin] of [[p.timingClock,"clock",Item.BottomLeft],[p.timingCue,"cue",Item.Center],
                    [p.handTimingControls,"buttons",Item.BottomRight],[p.practicePreparation,"home",Item.Bottom]]) {
                obj.transformOrigin=origin
                obj.scale=Qt.binding(()=>lab.relative(key))
            }
            const editor=p.deckEditorDialog
            editor.scale=Qt.binding(()=>Math.min(lab.relative("editor"),ws.width/1100,ws.height/760))
            editor.width=Qt.binding(()=>ws.width/editor.scale)
            editor.height=Qt.binding(()=>ws.height/editor.scale)
            const replay=p.replayPlay.parent.parent
            replay.transformOrigin=Item.TopLeft
            replay.scale=Qt.binding(()=>lab.relative("replay"))
            replay.Layout.rightMargin=Qt.binding(()=>replay.parent.width*(1-1/replay.scale))
            replay.Layout.bottomMargin=Qt.binding(()=>replay.implicitHeight*(replay.scale-1))
            ready=true
            if(root.checking)checkTimer.start()
            else showMaximized()
        }
        function switchScene(i) {
            if(!ready)return
            client.screenMode=i
            parts.deckEditorDialog.visible=i===3
        }
        Component.onCompleted: Qt.callLater(attach)
        function fail(msg) {
            console.error("SIZE-LAB ERROR",msg)
            if(root.checking)Qt.exit(1)
            else tell(msg)
        }
        // 预览始终在独立的内容区内，工具栏不参与牌桌排版。
        Item {
            id:canvas
            anchors.fill:parent
            Rectangle { anchors.fill:parent; color:"#090f1b" }
            Item {
                id: viewport
                width: lab.vw*lab.zoom; height:lab.vh*lab.zoom
                x:(lab.width-width)/2+cover.offsetX
                y:(lab.height-height)/2+cover.offsetY
                clip:true
                Image {anchors.fill:parent;source:"../../client-qt/qml/art/astral.jpg";fillMode:Image.PreserveAspectCrop;opacity:client.homeMode?0.94:0.44}
                Rectangle {
                    id:overflow
                    anchors.bottom:parent.bottom
                    width:parent.width
                    height:(lab.vh-lab.availableHeight)*lab.zoom
                    visible:height>0
                    color:"#7db52e35"
                    z:100
                    Rectangle {width:parent.width;height:2;color:"#ff977d"}
                    Text {
                        anchors.centerIn:parent
                        text:"低于客户端最小高度，底部 "+(lab.vh-lab.availableHeight)+" px 可能不可见"
                        color:"white";font.pixelSize:13
                    }
                }
            }
            MouseArea {
                id:cover
                anchors.fill:parent;z:1000;acceptedButtons:Qt.AllButtons;hoverEnabled:true
                property real offsetX:0
                property real offsetY:0
                property point origin
                function clamp(v,limit) {return Math.max(-limit,Math.min(limit,v))}
                function reset(){offsetX=0;offsetY=0}
                onWidthChanged:reset()
                onHeightChanged:reset()
                cursorShape:lab.zoom===1 && (lab.vw>width || lab.vh>height) ? Qt.OpenHandCursor : Qt.ArrowCursor
                onPressed:m=>origin=Qt.point(m.x-offsetX,m.y-offsetY)
                onPositionChanged:m=>{
                    if(!pressed)return
                    offsetX=clamp(m.x-origin.x,Math.max(0,(viewport.width-width)/2))
                    offsetY=clamp(m.y-origin.y,Math.max(0,(viewport.height-height)/2))
                }
                onWheel:wheel=>wheel.accepted=true
            }

            Shortcut {sequence:"F2";onActivated:lab.controls=!lab.controls}
            Shortcut {sequence:"F3";onActivated:lab.mode=(lab.mode+1)%3}
            Shortcut {sequence:"F4";onActivated:lab.onLeft=!lab.onLeft}
            Tuner {
                id:panel
                host:lab
                sceneIndex:client.screenMode
                z:1001
                visible:lab.controls
                x:lab.onLeft?16:lab.width-width-16
                y:16
                height:Math.min(lab.height-32,implicitHeight)
            }
            Button {
                z:1002
                visible:!lab.controls
                text:["旧尺寸参考","当前版","自调"][lab.mode]+"    ·    F2 展开"
                anchors.horizontalCenter:parent.horizontalCenter;y:4;opacity:hovered?1:0.62
                onClicked:lab.controls=true
            }
        }
        onFrameChanged:cover.reset()
        onFitChanged:cover.reset()
        function capture(name, done) {
            if (!canvas.grabToImage(result=>{
                if (!result.saveToFile(root.output+"/"+name+".png")) fail("截图失败 "+name)
                else done()
            })) fail("无法开始截图")
        }
        Timer {
            id:checkTimer
            interval:550
            property int step:0
            function next() {step++; restart()}
            function closeTo(a,b) {return Math.abs(a-b)<0.001}
            onTriggered:{
                const p=lab.parts
                switch(step) {
                case 0:
                    if (!closeTo(p.workspace.scale,1080/940)) return lab.fail("当前版比例")
                    lab.mode=0
                    break
                case 1:
                    if (p.workspace.scale!==1 || p.chatPanel.children[0].scale!==0.75) return lab.fail("旧尺寸参考")
                    lab.custom={sidebar:90,bottom:91,hud:85,chat:84,effect:80,cue:81,clock:108,buttons:92,
                                home:88,editor:90,replay:93}
                    lab.save("A")
                    lab.custom={}
                    lab.load("A")
                    break
                case 2:
                    if (p.cardEffectText.font.pixelSize!==14 || !closeTo(p.chatPanel.children[0].scale,0.84)
                            || !closeTo(p.timingClock.scale,1.08) || !closeTo(p.timingCue.scale,0.81)
                            || !closeTo(p.handTimingControls.scale,0.92)
                            || p.bottomReserve.height!==Math.round(lab.reserveHeight*0.91)
                            || p.chatPanel.parent.width!==Math.round(lab.sidePanelWidth*0.90)) return lab.fail("分组或存取失败")
                    lab.find(panel,"scene1").click()
                    break
                case 3:
                    if (!lab.preparingPractice || !closeTo(p.practicePreparation.scale,0.88)) return lab.fail("首页")
                    lab.find(panel,"scene2").click()
                    break
                case 4:
                    if (!p.replayPlay.visible || !closeTo(p.replayPlay.parent.parent.scale,0.93)) return lab.fail("录像")
                    lab.find(panel,"scene3").click()
                    break
                case 5:
                    if (!p.deckEditorDialog.visible || !closeTo(p.deckEditorDialog.scale,0.90)) return lab.fail("组卡")
                    lab.find(panel,"scene0").click()
                    lab.custom={}
                    lab.frame=1
                    break
                case 6:
                    if (!closeTo(lab.zoom,0.75) || !closeTo(lab.factor,1440/940)) return lab.fail("4K 缩略比例")
                    lab.frame=4
                    break
                case 7:
                    if (!overflow.visible || overflow.height!==40) return lab.fail("小屏越界提示")
                    lab.frame=0
                    lab.width=2560;lab.height=1360
                    lab.find(panel,"largeStart").click()
                    lab.controls=false
                    break
                case 8:
                    if (!closeTo(p.workspace.scale,1360/940*0.70)) return lab.fail("大窗起点")
                    lab.capture("large",()=>next())
                    return
                case 9:
                    lab.width=1100;lab.height=760
                    break
                case 10:
                    if (!closeTo(p.workspace.scale,0.85)) return lab.fail("小窗下限")
                    lab.capture("small",()=>next())
                    return
                case 11:
                    lab.setFloor(false)
                    if (!closeTo(lab.factor,760/940*0.70)) return lab.fail("关闭下限")
                    lab.width=1920;lab.height=1080
                    lab.custom={}
                    lab.controls=true
                    break
                case 12:
                    lab.capture("preview",()=>{console.log("SIZE-LAB PASS");Qt.quit()})
                    return
                }
                next()
            }
        }
    }
}
