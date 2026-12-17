import "Theme.js" as Theme
import "CardGeometry.js" as Geometry
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs

ApplicationWindow {
    id: window
    width: 1440
    height: 940
    minimumWidth: 1100
    minimumHeight: 760
    visible: true
    title: "Sidera YGO"
    color: Theme.canvas
    readonly property alias appearance: sky
    background: AstralBackdrop {
        id: sky
        home: window.preparingPractice
        editing: deckEditorDialog.visible
        updateState:window.updateState
        updateProgress:window.resourceProgress
        updateStatus:window.resourceStatus
        onUpdateRequested:{
            if(window.updateState==="installing" || window.updateState==="pending")return
            window.beginResourceInstall()
        }
        onResourceFolderRequested: folderDialog.open()
        onImportRequested: legacyDialog.showManual()
    }
    font.family: "Microsoft YaHei UI"
    font.pixelSize: 13
    palette.mid: Theme.borderSoft
    palette.dark: Theme.input
    palette.light: Theme.header
    palette.alternateBase: Theme.panel
    palette.placeholderText: Theme.muted
    palette.accent: Theme.own
    palette.window: Theme.panelRaised
    palette.windowText: Theme.text
    palette.base: Theme.input
    palette.text: Theme.text
    palette.button: Theme.button
    palette.buttonText: Theme.text
    palette.highlight: Theme.own
    palette.highlightedText: Theme.primaryInk
    HomeTransition {
        id: homeTransition
        objectName: "homeTransition"
    }
    readonly property var scene: intermission.idle ? intermission.openingScene : homeTransition.displayedScene
    Connections {
        id: intermission
        target: window.session
        property int game: 0
        property var openingScene: ({})
        property bool idle: false
        property bool orderRequested: false
        function onRequestChanged() {
            if(idle && window.session.request.mode==="turnOrder")orderRequested=true
        }
        function onStateChanged() {
            const session=window.session
            if(!session.inDuel || session.practiceMode || session.replayMode || session.observer)return
            // START 只有双方牌堆，没有手牌。换备期间保留这个空桌，直到下一局真正发来 START。
            const number=session.info.gameNumber
            if(number>0 && number!==game){
                game=number
                openingScene=client.scene
                idle=false
            }
        }
        function onSideStarted() {
            orderRequested=false
            if(homeTransition.entering)homeTransition.finishEntry()
            duelInteraction.pileView.close()
            duelInteraction.gallery.close()
            duelInteraction.menu.close()
            window.pinnedDetail=null
            window.tabHeld=false
            client.hoveredInstance=0
            duelField.clearPhase()
            duelAnimations.clear()
            duelAnimations.collectSide(window.scene,openingScene)
        }
        function onChanged() {
            const session=window.session
            if(!session.active) {
                if(idle || duelAnimations.collectingSide)deckEditorDialog.close()
                idle=false
                game=0
                openingScene={}
            } else if(idle && session.siding) {
                // 服务端退回换备时继续编辑已提交的草稿，不重新收牌。
                if(session.sideSubmitted && deckEditorDialog.visible)deckEditorDialog.close()
                else if(!session.sideSubmitted && !deckEditorDialog.visible)deckEditorDialog.open()
            }
        }
    }
    readonly property var session: client.session
    property string resourcePhase: ""
    property string deferredResourcePhase: ""
    onResourcePhaseChanged: if(resourcePhase) deferredResourcePhase=""
    readonly property string updateState:resourcePhase || deferredResourcePhase
    property string resourceStatus: ""
    property real resourceProgress: -1
    property var resourceItems: []
    signal installResources()
    function beginResourceInstall(){
        if(updateState!=="available" && updateState!=="failed")return
        resourceStatus="正在准备下载…"
        resourceProgress=-1
        resourcePhase="installing"
        installResources()
    }
    property bool avatarLookupEnabled: true
    property bool videoRendering: false
    property var videoExport: null
    property bool exitApproved: false
    readonly property var exitDeck: replayLibrary.deckDocument?.dirty ? replayLibrary.deckDocument : client.deckEditor
    readonly property bool preparingPractice: !homeTransition.departing
        && (homeTransition.staged || homeTransition.retracting || session.inLobby || (client.homeMode && !session.active))
    readonly property real homeOpacity: (1 - practiceDeckPicker.zoom) * (homeTransition.moving ? homeTransition.header : 1)
    readonly property bool homeInput: !practiceDeckPicker.visible && (!session.active || session.inLobby)
    readonly property bool deckLocked: session.inLobby && (session.ready || session.readyPending)
    readonly property bool deckAvailable: (!session.active || session.inLobby) && !deckLocked && !client.engine.busy && !client.mycard.busy
    readonly property bool networkDuel: session.inDuel && !session.practiceMode && !session.replayMode
    onNetworkDuelChanged: if (networkDuel) {
        practiceDeckPicker.close()
        homeCardSearch.close()
        seriesDialog.close()
        sky.closeSettings()
    }
    readonly property bool replayLayout: session.replayMode || (homeTransition.departing && homeTransition.wasReplay)
    // 回放只有在场地获得焦点时响应键盘，滑杆、输入框和弹窗照常处理按键。
    Item {
        id: replayKeys
        objectName:"replayFieldKeys"
        visible:window.session.replayMode
        onVisibleChanged: if(visible) Qt.callLater(function(){
            if(visible && !replayLibrary.visible && !sky.settingsOpen)forceActiveFocus()
        })
        Keys.onPressed: event=>{
            if(event.modifiers!==Qt.NoModifier || !visible || homeCardSearch.visible || cardReference.visible
                || seriesDialog.visible || duelLogDialog.visible || sky.settingsOpen || exitDialog.visible)return
            const s=window.session
            if(event.key===Qt.Key_Space) {
                if(!event.isAutoRepeat)s.playReplay(!s.replayPlaying)
            } else if(event.key===Qt.Key_Left) {
                if(s.replayPosition>1)s.seekReplay(s.replayPosition-1)
            } else if(event.key===Qt.Key_Right) {
                if(s.replayPosition<s.replayLength){ s.playReplay(false); s.stepReplay() }
            } else return
            event.accepted=true
        }
    }
    readonly property bool practiceLayout: session.practiceMode || (homeTransition.departing && homeTransition.collected)
    function editHomeDeck() {
        client.engine.stopPractice()
        deckEditorDialog.open()
    }
    readonly property bool unfinishedDuel: !session.practiceMode && !session.observer && !session.replayMode && (session.siding || (session.inDuel && !session.info.finished))
    onClosing: event => {
        if(!exitApproved && (exitDeck.hasUnsavedDraft || session.unsavedReplayCount>0 || unfinishedDuel || videoExport?.busy)) {
            event.accepted=false
            exitDialog.open()
        }
    }
    // 首页和对局各自取值，录像沿用对局。组卡有独立的布局空间。
    property var sizes: preparingPractice ? Theme.homeSizes : Theme.duelSizes
    readonly property real uiScale: Theme.windowScale(width, height, sizes)
    readonly property int reserveHeight: reserveHeightFor(workspace.height, sizes)
    function reserveHeightFor(h, profile) {
        const base = 184 + Math.round(Math.min(24, Math.max(0, (h - 760) * 0.04)))
        return Math.round(base * profile.bottom / 100)
    }
    readonly property var chainLinks: session.active && !intermission.idle && !duelAnimations.collectingSide ? session.info.chainLinks || [] : []
    property Item readingCard: null
    property var pinnedDetail: null
    function toggleDetailPin() {
        if(pinnedDetail) {
            pinnedDetail=null
            chainStrip.followEffect()
            return
        }
        if(client.detail.code)pinnedDetail={card:client.detail,link:chainStrip.previewLink}
    }
    function showCardReference(source, code) {
        cardReference.showCard(source, code)
    }
    function trackReading(item, reading) {
        if (reading) readingCard = item
        else if (readingCard === item) {
            resumeChain.restart()
            readingCard = null
        }
    }
    // 只延后详情切换。卡面反馈和点击仍在原控件上即时处理。
    function previewOnHover(source, show) {
        hoverPreview.show = show
        hoverPreview.source = source
        if (source.pressed) hoverPreview.finish()
        else hoverPreview.restart()
    }
    Timer {
        id: hoverPreview
        interval: 120
        property Item source: null
        property var show: null
        function finish() {
            const inside = source && source.visible && source.enabled && (source.hovered ?? source.containsMouse)
            const action = show
            stop()
            source = null
            show = null
            if (inside) action()
        }
        onTriggered: finish()
    }
    Connections {
        target: hoverPreview.source?.pressed === undefined ? null : hoverPreview.source
        function onPressed() { hoverPreview.finish() }
    }
    // 离开场上卡片后，穿过空隙进入左栏也算连续阅读。
    Timer { id: resumeChain; interval: 220 }
    HoverHandler {
        parent: window.contentItem
        property point anchor
        onPointChanged: {
            const p = point.position
            if (Math.abs(p.x - anchor.x) < 3 && Math.abs(p.y - anchor.y) < 3) return
            anchor = p
            if (hoverPreview.running) hoverPreview.restart()
            if (resumeChain.running) resumeChain.restart()
        }
    }
    readonly property var tracedLink: chainStrip.hoveredNumber
        ? chainLinks.find(link=>link.number===chainStrip.hoveredNumber) || null : null
    // 只从当前目标反查来源，场地与底栏共用同一拍。
    readonly property var hoveredTargetSources: client.hoveredInstance ? (client.hoveredCard.targetSources ?? []) : []
    readonly property int relationFocus: hoveredTargetSources.length ? client.hoveredInstance : 0
    property real relationPulse: 0
    onRelationFocusChanged: {
        pairAnimation.stop()
        relationPulse = 0
        if (relationFocus) pairAnimation.start()
    }
    SequentialAnimation {
        id: pairAnimation
        loops: Animation.Infinite
        NumberAnimation { target: window; property: "relationPulse"; to: 1; duration: 440; easing.type: Easing.InOutSine }
        NumberAnimation { target: window; property: "relationPulse"; to: 0; duration: 440; easing.type: Easing.InOutSine }
        PauseAnimation { duration: 120 }
    }
    readonly property int sidePanelWidth: Math.round(Math.max(replayLayout ? 210 : 186, Math.min(264, workspace.width * 0.118)))
    property bool tabHeld: false
    onActiveChanged: if (!active) tabHeld = false
    onPreparingPracticeChanged: {
        pinnedDetail=null
        tabHeld=false
        spreadButton.checked=false
    }

    component ActionButton: UiButton {
        onPressed: client.playUiSound("button")
    }

    component OperationButton: ActionButton { leftPadding: 8; rightPadding: 8 }

    Item {
    id: workspace
    objectName: "workspace"
    transformOrigin: Item.TopLeft
    scale: window.uiScale
    width: window.width / scale
    height: window.height / scale

    readonly property bool resourceHomeIdle: client.homeMode && !session.active && !homeTransition.moving
        && !client.engine.busy && !client.engine.hosting && !client.mycard.busy && !client.mycard.matching
        && !deckEditorDialog.visible && !practiceDeckPicker.visible && !practiceOpening.visible
        && !replayLibrary.visible && !replayLibrary.deckDocument && !replayDialog.visible && !connectionDialog.visible
        && !homeCardSearch.visible && !seriesDialog.visible && !cardReference.visible && !folderDialog.visible
        && !exitDialog.visible && !mycardDialog.visible && !sky.settingsOpen && !legacyDialog.visible
    LegacyImportDialog {
        id: legacyDialog
        canSuggest: workspace.resourceHomeIdle && !window.resourcePhase
    }
    readonly property bool canApplyResources: resourceHomeIdle && window.resourcePhase === "pending"
    onCanApplyResourcesChanged: if (canApplyResources) Qt.callLater(applyResources)
    function applyResources() {
        // 退出房间或关闭编辑器的信号处理结束后，再次确认没有开始新对局。
        if (canApplyResources) window.resourcePhase = client.applyResourceUpdate() ? "" : "failed"
    }
    ResourceNotice {
        host: window
        visible: workspace.resourceHomeIdle && window.resourcePhase !== "" && window.resourcePhase !== "pending"
    }

    // Qt 将弹窗、菜单和悬浮提示移到独立的 Overlay，窗口变化时还会重设它的尺寸。
    // 两层始终使用相同的坐标和边界，避免弹窗避让、遮罩及点击位置偏移。
    readonly property Item overlayLayer: Overlay.overlay
    readonly property Item overlayRoot: deckEditorDialog.visible && !deckEditorDialog.editor.siding ? editorLayer : workspace
    onOverlayRootChanged: syncOverlay()
    function syncOverlay() {
        if (!overlayLayer || !overlayRoot) return
        overlayLayer.width = overlayRoot.width
        overlayLayer.height = overlayRoot.height
    }
    Component.onCompleted: {
        overlayLayer.transformOrigin = Item.TopLeft
        overlayLayer.scale = Qt.binding(() => workspace.scale * (overlayRoot === editorLayer ? editorLayer.scale : 1))
        syncOverlay()
    }
    Connections {
        target: workspace.overlayRoot
        function onWidthChanged() { workspace.syncOverlay() }
        function onHeightChanged() { workspace.syncOverlay() }
    }
    Connections {
        target: workspace.overlayLayer
        function onWidthChanged() { workspace.syncOverlay() }
        function onHeightChanged() { workspace.syncOverlay() }
    }
    // 动画层和操作层铺满工作区，共用场地中央格的投影坐标。
    readonly property point fieldCenter: duelField.presentationCenterFor(workspace)
    readonly property point dialogCenter: window.preparingPractice || deckEditorDialog.visible
        ? Qt.point(overlayRoot.width / 2, overlayRoot.height / 2) : fieldCenter
    ColumnLayout {
        id: workspaceLayout
        anchors.fill: parent
        // 从投影展开时保留背景，进入编辑后整页替换，避免操作穿透到对局。
        enabled: deckEditorDialog.parent !== editorLayer || !deckEditorDialog.visible
        visible: enabled || deckEditorDialog.reveal < 1
        readonly property int frameInset: 12
        anchors.margins: frameInset
        spacing: 10

        Rectangle {
            visible: window.preparingPractice && client.error.length > 0
            Layout.fillWidth: true
            implicitHeight: errorLabel.implicitHeight + 24
            radius: 8; color: "#49332c"
            Label {
                id: errorLabel
                anchors.fill: parent; anchors.margins: 6
                text: client.error + "\n请通过右上角“菜单”中的“资源目录”选择包含 cards.cdb 的 YGOPro 文件夹。"
                wrapMode: Text.Wrap; color: "#f5d4c1"
            }
        }

        Item {
            id: duelBody
            Layout.fillWidth: true; Layout.fillHeight: true
            readonly property real inset: window.preparingPractice || window.videoRendering ? 0 : window.sidePanelWidth+10
            // 牌桌底色铺满整个工作区，面板独立浮在桌上。收起右栏不重新计算镜头。
            Rectangle {
                anchors.fill: parent; anchors.margins: -workspaceLayout.frameInset
                visible: !window.preparingPractice
                opacity: homeTransition.panels
                gradient: Gradient {
                    GradientStop { position: 0; color: Theme.stageTop }
                    GradientStop { position: 0.55; color: Theme.stageMiddle }
                    GradientStop { position: 1; color: Theme.stageBottom }
                }
            }
            // 牌桌本身继续裁剪卡片。边光单独铺到详情栏右边和窗口外沿，不受控件留白影响。
            Item {
                id: fieldEdges
                enabled: false
                visible: !window.preparingPractice && !window.videoRendering
                opacity: homeTransition.panels
                anchors.left: parent.left; anchors.leftMargin: details.width
                anchors.right: parent.right; anchors.rightMargin: -workspaceLayout.frameInset
                y: -workspaceLayout.frameInset
                height: duelStage.height-y
                Rectangle {
                    objectName: "duelDivider"
                    width: parent.width; height: 2; y: parent.height-4
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop {position:0;color:"#43588eb8"}
                        GradientStop {position:0.18;color:"#8a78b2d5"}
                        GradientStop {position:0.5;color:"#b19cd8ef"}
                        GradientStop {position:0.82;color:"#8a78b2d5"}
                        GradientStop {position:1;color:"#43588eb8"}
                    }
                }
            }
            ColumnLayout {
                id: details
                anchors.left: parent.left; anchors.top: parent.top
                width: window.sidePanelWidth; height: parent.height
                z: 2
                visible: !window.preparingPractice && !window.videoRendering
                opacity: homeTransition.panels
                transform: Translate { x: -120 * (1 - homeTransition.panels) }
                CardInformationPanel {
                    objectName: "cardInformationPanel"
                    showSearch: !window.videoRendering
                    onSearchRequested: homeCardSearch.open()
                    HoverHandler { id: readingPanel }
                    Layout.fillWidth: true; Layout.fillHeight: true
                    Layout.minimumHeight: 0
                    inSidebar: true
                    stacked: true
                    effectPercent: window.sizes.effect
                    effectLink: window.pinnedDetail ? window.pinnedDetail.link : chainStrip.previewLink
                    onSeriesRequested: name => seriesDialog.lookup(name, card.code)
                    card: window.pinnedDetail ? window.pinnedDetail.card : window.preparingPractice && !client.detail.name
                        ? (client.deckEditor.sections[0].cards[0] || ({})) : client.detail
                    locked: !!window.pinnedDetail
                    onLockRequested: window.toggleDetailPin()
                }
            }
            ColumnLayout {
                anchors.fill: parent
                anchors.leftMargin: duelBody.inset
                spacing: 10
                Item {
                    id: duelStage
                    objectName: "duelStage"
                    Layout.fillWidth: true
                    Layout.preferredWidth: 700
                    Layout.fillHeight: true
                    // 同一物理尺寸；立起的对手手牌按其落脚边缘的深度投影，不能用怪兽区深度。
                    readonly property real layoutDepthRatio:360*Math.sin(20*Math.PI/180)/duelField.cameraDistance
                    function layoutDepthScale(y){return 1/(1+2*layoutDepthRatio/(1-layoutDepthRatio)*(1-y/720))}
                    readonly property real ownHandSize:116*layoutDepthScale(710)
                    readonly property real opponentHandSize:116*layoutDepthScale(10)
                    readonly property real sceneHeight:720*Math.cos(20*Math.PI/180)/(1+layoutDepthRatio)+ownHandSize+opponentHandSize-45
                    // 拉开信息栏与场地、实体卡堆的距离。
                    function topSpace(h) { return window.videoRendering ? 24 : 24 + Math.max(24, Math.min(48, h * 0.055)) }
                    readonly property real handTopSpace: topSpace(height)
                    readonly property real handControlSpace: Math.max(180, 220 * sceneScale)
                    readonly property real handControlScale: Math.max(0.85, Math.min(1.35, sceneScale))
                    readonly property real buttonScale: handControlScale * window.sizes.buttons / 100
                    // 固定原先 28°、深度系数 0.07 的缩放预算；改倾角或透视均不触发补偿放大。
                    readonly property real scaleHeight: Math.max(sceneHeight,
                        720 * Math.cos(28 * Math.PI / 180) / 1.07 + 116
                        + 116 / (1 + 2 * 0.07 / 0.93 * (1 - 10 / 720)) - 45)
                    function heightScaleFor(h) { return (h - 12 - topSpace(h)) / scaleHeight }
                    readonly property real heightScale: heightScaleFor(height)
                    function scaleFor(w, h) { return Math.min((w - 12) / 1000, heightScaleFor(h)) }
                    // 卡垫、双方手牌和决斗盘共用场地中线。窄窗先给两侧浮窗留出可读宽度。
                    readonly property real minimumPanel: window.replayLayout ? 210 : 158
                    readonly property real sceneScale: scaleFor(window.preparingPractice || window.videoRendering ? width
                        : width-2*(minimumPanel+32), height)
                    // 首页整张牌桌使用同一相机，场地、卡堆、翻盖共用投影。
                    readonly property real playHeight:height-window.reserveHeight-10
                    readonly property real playScale:Math.min((width-2*window.sidePanelWidth-32)/1000,
                        (playHeight-36-Math.max(24,Math.min(48,playHeight*0.055)))/scaleHeight)
                    // 右侧玩家、操作和时点光带沿整张牌桌排布，卡片可铺到浮窗下方。
                    clip: !window.preparingPractice && !homeTransition.moving
                    HomeHeader {
                        id: homeHeader
                        objectName: "homeHeader"
                        visible: window.preparingPractice && opacity > 0
                        opacity: window.homeOpacity
                        enabled: window.homeInput
                        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                        anchors.leftMargin: 24; anchors.rightMargin: 24; anchors.topMargin: 19
                        height: 42; z: 8
                        editEnabled: window.deckAvailable
                        replayEnabled: !window.session.active && !client.engine.busy && !client.mycard.busy
                        searchEnabled: client.cardCount > 0
                        onEditRequested: window.editHomeDeck()
                        onSearchRequested: homeCardSearch.open()
                        onReplayRequested: replayLibrary.open()
                        onSettingsRequested: sky.configure()
                    }
                    Label {
                        anchors.horizontalCenter:parent.horizontalCenter
                        anchors.bottom:practiceActions.top;anchors.bottomMargin:4
                        visible:window.preparingPractice && !replayLibrary.visible && text.length>0;z:8
                        text: client.engine.error
                        color: Theme.error
                    }
                    DeckProjection {
                        id:homeProjection;objectName:"homeDeckProjection";z:5
                        beamOccluder:practiceStorage.lidSurface
                        sections:practiceDeckPicker.targetOpen?practiceDeckPicker.previewSections:client.deckEditor.sections
                        // 同一份投影在两个确定端点之间移动；开盖中的盖沿只遮光，不挤动卡表。
                        readonly property real progress:practiceDeckPicker.zoom
                        function blend(closed,opened){return closed+(opened-closed)*progress}
                        function sourceDepth(boxY) {
                            const b=practiceStorage
                            const raised=Geometry.stackLift(b.bodyHeight-6,b.fieldX+b.width/2,boxY-5,20,b.cameraDistance)
                            const py=boxY-5+raised.y
                            const projected=720*Math.cos(20*Math.PI/180)/(1+duelStage.layoutDepthRatio)
                            return projected*py/720*duelStage.layoutDepthScale(py)
                        }
                        readonly property real closedSourceY:tabletopRig.y+duelField.y+sourceDepth(480)*duelStage.sceneScale
                        readonly property real closedBottom:closedSourceY-Math.max(18,26*duelStage.sceneScale)
                        readonly property real closedMaximum:Math.max(100,closedBottom-homeHeader.y-homeHeader.height-11)
                        property point lightSource:Qt.point(0,0)
                        beamLength:Math.max(0,lightSource.y-y-height)
                        sourceX:lightSource.x-x
                        maximumHeight:blend(closedMaximum,practiceDeckPicker.projectionSpace)
                        maximumWidth:blend(Math.min(470,duelStage.width*0.46),Math.min(620,duelStage.width*0.72))
                        // 先求两端尺寸再插值；逐帧对约束取最小值会换挡，导致顶部先上后下。
                        unit:blend(unitForSize(Math.min(470,duelStage.width*0.46),closedMaximum),
                                   unitForSize(Math.min(620,duelStage.width*0.72),practiceDeckPicker.projectionSpace))
                        anchors.horizontalCenter:parent.horizontalCenter
                        anchors.alignWhenCentered:false
                        y:blend(closedBottom,practiceDeckPicker.projectionBottom)-height
                        visible:window.preparingPractice && opacity>0
                        property real editorOpacity:deckEditorDialog.visible?0:1
                        Behavior on editorOpacity {NumberAnimation {duration:180}}
                        animatePreview:practiceDeckPicker.opened
                        readonly property real reveal:practiceDeckPicker.projectionAmount*previewAmount
                        opacity:editorOpacity * (homeTransition.moving ? 1-homeTransition.pack : reveal)
                        // 投影从盒背的实际出光点展开，光束与卡表始终相连。
                        transform: Scale {
                            origin.x: homeProjection.sourceX
                            origin.y: homeProjection.height + homeProjection.beamLength
                            xScale: homeTransition.moving ? 1 - 0.68 * homeTransition.pack : homeProjection.reveal
                            yScale: xScale
                        }
                        enabled:window.deckAvailable && !deckEditorDialog.visible && !loading
                            && (!practiceDeckPicker.visible || practiceDeckPicker.opened)
                        onImportRequested:{
                            practiceDeckPicker.close()
                            legacyDialog.showManual()
                        }
                        onEditRequested:{
                            const file=practiceDeckPicker.opened?practiceDeckPicker.loadedPreviewFile:""
                            const enter=()=>{
                                if(file && !practiceStorage.isCurrent(file) && !client.deckEditor.open(file))return
                                deckEditorDialog.openFrom(homeProjection)
                                practiceDeckPicker.close()
                            }
                            if(file && !practiceStorage.isCurrent(file))deckEditorDialog.withSavedDraft(enter)
                            else enter()
                        }
                    }
                    HomeRoomBar {
                        session: window.session
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom; anchors.bottomMargin: 26
                        width: Math.min(1000, parent.width - 32); z: 6
                        visible: window.session.inLobby && opacity > 0
                        enabled: window.homeInput
                        opacity: window.homeOpacity
                    }
                    ColumnLayout {
                        transformOrigin: Item.Bottom
                        scale: window.sizes.home / 100
                        id:practiceActions;objectName:"practicePreparation";visible:window.preparingPractice && !window.session.inLobby && !window.networkDuel && opacity>0;z:6
                        opacity:window.homeOpacity;enabled:window.homeInput
                        transform:Translate {y:14*(1-window.homeOpacity)}
                        anchors.horizontalCenter:parent.horizontalCenter
                        anchors.bottom:parent.bottom;anchors.bottomMargin:26
                        width:Math.min(1074,parent.width-32);spacing:8
                        RowLayout {
                            Layout.fillWidth:true;spacing:12;uniformCellSizes:true
                            HomeActionButton {objectName:"practiceRandomStart";text:"随机起手练习";Layout.fillWidth:true;available:!client.engine.busy && !client.mycard.busy && client.deckEditor.data.main.length>=5;onClicked:client.restartPractice()}
                            HomeActionButton {objectName:"practiceCustomStart";symbol:1;text:"自定义起手练习";Layout.fillWidth:true;available:!client.engine.busy && !client.mycard.busy && client.deckEditor.data.main.length>=5;onClicked:practiceOpening.open()}
                            HomeActionButton {objectName:"homeConnect";symbol:2;text:"自定义联机";Layout.fillWidth:true;available:!client.mycard.busy;onClicked:connectionDialog.open()}
                            HomeActionButton {objectName:"homeMatch";symbol:3;text:"MyCard竞技匹配";Layout.fillWidth:true;available:!client.mycard.busy;onClicked:mycardDialog.openMatch()}
                        }
                    }
                    DuelStatusPanel {
                        id: fieldStatus; objectName: "fieldStatusPanel"
                        opacity:window.preparingPractice ? window.homeOpacity : homeTransition.panels
                        visible: !window.videoRendering && opacity>0
                        enabled:!window.preparingPractice || window.homeInput
                        homeProfile:window.preparingPractice
                        practiceMode:window.practiceLayout
                        account:client.mycard
                        onAccountClicked:mycardDialog.openProfile()
                        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                        anchors.leftMargin: window.preparingPractice?24:10; anchors.rightMargin: 10
                        anchors.topMargin: window.preparingPractice?74:8; z: 5
                        info: intermission.idle ? {ownName:window.session.info.ownName,opponentName:window.session.info.opponentName} : window.session.info
                        live: client.liveMode && !intermission.idle
                        ownHandCount: (window.scene.ownHand || []).length
                        opponentHandCount: (window.scene.opponentHand || []).length
                        avatarLookupEnabled: window.avatarLookupEnabled
                        homeScale: window.sizes.hud / Theme.homeSizes.hud
                        targetPlayerHeight: window.sizes.hud / 100 * (window.preparingPractice
                            ? duelStage.opponentHandSize * duelStage.playScale : opponentHand.heightFor(opponentHand.cards.length))
                    }
                    // 练习起手由牌堆飞入。手牌栏直接用镜头到位后的布局，落下后不再随桌面上移。
                    Item { id: practiceHands; anchors.fill: tabletopRig; z: 2 }
                    Item {
                        id:tabletopRig;objectName:"tabletopCameraRig"
                        readonly property point boxAnchor:{
                            const y=practiceStorage.y+practiceStorage.height/2
                            return Qt.point(width/2,duelField.y+duelField.projectedHeight*y/720*duelField.depthScale(y)*duelStage.sceneScale)
                        }
                        readonly property real targetScale:practiceDeckPicker.openTableScale/(duelStage.sceneScale*duelField.depthScale(practiceStorage.y + practiceStorage.height / 2))
                        // 以当前窗口反算首页端点，局内调整窗口后返回也能对齐。首页四边各留 12。
                        readonly property real homeUi: Theme.windowScale(window.width,window.height,Theme.homeSizes)
                        readonly property real homeHeight: Math.round(window.height/homeUi)-24
                        readonly property real homeScene: duelStage.scaleFor(Math.round(window.width/homeUi)-24,homeHeight)
                        readonly property real homeScale: homeUi*homeScene
                        // 盒身沿桌面向玩家移动 20，抵消出光点在 20° 透视下的纵向位移。
                        readonly property real homeLift: homeProjection.sourceDepth(practiceStorage.fieldY)-homeProjection.sourceDepth(480)
                        readonly property real homeCenterY: homeUi*(12+Math.round((homeHeight+duelStage.topSpace(homeHeight))/2)-homeLift*homeScene)
                        readonly property real blend: window.preparingPractice ? 0 : 1 - homeTransition.camera
                        scale: blend > 0 ? 1 + (homeScale / (window.uiScale * duelStage.sceneScale) - 1) * blend
                            : 1 + (targetScale-1)*practiceDeckPicker.zoom
                        onScaleChanged: if (window.preparingPractice && !practiceDeckPicker.visible)
                            Qt.callLater(practiceDeckPicker.updateProjection)
                        transform:Translate {
                            id: tableTranslation
                            x: -duelBody.inset/2 * tabletopRig.blend
                            y: tabletopRig.blend > 0
                                ? (tabletopRig.homeCenterY/window.uiScale - pileCounterLayer.stageOrigin.y - tabletopRig.y - tabletopRig.height/2) * tabletopRig.blend
                                : -(window.preparingPractice ? tabletopRig.homeLift*duelStage.sceneScale*(1-practiceDeckPicker.zoom) : 0)
                                  + practiceDeckPicker.zoom*(practiceDeckPicker.openCenterY-tabletopRig.y-tabletopRig.height/2-(tabletopRig.boxAnchor.y-tabletopRig.height/2)*tabletopRig.scale)
                        }
                        width: parent.width - 12; height: duelStage.sceneHeight * duelStage.sceneScale
                        anchors.centerIn: parent
                        // 只平移对局端点，保留首页相机以及双方手牌相对场地的位置。
                        anchors.verticalCenterOffset: duelStage.handTopSpace / 2 - (window.preparingPractice ? 0 : 12)
                        FieldRow {
                            id: opponentHand; objectName: "opponentHandRow"
                            parent: window.practiceLayout ? practiceHands : tabletopRig
                            opacity: homeTransition.hands
                            transform: Translate { y: window.practiceLayout ? 0 : -48 * (1 - homeTransition.hands) }
                            visible: !window.preparingPractice
                            width: parent.width; height: duelStage.opponentHandSize * duelStage.sceneScale; z: 2
                            // 对齐逻辑平面 y=10 的场地外边缘，仅移动手牌，不改变场地布局。
                            y: (duelField.projectedHeight * 10 / 720 * duelField.depthScale(10) - 10) * duelStage.sceneScale
                            cards: window.scene.opponentHand || []
                            opponentHand: true
                            activation:duelAnimations.handActivation
                            leftInset: window.videoRendering ? 0 : fieldStatus.playerWidth + 18
                            rightInset: leftInset
                            movingInstances: duelAnimations.movingInstances
                            targetHints: duelAnimations.targetHints
                            interaction: duelInteraction
                            onCardActivated: (instance, anchor) => { client.activateCard(instance); duelInteraction.activateCard(instance, anchor) }
                        }
                        DuelField {
                            spreadHeld: !window.videoRendering && (window.tabHeld || spreadButton.checked) && !window.preparingPractice && !homeTransition.moving
                                && !deckEditorDialog.visible && (!responseDialog.visible || responseDialog.docked) && !surrenderDialog.visible
                                && !duelLogDialog.visible && !seriesDialog.visible && !homeCardSearch.visible
                                && !cardReference.visible && !exitDialog.visible && !duelAnimations.collecting && !intermission.idle
                            hintedZones: duelAnimations.hintedZones
                            id: duelField
                            enabled: !intermission.idle
                            TapHandler {
                                enabled:window.session.replayMode
                                onTapped:replayKeys.forceActiveFocus()
                            }
                            tiltDegrees:20*(1-practiceDeckPicker.zoom)
                            objectName: "duelField"
                            width: parent.width; height: projectedHeight * duelStage.sceneScale
                            y: opponentHand.height - 10 * duelStage.sceneScale
                            scene: window.scene
                            chainLinks: window.chainLinks
                            homeMode: window.preparingPractice
                            entryProgress: homeTransition.hands
                            duelCardOpacity: homeTransition.ease(0.32, 0.70)
                            interaction: duelInteraction
                            phase: window.preparingPractice ? 0 : window.session.info.phase || 0
                            turn: window.preparingPractice ? 0 : window.session.info.turn || 0
                            gameNumber: window.session.info.gameNumber || 1
                            live: client.liveMode && !window.preparingPractice && !intermission.idle
                            movingInstances: duelAnimations.movingInstances
                            fieldHints: duelAnimations.fieldHints
                            attackMotion:duelAnimations.attackMotion
                            activationCues:duelAnimations.activationCues
                            pileShuffles:duelAnimations.pileShuffles
                            pileMoves:duelAnimations.pileMoves
                            playbackRate:window.session.replayMode ? window.session.replaySpeed : 1
                            // 镜头在移动时让数字留在牌堆上，跟随同一份透视变换。
                            counterLayer:deckEditorDialog.visible || homeTransition.moving ? null : counterSurface
                            collectingPractice:duelAnimations.exitingPractice
                            collectionCounts:duelAnimations.collectionCounts
                            onCardActivated: (instance, anchor) => { client.activateCard(instance); duelInteraction.activateCard(instance, anchor) }
                        }
                        DeckStorageBox {
                            id:practiceStorage
                            objectName:"practiceChangeDeck"
                            parent:duelField.tableSurface
                            x:500-width/2;y:500;width:386;height:120;z:4
                            fieldX:x;fieldY:y
                            tiltDegrees:duelField.tiltDegrees
                            cameraDistance:duelField.cameraDistance
                            visible: window.preparingPractice || homeTransition.tuck < 1
                            opacity: homeTransition.moving ? 1 - homeTransition.ease(0.24, 0.48) : 1
                            transform: Translate {
                                y: homeTransition.moving ? 260 * homeTransition.tuck * homeTransition.tuck : 0
                                // 回程切回首页布局后，卡盒仍在移动，光源和盒盖遮挡要一起更新。
                                onYChanged: if (window.preparingPractice) Qt.callLater(practiceDeckPicker.updateProjection)
                            }
                            showTitleTip: !homeCardSearch.visible && !seriesDialog.visible && !mycardDialog.visible
                                && !sky.settingsOpen && !connectionDialog.visible && !replayLibrary.visible
                                && !legacyDialog.visible && !deckEditorDialog.visible && !practiceOpening.visible
                            deckName:client.deckEditor.title
                            locked:window.deckLocked
                            opening:practiceDeckPicker.lid
                            selectionEnabled:practiceDeckPicker.visible;files:practiceDeckPicker.files
                            interactionReady:practiceDeckPicker.opened
                            onPreviewRequested:file=>practiceDeckPicker.preview(file)
                            onPreviewCancelled:file=>practiceDeckPicker.cancelPreview(file)
                            onDeckChosen:file=>practiceDeckPicker.deckChosen(file)
                            enabled:window.deckAvailable
                            onClicked:if(!practiceDeckPicker.visible)practiceDeckPicker.open()
                        }
                        FieldRow {
                            id: ownHand
                            objectName: "ownHandRow"
                            parent: window.practiceLayout ? practiceHands : tabletopRig
                            opacity: homeTransition.hands
                            transform: Translate { y: window.practiceLayout ? 0 : 58 * (1 - homeTransition.hands) }
                            width: parent.width; height: duelStage.ownHandSize * duelStage.sceneScale; z: 2
                            y: duelField.y + duelField.height - 35 * duelStage.sceneScale
                            cards: window.scene.ownHand || []
                            // 回放面板比时点按钮更宽。按浮窗原位对称留白，展开牌堆时手牌不跟着移动。
                            leftInset: window.videoRendering ? 0 : Math.max(duelStage.handControlSpace,
                                (handTimingControls.visible ? handTimingControls.width + handTimingControls.spacing + spreadButton.width + 18 : 0) - tabletopRig.x,
                                activityPanel.anchors.leftMargin + activityPanel.panelWidth + 8 - tabletopRig.x)
                            rightInset: leftInset
                            handCues:duelAnimations.handCues
                            activation:duelAnimations.handActivation
                            selectedInstances: client.selectedInstances
                            selectionActive: client.selecting
                            interaction: duelInteraction
                            movingInstances: duelAnimations.movingInstances
                            targetHints: duelAnimations.targetHints
                            onCardActivated: (instance, anchor) => { client.activateCard(instance); duelInteraction.activateCard(instance, anchor) }
                        }
                        FieldPrompt {
                            objectName: "fieldActivityPrompt"
                            parent: duelStage
                            anchors.left: parent.left; anchors.leftMargin: 10
                            anchors.bottom: parent.bottom; anchors.bottomMargin: 8
                            horizontalAlignment: Text.AlignLeft
                            maximumWidth: duelStage.handControlSpace - 16
                            uiScale: duelStage.handControlScale
                            z: 5
                            // 实战由场边光带和中央格提示，离线选卡体验仍保留引导。
                            message: !client.liveMode && client.selecting ? "请选择手牌" : ""
                            attention: !client.liveMode || window.session.request.serial !== undefined
                            suppressed: duelAnimations.presentationBusy || duelInteraction.promptOpen || responseDialog.visible
                                || connectionDialog.visible || surrenderDialog.visible || duelLogDialog.visible || homeCardSearch.visible || seriesDialog.visible || exitDialog.visible
                        }
                        Rectangle {
                            parent: duelStage; z: 4
                            visible: handTimingControls.visible; opacity: handTimingControls.opacity
                            x: handTimingControls.x + handTimingControls.width - width
                            y: handTimingControls.y
                            width: 3 * handTimingControls.buttonHeight + 2 * handTimingControls.spacing
                            height: handTimingControls.buttonHeight
                            color: Theme.button; radius: 10; border.color: Theme.border
                        }
                        Label {
                            id: defaultTiming
                            objectName: "defaultTiming"
                            parent: duelStage
                            visible: handTimingControls.visible && window.session.chainMode===0
                            opacity: handTimingControls.opacity; z: 6
                            x: handTimingControls.x+handTimingControls.width-width
                            y: handTimingControls.y-height-6
                            width: 3*handTimingControls.buttonHeight+2*handTimingControls.spacing
                            text: "默认时点"
                            color: Theme.own
                            horizontalAlignment: Text.AlignHCenter
                            padding: 3; font.pixelSize: 14*duelStage.buttonScale
                            background: Rectangle { radius: 5; color: Theme.panel }
                            HoverHandler { id: defaultHover }
                            ToolTip.visible: defaultHover.hovered
                            ToolTip.text: "自动跳过部分可发动的时点，需要逐次询问时选「可用」"
                        }
                        TimingControls {
                            opacity: homeTransition.hands
                            id: handTimingControls
                            objectName: "handTimingControls"
                            parent: duelStage
                            squareButtons: true; compact: true
                            showSurrender: !window.practiceLayout
                            surrenderEnabled: window.session.inDuel && window.session.joined && !window.session.reconnecting && !window.session.observer && !window.session.info.finished
                            onSurrenderRequested: surrenderDialog.open()
                            shuffleOption: duelInteraction.shuffleOption
                            onShuffleRequested: (index, serial) => duelInteraction.send(index, serial)
                            width: buttonCount * buttonHeight + (buttonCount-1) * spacing
                            anchors.right: parent.right; anchors.rightMargin: 10
                            anchors.bottom: parent.bottom; anchors.bottomMargin: 8
                            spacing: 6 * duelStage.buttonScale
                            buttonHeight: 34 * duelStage.buttonScale
                            textSize: 16 * duelStage.buttonScale
                            z: 5
                            visible: !intermission.idle && !duelAnimations.collectingSide && !window.preparingPractice && !window.replayLayout && (!client.liveMode || !window.session.observer) && (client.liveMode || client.cardCount > 0)
                            enabled: !client.liveMode || window.session.inDuel
                        }
                    }
                    UiButton {
                        id: spreadButton
                        objectName: "spreadToggle"
                        parent: duelStage
                        z: 6
                        // 留在最下一排的左端，展开牌堆时不跟随右侧浮窗移动。
                        anchors.right: parent.right
                        anchors.rightMargin: 10 + (handTimingControls.visible ? handTimingControls.width+handTimingControls.spacing
                            : window.networkDuel && window.session.observer ? 2.5*width+handTimingControls.spacing : 0)
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 8
                        width: handTimingControls.buttonHeight; height: width
                        leftPadding: 0; rightPadding: 0; topPadding: 0; bottomPadding: 0
                        opacity: homeTransition.hands
                        visible: !window.videoRendering && !window.preparingPractice && !window.session.siding && !intermission.idle
                        enabled: !homeTransition.moving && !duelAnimations.exitingPractice
                        checkable: true
                        highlighted: window.tabHeld
                        onVisibleChanged: if(!visible) checked=false
                        text: checked ? "收回牌堆" : "展开牌堆"
                        Accessible.name: text
                        Accessible.description: ToolTip.text
                        ToolTip.visible: hovered
                        ToolTip.delay: 300
                        ToolTip.text: text+"  ·  按住 Tab 也可临时展开"
                        contentItem: ControlIcon {
                            kind: "spread"
                            ink: spreadButton.emphasized ? Theme.primaryInk : Theme.own
                            scale: 0.69
                        }
                    }
                    WaitHeading {
                        id: sideWaiting
                        objectName: "sideWaiting"
                        parent: responseDock; z: 8
                        cards: true
                        scale: window.sizes.cue/100
                        title: intermission.orderRequested ? "等待下一局开始" : "等待对手更换备牌"
                        // 服务器单独认可我方牌表时已发 DUEL_START，双方仍可处于局间，直到 MSG_START。
                        visible: intermission.idle && (window.session.sideSubmitted || window.session.inDuel)
                            && !deckEditorDialog.visible && !duelInteraction.promptRequested
                            && !responseDialog.visible && !duelAnimations.presentationBusy
                        anchors.centerIn: parent
                    }
                    IconAction {
                        parent: duelStage; z: 6; opacity: homeTransition.hands
                        anchors.right: parent.right; anchors.rightMargin: 10
                        anchors.bottom: parent.bottom; anchors.bottomMargin: 8
                        visible: window.networkDuel && window.session.observer
                        symbol: "exit-practice"; text: "退出观战"; caption: true
                        onClicked: window.session.leave()
                        height: handTimingControls.buttonHeight; width: height * 2.5
                        font.pixelSize: Math.round(height * 0.37); iconSize: Math.round(height * 0.5)
                    }
                }
                Rectangle {
                    id:reserve
                    objectName: "bottomReserve"
                    opacity: homeTransition.panels
                    transform: Translate { y: 70 * (1 - homeTransition.panels) }
                    visible: !window.preparingPractice && !window.videoRendering
                    Layout.fillWidth: true
                    Layout.preferredHeight: window.reserveHeight
                    Layout.minimumHeight: window.reserveHeight
                    Layout.maximumHeight: window.reserveHeight
                    color: "transparent"
                    // 整条决斗盘共用一层常驻底板。两端的切角留在内容边距内。
                    Canvas {
                        objectName: "dockSurface"
                        anchors.fill: parent
                        enabled: false
                        readonly property color surface: sky.surface
                        readonly property bool needsInput: duelInteraction.dockNeedsInput
                            || (responseDialog.docked && responseDialog.visible && !responseDialog.covered
                                && responseDialog.requestSerial === responseDialog.incomingRequest.serial)
                        onNeedsInputChanged: requestPaint()
                        onSurfaceChanged: requestPaint()
                        onWidthChanged: requestPaint()
                        onHeightChanged: requestPaint()
                        onPaint: {
                            const c=getContext("2d"), w=width, h=height
                            c.reset()
                            c.beginPath()
                            c.moveTo(1,13); c.lineTo(13,1); c.lineTo(w-13,1); c.lineTo(w-1,13)
                            c.lineTo(w-1,h-13); c.lineTo(w-13,h-1); c.lineTo(13,h-1); c.lineTo(1,h-13)
                            c.closePath()
                            const base=c.createLinearGradient(0,0,0,h)
                            base.addColorStop(0,Qt.lighter(surface,1.12))
                            base.addColorStop(0.48,Qt.darker(surface,1.13))
                            base.addColorStop(1,Qt.darker(surface,1.38))
                            c.fillStyle=base; c.fill()
                            if(needsInput) {
                                // 两端和下沿连成常亮的金色切角，正文背后保留暗底。上沿让给场地时点光条。
                                c.save()
                                c.clip()
                                const glow=c.createLinearGradient(0,h,0,0)
                                glow.addColorStop(0,"#ccffa32e")
                                glow.addColorStop(0.10,"#56ff9d25")
                                glow.addColorStop(0.38,"#15ff9820")
                                glow.addColorStop(0.85,"#00ff9820")
                                c.fillStyle=glow; c.fillRect(0,0,w,h)
                                const reach=Math.min(w/5,240)
                                const edge=c.createLinearGradient(0,0,reach,0)
                                edge.addColorStop(0,"#b8ffad32")
                                edge.addColorStop(0.16,"#53ff9f22")
                                edge.addColorStop(1,"#00ff9820")
                                c.fillStyle=edge
                                c.fillRect(0,0,reach,h)
                                c.translate(w,0); c.scale(-1,1)
                                c.fillRect(0,0,reach,h)
                                c.restore()
                                c.strokeStyle="#ffcd6a"; c.lineWidth=1.5; c.stroke()
                                c.beginPath()
                                c.moveTo(13,3); c.lineTo(3,13); c.lineTo(3,h-13); c.lineTo(13,h-3)
                                c.lineTo(w-13,h-3); c.lineTo(w-3,h-13); c.lineTo(w-3,13); c.lineTo(w-13,3)
                                c.strokeStyle="#ffb638"; c.lineWidth=5; c.stroke()
                                c.strokeStyle="#fff3bb"; c.lineWidth=2; c.stroke()
                                return
                            }
                            c.lineWidth=1; c.strokeStyle="#655e86b3"; c.stroke()
                            // 只照亮两端，不在场地分界线下方再叠一道亮边。
                            for(let i=0;i<2;++i) {
                                c.save()
                                if(i) { c.translate(w,0); c.scale(-1,1) }
                                const edge=c.createLinearGradient(0,0,Math.min(w/4,220),0)
                                edge.addColorStop(0,"#9494d8f5")
                                edge.addColorStop(1,"#0094d8f5")
                                c.strokeStyle=edge; c.lineWidth=1.5
                                c.beginPath()
                                c.moveTo(220,1); c.lineTo(13,1); c.lineTo(1,13)
                                c.lineTo(1,h-13); c.lineTo(13,h-1); c.lineTo(220,h-1)
                                c.stroke()
                                c.restore()
                            }
                        }
                    }
                    // 操作紧跟最新环，临时文字独占底栏，播报宽度不参与连锁排版。
                    Item {
                        id: responseDock
                        objectName: "responseDock"
                        // 询问接替阶段播报，查看卡堆时完整让出可用宽度。
                        readonly property real actionWidth: responseDialog.docked && responseDialog.visible ? responseDialog.width
                            : sideWaiting.visible ? Math.ceil(sideWaiting.width*sideWaiting.scale)
                            : duelInteraction.responseWidth
                        width: duelInteraction.trayOpen ? 0 : actionWidth || duelAnimations.noticeWidth
                        height: parent.height
                        readonly property bool paired: !duelInteraction.trayOpen && chainStrip.visible && actionWidth>0
                        readonly property real gap: 44
                        readonly property int capacity: Math.max(1,Math.floor((parent.width-actionWidth-gap-20+chainStrip.gap)/166))
                        x: paired ? chainStrip.x+chainStrip.width+gap : (parent.width-width)/2
                    }
                    ChainStrip {
                        id: chainStrip
                        objectName: "chainStrip"
                        x: responseDock.paired ? (parent.width-width-responseDock.gap-responseDock.actionWidth)/2 : 10
                        opacity: duelAnimations.chainOpacity
                        canExpand: duelInteraction.trayOpen && showing
                        onExpansionToggled: duelInteraction.chainExpanded=!duelInteraction.chainExpanded
                        onCanExpandChanged: if(!canExpand) duelInteraction.chainExpanded=false
                        width: canExpand && !duelInteraction.chainExpanded ? 144 : responseDock.paired
                            ? Math.min(responseDock.capacity,rows.length)*166-gap : parent.width - 20
                        anchors.top:parent.top
                        anchors.topMargin:10
                        anchors.bottom:parent.bottom;anchors.bottomMargin:10
                        links: window.chainLinks
                        effectSurface:duelAnimations
                        originFor:event=>{
                            if(event.kind==="showCard"){
                                if(event.card?.location===2){
                                    const point=ownHand.activationPoint(event.card.instance,duelAnimations)
                                        || opponentHand.activationPoint(event.card.instance,duelAnimations,event.handActivation ? event.card.code : 0)
                                    if(point)return point
                                }
                                // 没有可公开定位的实例时，保留大图下沿起点。
                                const center=duelAnimations.presentationCenter
                                const height=event.handActivation ? duelAnimations.handDisplayHeight : duelAnimations.showCardHeight
                                return Qt.point(center.x,center.y+height/2+5)
                            }
                            const from=event.from
                            if(!from || !event.card?.instance || !event.card.code || event.card.faceDown || event.card.viewLocked)return null
                            return [4,8,16,32,64].includes(from.location) ? duelAnimations.activationEdge(from,event.card) : null
                        }
                        playbackRate:window.session.replayMode ? window.session.replaySpeed : 1
                        // 悬停优先。移开时重新读取当前环，不能补播已经结束的发动。
                        onHoveredNumberChanged: if (!hoveredNumber) resumeChain.restart()
                        readonly property string previewKey: !window.readingCard && !readingPanel.hovered
                            && !resumeChain.running && !hoveredNumber && previewLink?.code
                            && !previewLink.solved && !previewLink.negated
                            ? [previewLink.number, previewLink.instance, previewLink.code, previewLink.description, !!previewLink.resolving].join("/") : ""
                        function followEffect() {
                            if (previewKey) client.inspectEffect(previewLink)
                        }
                        onPreviewKeyChanged: Qt.callLater(followEffect)
                    }
                }
            }
            // 窗口只占用玩家信息和时点之间的空隙，左右各留一条可见的光带。
            Item {
                id: activityPanel
                parent: duelStage
                z: 7
                anchors.left: parent.left; anchors.right: parent.right
                anchors.leftMargin: 28; anchors.rightMargin: 28
                y: fieldStatus.y + fieldStatus.height + 14
                // 固定留出阶段和可换行的时点文字，切换询问不能挤动记录。
                height: Math.max(0, Math.min(duelStage.height-118,
                    handTimingControls.y-14) - y)
                readonly property real panelWidth: Math.floor(Math.min(window.replayLayout ? Math.max(240,window.sidePanelWidth) : window.sidePanelWidth,
                    Math.max(duelStage.minimumPanel, (width-1000*duelStage.sceneScale)/2-10)))
                readonly property real slide: 120*(1-homeTransition.panels)+(panelWidth+30)*duelField.spreadProgress
                visible: !window.videoRendering && !window.preparingPractice && duelField.spreadProgress<1
                    && !deckEditorDialog.visible
                enabled: duelField.spreadProgress===0
                opacity: homeTransition.panels*(1-duelField.spreadProgress)
                ColumnLayout {
                    x: -activityPanel.slide
                    width: activityPanel.panelWidth; height: parent.height
                    spacing: 6
                    ColumnLayout {
                        objectName: "duelInformationPanel"
                        visible: !client.liveMode && !window.replayLayout
                        Layout.fillWidth: true
                        Layout.fillHeight: false
                        Layout.maximumHeight: implicitHeight
                        spacing: 3
                        RowLayout {
                            objectName: "duelActionRow"
                            parent: duelStage
                            visible: !window.preparingPractice && (client.liveMode || window.replayLayout)
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 8
                            height: 32
                            width: Math.min(implicitWidth, Math.max(0, duelStage.width - 2 * (fieldStatus.playerWidth + 18)))
                            z: 6
                            spacing: 4
                            Label {
                                objectName: "duelStatusText"
                                visible: text.length > 0
                                Layout.fillWidth: true; Layout.minimumWidth: 0
                                readonly property string failure: client.error || client.engine.error
                                    || (window.session.inDuel || window.session.replayMode ? window.session.error : "")
                                text: failure
                                color: Theme.error
                                textFormat: Text.PlainText; font.pixelSize: 12
                                elide: Text.ElideRight; maximumLineCount: 1
                                HoverHandler { id: statusHover }
                                ToolTip.visible: truncated && statusHover.hovered
                                ToolTip.text: text
                            }
                        }
                        Label { visible: !client.liveMode && !client.homeMode; text: client.liveMode ? window.session.status : client.selecting ? "选择手牌  ·  " + client.selectedCount + " / 2" : "选卡交互"; color: Theme.own; font.weight: Font.DemiBold }
                        Label {
                            Layout.fillWidth: true
                            visible: !client.liveMode && !client.homeMode
                            text: client.error || client.engine.error || client.feedback
                            maximumLineCount: 1; elide: Text.ElideRight
                            wrapMode: Text.Wrap
                            color: Theme.secondary
                            font.pixelSize: 12
                        }
                        Flow {
                            Layout.fillWidth: true; spacing: 4
                            visible: !client.liveMode && !client.homeMode
                            OperationButton {
                                objectName: "beginSelectionButton"
                                visible: !client.selecting
                                text: "体验选卡"; primary: true
                                enabled: client.cardCount > 0
                                onClicked: client.beginSelection()
                            }
                            OperationButton {
                                objectName: "confirmSelectionButton"
                                visible: client.selecting
                                text: "确认选择"; primary: true
                                enabled: client.canConfirm
                                onClicked: client.confirmSelection()
                            }
                            OperationButton {
                                visible: client.selecting
                                text: "取消"
                                onClicked: client.cancelSelection()
                            }
                        }
                    }
                    DuelHistory {
                        objectName: "duelHistory"
                        readOnly: window.videoRendering
                        Layout.fillWidth: true; Layout.fillHeight: true
                        messages: window.session.historyGroups
                        onExpand: duelLogDialog.open()
                    }
                }
                Item {
                    x: parent.width-width+activityPanel.slide
                    width: activityPanel.panelWidth; height: parent.height
                    ReplayPanel {
                        objectName: "replayPanel"
                        anchors.fill: parent
                        visible: window.replayLayout && !window.videoRendering
                        exporter: window.videoExport
                        session: window.session
                    }
                    PracticePanel {
                        width: parent.width
                        visible: window.practiceLayout
                        blocked: duelAnimations.exitingPractice || duelAnimations.presentationBusy
                        onSaveRequested: replayDialog.show(true)
                        onEditRequested: practiceOpening.open()
                        onExitRequested: duelAnimations.collectPractice(window.scene,client.deckEditor.data)
                    }
                    ChatPanel {
                        objectName: "chatPanel"
                        anchors.fill: parent
                        visible: !window.replayLayout && !window.practiceLayout
                        contentScale: window.sizes.chat / 100
                        session: window.session
                    }
                }
            }
        }

    }

    DuelAnimations {
        id: duelAnimations; objectName: "duelAnimations"
        entryProgress: homeTransition.retracting ? 0 : homeTransition.entryProgress
        opacity: homeTransition.hands
        anchors.fill: parent; z: 50
        presentationCenter: workspace.fieldCenter
        lifeBusy: fieldStatus.lifeBusy
        noticeHost: window.preparingPractice || window.videoRendering ? null : responseDock
        centerOccupied: duelInteraction.promptOpen || duelInteraction.promptRequested || responseDialog.visible || sideWaiting.visible
            || duelResult.visible || surrenderDialog.visible || duelLogDialog.visible || homeCardSearch.visible || seriesDialog.visible
        onPhaseStarted: (duration,tint) => duelField.showPhase(duration,tint)
        onPracticeCollected:homeTransition.finishPractice()
        onSideCollected:{
            // 换备时若离房，回程镜头也从已经收好的牌桌开始。
            homeTransition.displayedScene=intermission.openingScene
            intermission.idle=true
            if(window.session.siding && !window.session.sideSubmitted)deckEditorDialog.open()
        }
        onTransitionBusyChanged:window.session.setAnimationBusy(transitionBusy)
        locate: (location, motion) => {
            if(location.location!==2)return duelField.pointFor(location,duelAnimations)
            // 直击事件用受击方手牌区代表玩家，不能按手牌序号取第一张牌。
            if(motion==="attack") {
                const table=duelField.tableSurface
                const edge=table.mapToItem(duelAnimations,table.width/2,location.player ? 0 : table.height)
                return Geometry.rectangle(edge.x,edge.y,0,0,0)
            }
            return (location.player===0 ? ownHand : opponentHand).pointFor(location.sequence,duelAnimations,location.count)
        }
        Item {
            id:pileCounterLayer;objectName:"pileCounterLayer";clip:duelStage.clip
            z:duelAnimations.collecting ? 20 : -2
            readonly property point stageOrigin:{
                // 计数层和牌桌共用 workspace 的缩放。直接用各级布局的位移计算裁切原点，
                // 让左右栏改变位置时也能更新，不依赖编译器可能省略的无用属性读取。
                let left=0, top=0
                for(let node=duelStage;node && node!==workspace;node=node.parent) {
                    left+=node.x
                    top+=node.y
                }
                return Qt.point(left,top)
            }
            x:stageOrigin.x;y:stageOrigin.y;width:duelStage.width;height:duelStage.height
            // 计数层与牌桌同步裁切，计数平面跟随相机居中、开盒平移和缩放。
            Item {
                x:tabletopRig.x; y:tabletopRig.y
                width:tabletopRig.width; height:tabletopRig.height
                scale:tabletopRig.scale
                transform:Translate {x:tableTranslation.x; y:tableTranslation.y}
                Item {
                    id: counterSurface
                    x:duelField.x; y:duelField.y
                    width:duelField.width; height:duelField.height
                }
            }
        }
        Connections {
            target: window.session
            function onAnimationRequested(event) {
                // 分享视频只在真正结束对局时短暂显示胜负，不把底栏播报移到牌桌中央。
                if (window.videoRendering && event.kind==="banner" && !(event.resetOverlays && window.session.info.finished))return
                if (event.kind === "life" || event.kind === "lifeSet") fieldStatus.playLife(event)
                else {
                    if(!window.videoRendering && (event.kind==="chainSolve" || event.style==="negate" || (event.style==="activate" && event.number)))
                        chainStrip.pulse(event)
                    duelAnimations.play(event)
                }
            }
            function resetPresentation() {
                window.pinnedDetail=null
                duelField.clearPhase()
                chainStrip.resetPulse()
                fieldStatus.resetLife()
                duelAnimations.clear()
            }
            function onChanged() { if(!window.session.active) resetPresentation() }
            function onReplayReset() {
                if (homeTransition.entering) homeTransition.finishEntry()
                // 跳转或离开对局会重建卡片，旧委托销毁时未必收到鼠标移出。
                client.hoveredInstance = 0
                resetPresentation()
            }
        }
    }
    CardReferenceDialog {
        id: cardReference
        presentationCenter: workspace.dialogCenter
    }
    MyCardDialog {
        id:mycardDialog;presentationCenter:workspace.dialogCenter;avatarLookupEnabled:window.avatarLookupEnabled
    }
    ConnectionDialog { id: connectionDialog; presentationCenter: workspace.dialogCenter }
    AnimatedDialog {
        id:soundSettings;objectName:"soundSettings"
        presentationCenter:workspace.dialogCenter;title:"音效方案"
        width:466;height:270;modal:true;rightClickEnabled:true;onRightClicked:close()
        ColumnLayout {
            anchors.fill:parent;spacing:10
            RowLayout {
                Layout.fillWidth:true
                Repeater {
                    model:[["original","原版"],["voice","个人配音"],["star","个人配音＋星海"]]
                    UiButton {
                        required property var modelData
                        objectName:"soundMode-"+modelData[0];text:modelData[1]
                        Layout.fillWidth:true;Layout.preferredHeight:38
                        primary:client.soundMode===modelData[0]
                        enabled:modelData[0]==="original" || (modelData[0]==="voice"?client.hasVoice:client.hasStar)
                        onClicked:client.soundMode=modelData[0]
                    }
                }
            }
            Label {
                Layout.fillWidth:true;color:Theme.muted;wrapMode:Text.Wrap
                text:!client.hasVoice?"尚未安装本地配音包。":client.soundMode==="star"?
                     "通常召唤、效果发动和无效叠加星海音效，其余使用个人配音。":
                     client.soundMode==="voice"?"使用本机配音，缺少的动作沿用原版。":"使用原版音效，保留已安装的个人配音。"
            }
            RowLayout {
                Label {text:"试听";color:Theme.text}
                Repeater {
                    model:[["summon","通常召唤"],["activate","效果发动"],["negate","无效"]]
                    UiButton {
                        required property var modelData
                        objectName:"preview-"+modelData[0];text:"▶ "+modelData[1]
                        Layout.fillWidth:true;onClicked:client.playUiSound(modelData[0])
                    }
                }
            }
            IconAction {objectName:"soundDone";symbol:"close";parent:soundSettings.header;anchors.right:parent.right;anchors.rightMargin:8;y:5;text:"关闭";onClicked:soundSettings.close()}
        }
    }
    AnimatedDialog {
        id: duelLogDialog; objectName: "duelLogDialog"
        presentationCenter: workspace.dialogCenter; title: "对局记录"
        width: Math.min(680, workspace.width - 64); height: Math.min(570, workspace.height - 80)
        modal: true; rightClickEnabled: true; onRightClicked: close()
        ColumnLayout {
            anchors.fill: parent; spacing: 8
            RowLayout {
                id: turns
                objectName: "logTurnPicker"
                Layout.fillWidth: true
                spacing: 6
                visible: count>1
                readonly property int count: model.length
                readonly property var model: {
                    const list=[]
                    if(duelLogDialog.visible)duelLogList.journal.forEach((entry,index)=>{
                        if(entry.kind==="turn")list.push({game:entry.game,turn:entry.turn,index})
                    })
                    return list
                }
                readonly property bool multiGame: count>1 && model[0].game!==model[count-1].game
                // 每组最多十回合，常见短局直接点数字。长局翻页只浏览编号，不移动记录。
                property int page: 0
                property int selected: -1
                readonly property int lastPage: Math.max(0,Math.ceil(count/10)-1)
                function followReading() {
                    const top=duelLogList.readingIndex
                    let i=model.length-1
                    if(top>=0)while(i>0 && model[i].index>top)--i
                    selected=i
                    page=Math.max(0,Math.floor(i/10))
                }
                onModelChanged: followReading()
                signal activated(int index)
                onActivated: index => {
                    if(!model[index])return
                    selected=index
                    page=Math.floor(index/10)
                    const start=model[index].index
                    if(index===model.length-1) {
                        // 末回合能整段显示时直接贴底，避免变高行跳转使用估算的滚动范围。
                        duelLogList.showLatest()
                        const first=duelLogList.itemAtIndex(start)
                        if(first && first.y>=duelLogList.contentY)return
                    }
                    duelLogList.positionViewAtIndex(start,ListView.Beginning)
                    duelLogList.savePosition()
                }
                Label { text:"回合";color:Theme.secondary; font.pixelSize:14; Layout.rightMargin:6 }
                IconAction {
                    objectName:"previousTurnPage";visible:turns.lastPage>0
                    symbol:"back";text:"前十回合";enabled:turns.page>0
                    onClicked:--turns.page
                }
                Repeater {
                    model: Math.max(0,Math.min(10,turns.count-10*turns.page))
                    AbstractButton {
                        id: turnButton
                        required property int index
                        readonly property int targetIndex: turns.page*10+index
                        readonly property var modelData: turns.model[targetIndex] || ({game:1,turn:0})
                        objectName: "logTurn-"+(targetIndex+1)
                        text: (turns.multiGame ? modelData.game+"·" : "")+modelData.turn
                        Accessible.name:"第 "+modelData.game+" 局，第 "+modelData.turn+" 回合"
                        hoverEnabled:true
                        Layout.preferredWidth:turns.multiGame ? 45 : 40
                        Layout.preferredHeight:32
                        checked: turns.selected===targetIndex
                        contentItem: Text {
                            text:turnButton.text
                            horizontalAlignment:Text.AlignHCenter
                            verticalAlignment:Text.AlignVCenter
                            font.pixelSize:turns.multiGame ? 14 : 16
                            font.weight:turnButton.checked ? Font.Bold : Font.Medium
                            color:turnButton.checked ? Theme.own : turnButton.hovered ? Theme.text : Theme.secondary
                        }
                        background: Rectangle {
                            color:turnButton.down ? Theme.buttonDown : turnButton.hovered ? Theme.buttonHover : "transparent"
                            radius:5
                            Rectangle {
                                anchors.fill:parent
                                visible:turnButton.checked
                                gradient:Gradient {
                                    GradientStop {position:0;color:"#009deafa"}
                                    GradientStop {position:1;color:"#329deafa"}
                                }
                            }
                            Rectangle {
                                anchors.bottom:parent.bottom
                                anchors.horizontalCenter:parent.horizontalCenter
                                width:parent.width+(turnButton.checked ? -8 : 6)
                                height:turnButton.checked ? 2 : 1
                                color:turnButton.checked ? Theme.own : Theme.borderSoft
                            }
                        }
                        onClicked:turns.activated(targetIndex)
                    }
                }
                IconAction {
                    objectName:"nextTurnPage";visible:turns.lastPage>0
                    symbol:"forward";text:"后十回合";enabled:turns.page<turns.lastPage
                    onClicked:++turns.page
                }
                Item { Layout.fillWidth:true }
            }
            HistoryList {
                id: duelLogList; objectName: "duelLogList"
                onMovementEnded: Qt.callLater(turns.followReading)
                Layout.fillWidth: true; Layout.fillHeight: true
                journal: duelLogDialog.visible ? window.session.duelHistory : []
                delegate: HistoryEntry { expanded: true }
                Label { anchors.centerIn: parent; visible: duelLogList.count===0; text: "暂无记录"; color: Theme.muted }
            }
        }
        IconAction {
            parent: duelLogDialog.header; anchors.right: parent.right; anchors.rightMargin: 7
            anchors.verticalCenter: parent.verticalCenter
            objectName: "duelLogCloseButton"; symbol: "close"; text: "关闭"; onClicked: duelLogDialog.close()
        }
        IconAction {
            parent: duelLogDialog.header
            anchors.right: parent.right; anchors.rightMargin: 42
            anchors.verticalCenter: parent.verticalCenter
            symbol: "latest"; text: "回到最新记录"; visible: !duelLogList.atYEnd && duelLogList.count>0
            onClicked: {duelLogList.showLatest(); turns.followReading()}
        }
        onOpened: duelLogList.showLatest()
    }
    ReplayLibrary {
        id: replayLibrary
        exporter: window.videoExport
        onResourcesRequested:sky.configureResources()
        onClosed:if(window.session.replayMode)replayKeys.forceActiveFocus()
        readonly property bool returning: restorePlayback && !window.session.active && !homeTransition.moving && !client.engine.busy && !visible
        onReturningChanged:if(returning)Qt.callLater(function(){if(returning)open()})
        presentationCenter: workspace.dialogCenter
        onSaveRequested: replayDialog.show(false)
        onDeckRequested: deckEditorDialog.open()
    }
    Connections {
        target: client
        function onLibraryWarning(message) { libraryWarningText.text=message; libraryWarning.open() }
    }
    AnimatedDialog {
        id: libraryWarning; presentationCenter: workspace.dialogCenter; modal: true; width: 450; title: "未能保存本地副本"
        objectName: "libraryWarning"
        ColumnLayout {
            anchors.fill: parent; spacing: 18
            Label { id: libraryWarningText; Layout.fillWidth: true; textFormat: Text.PlainText; color: Theme.text; wrapMode: Text.Wrap }
            UiButton { Layout.alignment: Qt.AlignRight; text: "确定"; primary: true; implicitWidth: 88; onClicked: libraryWarning.accept() }
        }
    }
    // 全屏组卡保持原有倍率。投影展开期间首页本身不变焦，局间换备仍嵌在牌桌内。
    Item {
        id: editorLayer
        z: 110
        transformOrigin: Item.TopLeft
        scale: Math.min(workspace.width / 1280, workspace.height / 940)
        width: workspace.width / scale
        height: workspace.height / scale
    }
    DeckEditorDialog {
        id: deckEditorDialog
        onSeriesRequested: (name, code) => seriesDialog.lookup(name, code)
        editor: replayLibrary.deckDocument || client.deckEditor
        replayTitle: replayLibrary.deckDocument ? replayLibrary.deckTitle : ""
        onClosed: if (replayLibrary.deckDocument) replayLibrary.open()
        parent: editor.siding ? duelStage : editorLayer
        z: editor.siding ? 30 : 110
    }
    PracticeOpeningDialog {
        id: practiceOpening
        anchors.centerIn: parent
        // 换备占满对局中栏。扣除上下边距、底栏和间距，再换算到首页的坐标。
        readonly property real duelScale: Theme.windowScale(window.width, window.height, Theme.duelSizes)
        readonly property real duelHeight: window.height / duelScale
        height: Math.round((duelHeight - 24 - 10 - window.reserveHeightFor(duelHeight, Theme.duelSizes)) * duelScale / window.uiScale)
    }
    DeckBoxPicker {
        id:practiceDeckPicker;parent:duelStage;sourceBox:practiceStorage;projectionItem:homeProjection
        currentSections:client.deckEditor.sections
        onDeckChosen:file=>{practiceDeckPicker.close();deckEditorDialog.withSavedDraft(()=>client.deckEditor.open(file))}
    }

    AnimatedDialog {
        id: exitDialog; objectName: "exitDialog"; presentationCenter: workspace.dialogCenter; z: 3000
        title: "退出游戏？"; width: 430; modal: true; closePolicy: Popup.NoAutoClose
        rightClickEnabled: true; onRightClicked: close()
        ColumnLayout {
            width: parent.width; spacing: 12
            Label { text: "对局仍在进行，退出会断开连接。"; visible: window.unfinishedDuel; color: Theme.error; Layout.fillWidth: true; wrapMode: Text.Wrap }
            Label { text: window.exitDeck === client.deckEditor ? "卡组有未保存的修改。"
                        : client.deckEditor.hasUnsavedDraft ? "录像卡组和当前卡组均有未保存的修改。" : "录像卡组有未保存的修改。"
                    visible: window.exitDeck.hasUnsavedDraft; color: Theme.text }
            Label { text: window.session.unsavedReplayCount+" 份录像尚未保存。"; visible: window.session.unsavedReplayCount>0; color: Theme.text }
            Label { text: "退出将取消正在导出的视频。"; visible: !!window.videoExport?.busy; color: Theme.error }
            Label { text: "现在可以安全退出。"; visible: !window.unfinishedDuel && !window.exitDeck.hasUnsavedDraft && !window.session.unsavedReplayCount && !window.videoExport?.busy; color: Theme.text }
            Label { text: window.exitDeck.error; visible: !!text; color: Theme.error; Layout.fillWidth: true; wrapMode: Text.Wrap }
            Flow {
                Layout.fillWidth: true; spacing: 6
                UiButton {
                    text: window.exitDeck === client.deckEditor ? "保存卡组" : "保存录像卡组"; visible: window.exitDeck.hasUnsavedDraft
                    onClicked: {
                        if(String(window.exitDeck.draftFile).length)window.exitDeck.saveDraft(window.exitDeck.draftFile)
                        else exitDeckSaveFile.open()
                    }
                }
                UiButton { objectName: "exitSaveReplay"; text: "保存录像"; visible: window.session.unsavedReplayCount>0; onClicked: replayDialog.show(false) }
            }
            RowLayout {
                Layout.fillWidth: true
                IconAction { objectName: "exitCancelButton"; symbol: "back"; text: "返回"; caption: true; primary: true; onClicked: exitDialog.close() }
                Item { Layout.fillWidth: true }
                UiButton { text: "退出"; onClicked: {window.exitApproved=true;window.close()} }
            }
        }
    }
    FileDialog {
        id: exitDeckSaveFile; title: "保存卡组"; currentFolder:client.deckDirectory; fileMode: FileDialog.SaveFile; defaultSuffix: "ydk"; nameFilters: ["YGOPro 卡组 (*.ydk)"]
        onAccepted: window.exitDeck.saveDraft(selectedFile)
    }
    ReplaySaveDialog {
        id: replayDialog
        presentationCenter: workspace.dialogCenter
    }
    AnimatedDialog {
        id: surrenderDialog; objectName: "surrenderDialog"; presentationCenter: workspace.dialogCenter; width: 320; title: "确认投降？"
        modal: true; closePolicy: Popup.NoAutoClose; rightClickEnabled: true; onRightClicked: close()
        ColumnLayout {
            width: parent.width
            Label { text: "投降将结束本局对战。"; color: Theme.text }
            RowLayout {
                UiButton { objectName: "cancelSurrenderButton"; text: "继续对战"; onClicked: surrenderDialog.close() }
                UiButton { text: "投降"; onClicked: { window.session.surrender(); surrenderDialog.close() } }
            }
        }
    }
    DuelInteraction {
        opacity: homeTransition.hands
        id: duelInteraction; objectName: "duelInteraction"; anchors.fill: parent; z: 100
        sizes: window.sizes
        playField:duelField
        stage:duelStage
        cueCenter:duelField.presentationCenterFor(duelStage)
        cellWidth:128*duelField.fitScale*duelField.depthScale(360)
        extraOccupied:(window.scene.extraMonsters || []).some(c=>!!c.instance)
        phaseName: intermission.idle ? "" : window.session.info.phaseName || ""
        clockWidth:Math.max(160,duelStage.handControlSpace-24)
        showSignal:!window.preparingPractice && !window.replayLayout && (window.session.practiceMode || (!window.session.observer && window.session.inDuel)) && !window.session.info.finished
        waiting:!!window.session.info.waiting
        presentationCenter: workspace.fieldCenter
        trayHost: reserve
        responseHost: responseDock
        edgeHost: fieldEdges
        chainInset: chainStrip.visible ? chainStrip.width + 20 : 0
        targetHints: duelAnimations.targetHints
        ownExtraCards: window.scene.ownExtra || []
        handCardHeight: ownHand.heightFor(ownHand.cards.length)
    }
    MouseArea {
        anchors.fill:parent;z:2000
        visible:duelAnimations.collecting || homeTransition.departing
        acceptedButtons:Qt.AllButtons;onWheel:wheel=>wheel.accepted=true
    }
    MouseArea {
        anchors.fill:parent;z:101;enabled:!deckEditorDialog.visible
        acceptedButtons: Qt.RightButton
        onClicked: {
            if(practiceDeckPicker.visible)practiceDeckPicker.close()
            else if(!duelInteraction.promptOpen && responseDialog.visible && responseDialog.rightClickEnabled)responseDialog.rightClicked()
            else duelInteraction.cancelOrFinish()
        }
    }
    ResponseDialog {
        autoOpen: !duelInteraction.handlesRequest
        id: responseDialog
        docked: !window.preparingPractice
        covered: docked && duelInteraction.trayOpen
        parent: docked ? responseDock : workspace
        dockWidth: reserve.width - (chainStrip.showing ? 228 : 36)
        presentationCenter: docked ? Qt.point(parent.width/2,parent.height/2) : workspace.fieldCenter
    }
    FolderDialog {
        id: folderDialog
        title: "选择 YGOPro 资源目录"
        onAccepted: client.loadData(selectedFolder)
    }
    SeriesDialog {
        id: homeCardSearch
        objectName: "homeCardSearch"
        searchable: true
        title: "卡片查询"
        presentationCenter: workspace.dialogCenter
        onSeriesRequested: (name, code) => seriesDialog.lookup(name, code)
    }
    SeriesDialog {
        id: seriesDialog
        presentationCenter: window.preparingPractice ? workspace.dialogCenter : workspace.fieldCenter
    }
    DuelResultDialog {
        id: duelResult
        session: window.session
        presentationCenter: workspace.fieldCenter
    }
    }
}
