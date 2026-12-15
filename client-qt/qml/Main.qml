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
    readonly property var scene: homeTransition.displayedScene
    readonly property var session: client.session
    property bool avatarLookupEnabled: true
    property bool exitApproved: false
    readonly property bool preparingPractice: !homeTransition.departing
        && (homeTransition.staged || homeTransition.retracting || (client.homeMode && !session.active))
    readonly property real homeOpacity: (1 - practiceDeckPicker.zoom) * (homeTransition.moving ? homeTransition.header : 1)
    readonly property bool homeInput: !practiceDeckPicker.visible && !session.active
    readonly property bool replayLayout: session.replayMode || (homeTransition.departing && homeTransition.wasReplay)
    readonly property bool practiceLayout: session.practiceMode || (homeTransition.departing && homeTransition.collected)
    function editHomeDeck() {
        client.engine.stopPractice()
        deckEditorDialog.open()
    }
    readonly property bool unfinishedDuel: !session.practiceMode && !session.observer && !session.replayMode && (session.siding || (session.inDuel && !session.info.finished))
    onClosing: event => {
        if(!exitApproved && (client.deckEditor.hasUnsavedDraft || session.unsavedReplayCount>0 || unfinishedDuel)) {
            event.accepted=false
            exitDialog.open()
        }
    }
    // 首页和对局各自取值，录像沿用对局。组卡有独立的布局空间。
    property var sizes: preparingPractice ? Theme.homeSizes : Theme.duelSizes
    readonly property real uiScale: Theme.windowScale(width, height, sizes)
    readonly property int reserveHeight: {
        const base = 184 + Math.round(Math.min(24, Math.max(0, (workspace.height - 760) * 0.04)))
        return Math.round(base * sizes.bottom / 100)
    }
    readonly property var chainLinks: session.active ? session.info.chainLinks || [] : []
    property Item readingCard: null
    function trackReading(item, reading) {
        if (reading) readingCard = item
        else if (readingCard === item) readingCard = null
    }
    readonly property var tracedLink: chainStrip.hoveredNumber
        ? chainLinks.find(link=>link.number===chainStrip.hoveredNumber) || null : null
    // 只从当前目标反查来源，场地与侧栏共用同一拍。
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
    // 沿用侧栏卡图的尺寸，按叠放后的实际宽度收窄两侧，录像控制保留最小宽度。
    readonly property real sideCardHeight: Math.max(32, Math.min(
        Math.max(40, workspace.width * 0.034) * 254 / 177,
        (duelBody.height - (replayLayout ? 480 : 380)) / 5.6,
        duelStage.heightScale * 96))
    readonly property int sidePanelWidth: Math.max(replayLayout ? 210 : 196,
        Math.ceil(sideCardHeight * 177 / 254 * Geometry.sideRowSpan + 2 * Geometry.sidePadding))

    component SideZone: ZonePanel {
        Layout.fillWidth: true
        Layout.preferredHeight: implicitHeight; Layout.minimumHeight: implicitHeight; Layout.maximumHeight: implicitHeight
        compact: true
        cardHeight: window.sideCardHeight
        movingInstances: duelAnimations.movingInstances
        targetHints: duelAnimations.targetHints
        interaction: duelInteraction
        onCardActivated: (instance, anchor) => { client.activateCard(instance); duelInteraction.activateCard(instance, anchor) }
    }

    component ActionButton: UiButton {
        onPressed: client.playUiSound("button")
    }

    component OperationButton: ActionButton { leftPadding: 8; rightPadding: 8 }
    component ReplayButton: UiButton {
        Layout.fillWidth: true; Layout.preferredWidth: 1; Layout.minimumWidth: 0
        Layout.preferredHeight: 32; font.pixelSize: 12
        leftPadding: 4; rightPadding: 4
    }

    Item {
    id: workspace
    objectName: "workspace"
    transformOrigin: Item.TopLeft
    scale: window.uiScale
    width: window.width / scale
    height: window.height / scale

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
        anchors.fill: parent
        // 从投影展开时保留背景，进入编辑后整页替换，避免操作穿透到对局。
        enabled: deckEditorDialog.parent !== editorLayer || !deckEditorDialog.visible
        visible: enabled || deckEditorDialog.reveal < 1
        anchors.margins: 12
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

        RowLayout {
            id: duelBody
            Layout.fillWidth: true; Layout.fillHeight: true; spacing: 10
            ColumnLayout {
                visible: !window.preparingPractice
                opacity: homeTransition.panels
                transform: Translate { x: -120 * (1 - homeTransition.panels) }
                Layout.minimumWidth: window.sidePanelWidth
                Layout.maximumWidth: window.sidePanelWidth
                Layout.fillHeight: true; spacing: 6
                CardInformationPanel {
                    objectName: "cardInformationPanel"
                    Layout.fillWidth: true; Layout.fillHeight: true
                    Layout.minimumHeight: 0
                    inSidebar: true
                    effectPixelSize: Math.round(18 * window.sizes.effect / 100)
                    effectLink: chainStrip.previewLink
                    card: window.preparingPractice && !client.detail.name
                        ? (client.deckEditor.sections[0].cards[0] || ({})) : client.detail
                }
                SideZone {
                    id: opponentGravePanel
                    opponent: true
                    objectName: "opponentGravePanel"
                    title: "对方墓地"; visibleRows: 3
                    cards: window.scene.opponentGrave || []
                }
                SideZone {
                    id: opponentBanishedPanel
                    opponent: true
                    objectName: "opponentBanishedPanel"
                    title: "对方除外"; visibleRows: 2
                    cards: window.scene.opponentBanished || []
                }
            }
            ColumnLayout {
                Layout.fillWidth: true; Layout.fillHeight: true; spacing: 10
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
                    function topSpace(h) { return 24 + Math.max(24, Math.min(48, h * 0.055)) }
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
                    readonly property real sceneScale: scaleFor(width, height)
                    // 首页整张牌桌使用同一相机，场地、卡堆、翻盖共用投影。
                    readonly property real playHeight:height-window.reserveHeight-10
                    readonly property real playScale:Math.min((width-2*window.sidePanelWidth-32)/1000,
                        (playHeight-36-Math.max(24,Math.min(48,playHeight*0.055)))/scaleHeight)
                    Rectangle {
                        anchors.fill: parent
                        visible: !window.preparingPractice
                        opacity: homeTransition.panels
                        radius: 16; border.color: Theme.border
                        gradient: Gradient {
                            GradientStop { position: 0; color: Theme.stageTop }
                            GradientStop { position: 0.55; color: Theme.stageMiddle }
                            GradientStop { position: 1; color: Theme.stageBottom }
                        }
                    }
                    // 进场前半段的牌桌宽于最终中栏，不可被两侧裁掉。
                    clip: !homeTransition.moving
                    HomeHeader {
                        objectName: "homeHeader"
                        visible: window.preparingPractice && opacity > 0
                        opacity: window.homeOpacity
                        enabled: window.homeInput
                        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                        anchors.leftMargin: 24; anchors.rightMargin: 24; anchors.topMargin: 19
                        height: 42; z: 8
                        replayEnabled: !client.engine.busy && !client.mycard.busy
                        onEditRequested: window.editHomeDeck()
                        onReplayRequested: replayLibrary.open()
                        onMenuRequested: button => mainMenu.popup(button, button.width - mainMenu.width, button.height + 5)
                    }
                    Label {
                        anchors.horizontalCenter:parent.horizontalCenter
                        anchors.bottom:practiceActions.top;anchors.bottomMargin:4
                        visible:window.preparingPractice && text.length>0;z:8
                        text:client.engine.error || (client.engine.busy?client.engine.status:"")
                        color:client.engine.error?Theme.error:Theme.text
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
                        readonly property real closedAvailable:Math.max(100,(closedSourceY-Math.max(36,65*duelStage.sceneScale)-fieldStatus.height-34)*1.12)
                        // 满卡组反算卡高会有浮点误差，给顶部 20 像素安全区留一像素余量。
                        readonly property real closedMaximum:Math.max(100,closedBottom-Math.max(21,duelStage.height*0.03))
                        property point lightSource:Qt.point(0,0)
                        beamLength:Math.max(0,lightSource.y-y-height)
                        sourceX:lightSource.x-x
                        availableHeight:blend(closedAvailable,practiceDeckPicker.projectionSpace)
                        maximumHeight:blend(closedMaximum,practiceDeckPicker.projectionSpace)
                        maximumWidth:blend(Math.min(470,duelStage.width*0.46),Math.min(620,duelStage.width*0.72))
                        // 先求两端尺寸再插值；逐帧对约束取最小值会换挡，导致顶部先上后下。
                        unit:blend(unitForSize(Math.min(470,duelStage.width*0.46),closedAvailable,closedMaximum),
                                   unitForSize(Math.min(620,duelStage.width*0.72),practiceDeckPicker.projectionSpace,practiceDeckPicker.projectionSpace))
                        anchors.horizontalCenter:parent.horizontalCenter
                        anchors.alignWhenCentered:false
                        y:blend(closedBottom,practiceDeckPicker.projectionBottom)-height
                        visible:window.preparingPractice && opacity>0
                        property real editorOpacity:deckEditorDialog.visible?0:1
                        Behavior on editorOpacity {NumberAnimation {duration:180}}
                        opacity:editorOpacity * (homeTransition.moving ? 1-homeTransition.pack : 1)
                        cameraTravel:4*progress*(1-progress)
                        // 投影从盒背的实际出光点展开，光束与卡表始终相连。
                        transform: Scale {
                            origin.x: homeProjection.sourceX
                            origin.y: homeProjection.height + homeProjection.beamLength
                            xScale: homeTransition.moving ? 1 - 0.68 * homeTransition.pack : 1
                            yScale: xScale
                        }
                        enabled:!window.session.active && !client.engine.busy && !client.mycard.busy && !deckEditorDialog.visible && !loading
                            && (!practiceDeckPicker.visible || practiceDeckPicker.opened)
                        onEditRequested:{
                            const file=practiceDeckPicker.opened?practiceDeckPicker.loadedPreviewFile:""
                            const enter=()=>{
                                if(file && String(client.deckEditor.file)!==file && !client.deckEditor.open(file))return
                                deckEditorDialog.openFrom(homeProjection)
                                practiceDeckPicker.close()
                            }
                            if(file && String(client.deckEditor.file)!==file)deckEditorDialog.withSavedDraft(enter)
                            else enter()
                        }
                    }
                    ColumnLayout {
                        transformOrigin: Item.Bottom
                        scale: window.sizes.home / 100
                        id:practiceActions;objectName:"practicePreparation";visible:window.preparingPractice && opacity>0;z:6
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
                        visible:opacity>0
                        enabled:!window.preparingPractice || window.homeInput
                        homeProfile:window.preparingPractice
                        practiceMode:window.practiceLayout
                        accountLoggedIn:client.mycard.loggedIn
                        accountUsername:client.mycard.username
                        onAccountClicked:mycardDialog.openProfile()
                        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                        anchors.leftMargin: window.preparingPractice?24:10; anchors.rightMargin: 10
                        anchors.topMargin: window.preparingPractice?74:8; z: 5
                        info: window.session.info; live: client.liveMode
                        ownHandCount: (window.scene.ownHand || []).length
                        opponentHandCount: (window.scene.opponentHand || []).length
                        avatarLookupEnabled: window.avatarLookupEnabled
                        homeScale: window.sizes.hud / Theme.homeSizes.hud
                        targetPlayerHeight: window.sizes.hud / 100 * (window.preparingPractice
                            ? duelStage.opponentHandSize * duelStage.playScale : opponentHand.heightFor(opponentHand.cards.length))
                    }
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
                            y: tabletopRig.blend > 0
                                ? (tabletopRig.homeCenterY/window.uiScale - pileCounterLayer.stageOrigin.y - tabletopRig.y - tabletopRig.height/2) * tabletopRig.blend
                                : -(window.preparingPractice ? tabletopRig.homeLift*duelStage.sceneScale*(1-practiceDeckPicker.zoom) : 0)
                                  + practiceDeckPicker.zoom*(duelStage.height*0.78-tabletopRig.y-tabletopRig.height/2-(tabletopRig.boxAnchor.y-tabletopRig.height/2)*tabletopRig.scale)
                        }
                        width: parent.width - 12; height: duelStage.sceneHeight * duelStage.sceneScale
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: duelStage.handTopSpace / 2
                        FieldRow {
                            id: opponentHand; objectName: "opponentHandRow"
                            opacity: homeTransition.hands
                            transform: Translate { y: -48 * (1 - homeTransition.hands) }
                            visible: !window.preparingPractice
                            width: parent.width; height: duelStage.opponentHandSize * duelStage.sceneScale; z: 2
                            // 对齐逻辑平面 y=10 的场地外边缘，仅移动手牌，不改变场地布局。
                            y: (duelField.projectedHeight * 10 / 720 * duelField.depthScale(10) - 10) * duelStage.sceneScale
                            cards: window.scene.opponentHand || []
                            opponentHand: true
                            activation:duelAnimations.handActivation
                            leftInset: fieldStatus.playerWidth + 18
                            rightInset: fieldStatus.playerWidth + 18
                            movingInstances: duelAnimations.movingInstances
                            targetHints: duelAnimations.targetHints
                            interaction: duelInteraction
                            onCardActivated: (instance, anchor) => { client.activateCard(instance); duelInteraction.activateCard(instance, anchor) }
                        }
                        DuelField {
                            hintedZones: duelAnimations.hintedZones
                            id: duelField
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
                            live: client.liveMode && !window.preparingPractice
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
                            transform: Translate { y: homeTransition.moving ? 260 * homeTransition.tuck * homeTransition.tuck : 0 }
                            deckName:client.deckEditor.title
                            opened:practiceDeckPicker.targetOpen
                            selectionEnabled:practiceDeckPicker.visible;files:practiceDeckPicker.files
                            interactionReady:practiceDeckPicker.opened
                            onPreviewRequested:file=>practiceDeckPicker.preview(file)
                            onPreviewCancelled:file=>practiceDeckPicker.cancelPreview(file)
                            onDeckChosen:file=>practiceDeckPicker.deckChosen(file)
                            enabled:!window.session.active && !client.engine.busy && !client.mycard.busy
                            onClicked:if(!practiceDeckPicker.visible)practiceDeckPicker.open()
                        }
                        FieldRow {
                            id: ownHand
                            objectName: "ownHandRow"
                            opacity: homeTransition.hands
                            transform: Translate { y: 58 * (1 - homeTransition.hands) }
                            width: parent.width; height: duelStage.ownHandSize * duelStage.sceneScale; z: 2
                            y: duelField.y + duelField.height - 35 * duelStage.sceneScale
                            cards: window.scene.ownHand || []
                            // 多手牌只增加相互重叠，始终给两侧提示和操作留出空间。
                            leftInset: duelStage.handControlSpace
                            rightInset: duelStage.handControlSpace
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
                                || connectionDialog.visible || surrenderDialog.visible || duelLogDialog.visible || searchDialog.visible || exitDialog.visible
                        }
                        TimingControls {
                            opacity: homeTransition.hands
                            id: handTimingControls
                            objectName: "handTimingControls"
                            parent: duelStage
                            squareButtons: true; compact: true
                            showSurrender: !window.practiceLayout
                            surrenderEnabled: window.session.inDuel && !window.session.observer && !window.session.info.finished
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
                            visible: !window.preparingPractice && !window.replayLayout && (!client.liveMode || !window.session.observer) && (client.liveMode || client.cardCount > 0)
                            enabled: !client.liveMode || window.session.inDuel
                        }
                    }
                    Row {
                        objectName:"practiceControls";z:6
                        opacity: homeTransition.hands
                        parent:duelStage
                        anchors.right:parent.right;anchors.rightMargin:10
                        anchors.bottom:parent.bottom;anchors.bottomMargin:16+handTimingControls.height
                        height:handTimingControls.buttonHeight
                        spacing:handTimingControls.spacing
                        visible:window.practiceLayout
                        enabled:window.session.practiceMode
                        Repeater {
                            model:[{name:"homeUndo",label:"撤销上一步",icon:"undo"},
                                {name:"practiceSaveReplay",label:"保存录像",icon:"replay-save"},
                                {name:"homeRestart",label:"退出练习",icon:"exit-practice"}]
                            delegate:UiButton {
                                id:practiceButton
                                required property var modelData
                                objectName:modelData.name;text:modelData.label
                                readonly property color accent:modelData.icon==="undo"?Theme.link:modelData.icon==="replay-save"?Theme.own:Theme.opponent
                                readonly property bool available:modelData.icon==="undo"?client.engine.hasPracticeUndo:modelData.icon==="replay-save"?client.engine.hasPracticeReplay:true
                                width:handTimingControls.buttonHeight;height:width
                                Accessible.name:modelData.label
                                enabled:!duelAnimations.exitingPractice && (modelData.icon==="undo" ? client.engine.canUndo && !client.mycard.busy && !duelAnimations.presentationBusy
                                    : modelData.icon==="replay-save" ? client.engine.canSavePractice && !duelAnimations.presentationBusy
                                    : !client.engine.busy && !client.mycard.busy && !duelAnimations.presentationBusy)
                                background:Rectangle {
                                    radius:6
                                    color:practiceButton.available?Qt.tint(Theme.button,Qt.rgba(practiceButton.accent.r,practiceButton.accent.g,practiceButton.accent.b,practiceButton.down?0.3:practiceButton.hovered?0.24:0.12)):Theme.buttonDisabled
                                    border.color:practiceButton.activeFocus?practiceButton.accent:Qt.tint(Theme.borderSoft,Qt.rgba(practiceButton.accent.r,practiceButton.accent.g,practiceButton.accent.b,0.4))
                                }
                                contentItem:Item {
                                    ControlIcon {
                                        anchors.centerIn:parent;width:practiceButton.width*0.62;height:width
                                        kind:practiceButton.modelData.icon;ink:practiceButton.accent
                                        opacity:practiceButton.available?1:0.45
                                    }
                                }
                                ToolTip.visible:hovered;ToolTip.text:modelData.label
                                onClicked:{
                                    if(modelData.icon==="undo")client.engine.undoPractice()
                                    else if(modelData.icon==="replay-save")practiceReplaySaveFile.open()
                                    else duelAnimations.collectPractice(window.scene,client.deckEditor.data)
                                }
                            }
                        }
                    }
                }
                Rectangle {
                    id:reserve
                    objectName: "bottomReserve"
                    opacity: homeTransition.panels
                    transform: Translate { y: 70 * (1 - homeTransition.panels) }
                    visible:!window.preparingPractice
                    Layout.fillWidth: true
                    Layout.preferredHeight: window.reserveHeight
                    Layout.minimumHeight: window.reserveHeight
                    Layout.maximumHeight: window.reserveHeight
                    color: sky.surface; radius: 16; border.color: Theme.border
                    ChainStrip {
                        id: chainStrip
                        objectName: "chainStrip"
                        x:10
                        width:parent.width-20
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
                            if(from.location===32) {
                                const panel=from.player ? opponentBanishedPanel : ownBanishedPanel
                                return panel.activationPoint(event.card.instance,duelAnimations)
                            }
                            // 墓地只用场地牌堆定位，具体发动实例仍由侧栏标出。
                            return [4,8,16].includes(from.location) ? duelAnimations.activationEdge(from,event.card) : null
                        }
                        playbackRate:window.session.replayMode ? window.session.replaySpeed : 1
                        // 悬停优先。移开时重新读取当前环，不能补播已经结束的发动。
                        readonly property string previewKey: !window.readingCard && !hoveredNumber && previewLink?.code
                            && !previewLink.solved && !previewLink.negated
                            ? [previewLink.number, previewLink.instance, previewLink.code, previewLink.description, !!previewLink.resolving].join("/") : ""
                        function followEffect() {
                            if (previewKey) client.inspectEffect(previewLink)
                        }
                        onPreviewKeyChanged: Qt.callLater(followEffect)
                    }
                }
            }
            ColumnLayout {
                visible: !window.preparingPractice
                opacity: homeTransition.panels
                transform: Translate { x: 120 * (1 - homeTransition.panels) }
                Layout.preferredWidth: window.sidePanelWidth
                Layout.minimumWidth: window.sidePanelWidth; Layout.maximumWidth: window.sidePanelWidth
                Layout.fillHeight: true; spacing: 6
                RowLayout {
                    Layout.fillWidth: true
                    ActionButton {
                        objectName: "duelLogButton"
                        text: "对局记录"
                        Layout.fillWidth: true
                        onClicked: duelLogDialog.open()
                    }
                    ActionButton {
                        objectName: "mainMenuButton"
                        text: "菜单"
                        Layout.fillWidth: true
                        onClicked: mainMenu.open()
                        Menu {
                            id: mainMenu
                            objectName: "mainMenu"
                            onAboutToShow: client.playUiSound("menu")
                            x: parent.width - width
                            y: parent.height + 4
                            MenuItem { objectName: "connectButton"; text: "联机"; enabled: !client.mycard.busy; onTriggered: {client.engine.stopPractice();connectionDialog.open()} }
                            MenuItem { objectName: "deckEditorButton"; visible:!window.preparingPractice; text: window.session.siding ? "换备" : "卡组编辑"; enabled: !client.mycard.busy && (!window.session.inDuel || window.session.practiceMode); onTriggered: window.editHomeDeck() }
                            MenuItem { text: "保存录像"; enabled: window.session.replays.length>0; onTriggered: replayDialog.open() }
                            MenuItem { objectName: "replayLibraryButton"; text: "播放录像"; enabled: (!window.session.active || window.session.practiceMode) && !client.engine.busy && !client.mycard.busy; onTriggered: replayLibrary.open() }
                            MenuItem { objectName: "searchButton"; text: "查找卡片"; enabled: client.cardCount>0; onTriggered: searchDialog.open() }
                            MenuItem {objectName:"appearanceMenuItem";text:"外观设置";onTriggered:sky.configure()}
                            MenuItem { text: "本地数据目录"; onTriggered: Qt.openUrlExternally(client.playerDirectory) }
                            MenuItem { text: "资源目录"; enabled: (!window.session.active || window.session.practiceMode) && !client.engine.busy && !client.mycard.busy; onTriggered: {client.engine.stopPractice();folderDialog.open()} }
                        }
                    }
                }
                SideZone {
                    objectName: "opponentExtraPanel"
                    opponent: true
                    title: "对方额外（表侧）"; visibleRows: 1
                    cards: (window.scene.opponentExtra || []).filter(c => c.faceDown === false && c.known === true && c.code > 0)
                }
                SideZone {
                    id: ownBanishedPanel
                    objectName: "ownBanishedPanel"
                    title: "我方除外"; visibleRows: 2
                    cards: window.scene.ownBanished || []
                }
                SideZone {
                    id: ownGravePanel
                    objectName: "ownGravePanel"
                    title: "我方墓地"; visibleRows: 3
                    cards: window.scene.ownGrave || []
                }
                ColumnLayout {
                    objectName: "duelInformationPanel"
                    visible: !client.liveMode || window.replayLayout
                    Layout.fillWidth: true
                    Layout.fillHeight: false
                    Layout.maximumHeight: implicitHeight
                    spacing: 3
                    ColumnLayout {
                        visible:window.replayLayout;Layout.fillWidth:true;spacing:4
                        RowLayout {
                            Layout.fillWidth: true
                            Label {text:"录像回放";color:Theme.own;font.bold:true}
                            Label {
                                Layout.fillWidth: true; horizontalAlignment: Text.AlignRight
                                color: Theme.secondary; font.pixelSize: 12
                                text: window.session.info.turn > 0 ? "第 " + window.session.info.turn + " 回合" : ""
                            }
                        }
                        RowLayout {
                            Layout.fillWidth:true;spacing:4
                            ReplayButton {objectName:"replayPlay";text:window.session.replayPlaying?"暂停":"播放";onClicked:window.session.playReplay(!window.session.replayPlaying)}
                            ReplayButton {objectName:"replayPrevious";text:"上一步";enabled:window.session.replayPosition>1;onClicked:window.session.seekReplay(window.session.replayPosition-1)}
                            ReplayButton {objectName:"replayNext";text:"下一步";enabled:window.session.replayPosition<window.session.replayLength;onClicked:{window.session.playReplay(false);window.session.stepReplay()}}
                        }
                        RowLayout {
                            Layout.fillWidth: true; spacing: 4
                            ReplayButton {
                                objectName: "replayPreviousTurn"; text: "上一回合"
                                enabled: window.session.info.turn > 1
                                onClicked: window.session.seekReplayTurn(window.session.info.turn - 1)
                            }
                            ReplayButton {
                                objectName: "replayNextTurn"; text: "下一回合"
                                enabled: window.session.info.turn < window.session.replayTurnCount
                                onClicked: window.session.seekReplayTurn(window.session.info.turn + 1)
                            }
                        }
                        Slider {
                            id: replaySlider
                            objectName: "replaySlider"
                            Layout.fillWidth: true; Layout.preferredHeight: 22
                            from: 1; to: Math.max(1,window.session.replayLength); stepSize: 1
                            value: window.session.replayPosition
                            // 拖动时只更新滑块和步数，松开后再重建场面。
                            function commitPosition() {
                                const step = Math.round(value)
                                if(step !== window.session.replayPosition) window.session.seekReplay(step)
                            }
                            onPressedChanged: {
                                if(!pressed) commitPosition()
                                else if(window.session.replayPlaying) window.session.playReplay(false)
                            }
                            onMoved: if(!pressed) commitPosition()
                        }
                        RowLayout {
                            Layout.fillWidth:true;spacing:4
                            ComboBox {
                                objectName: "replaySpeed"
                                Layout.preferredWidth: 66; Layout.preferredHeight: 32; font.pixelSize: 12
                                readonly property var rates: [0.5,1,2,4]
                                model: rates.map(rate => rate + "×")
                                currentIndex: rates.indexOf(window.session.replaySpeed)
                                onActivated: index => window.session.replaySpeed = rates[index]
                            }
                            ReplayButton {objectName:"replaySwap";text:"切换视角";onClicked:window.session.swapReplayView()}
                            ReplayButton {objectName:"replayExit";text:"退出录像";onClicked:window.session.leave()}
                        }
                    }
                    // 录像保留步数行。实战临时操作放在两张玩家面板之间，不占聊天区。
                    Item {
                        id: replayStatusSlot
                        visible: window.replayLayout
                        Layout.fillWidth: true
                        Layout.minimumHeight: 22
                        Layout.maximumHeight: 22
                    }
                    RowLayout {
                        objectName: "duelActionRow"
                        parent: window.replayLayout ? replayStatusSlot : duelStage
                        visible: !window.preparingPractice && (client.liveMode || window.replayLayout)
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: window.replayLayout ? 0 : 8
                        height: window.replayLayout ? 22 : 32
                        width: window.replayLayout ? parent.width : Math.min(implicitWidth, Math.max(0, duelStage.width - 2 * (fieldStatus.playerWidth + 18)))
                        z: 6
                        spacing: 4
                        OperationButton {
                            objectName: "resumeResponse"
                            visible: client.liveMode && window.session.request.serial !== undefined && !duelInteraction.handlesRequest
                            text: "处理当前操作"; primary: true
                            onClicked: responseDialog.open()
                        }
                        Label {
                            objectName: "duelStatusText"
                            visible: text.length > 0
                            Layout.fillWidth: true; Layout.minimumWidth: 0
                            readonly property string failure: client.error || client.engine.error || window.session.error
                            text: failure || (client.engine.busy ? client.engine.status : window.replayLayout
                                ? "第 "+Math.round(replaySlider.value)+" / "+window.session.replayLength+" 步" : "")
                            color: failure ? Theme.error : Theme.secondary
                            textFormat: Text.PlainText; font.pixelSize: 12
                            elide: Text.ElideRight; maximumLineCount: 1
                            HoverHandler { id: statusHover }
                            ToolTip.visible: truncated && statusHover.hovered
                            ToolTip.text: text
                        }
                        OperationButton {
                            visible: client.engine.busy
                            Layout.preferredHeight: window.replayLayout ? 22 : 32
                            text: "取消加载"
                            onClicked: client.engine.cancel()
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
                ChatPanel {
                    objectName: "chatPanel"
                    contentScale: window.sizes.chat / 100
                    Layout.fillWidth: true; Layout.minimumHeight: 130
                    Layout.fillHeight: true
                    session: window.session
                }
            }
        }

    }

    DuelAnimations {
        id: duelAnimations; objectName: "duelAnimations"
        opacity: homeTransition.hands
        anchors.fill: parent; z: 50
        presentationCenter: workspace.fieldCenter
        lifeBusy: fieldStatus.lifeBusy
        onPracticeCollected:homeTransition.finishPractice()
        onTransitionBusyChanged:window.session.setAnimationBusy(transitionBusy)
        locate: location => location.location === 2
            ? (location.player === 0 ? ownHand : opponentHand).pointFor(location.sequence, duelAnimations, location.count)
            : duelField.pointFor(location, duelAnimations)
        Item {
            id:pileCounterLayer;objectName:"pileCounterLayer";clip:true
            z:duelAnimations.exitingPractice ? 20 : -2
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
            // 裁切固定在场地区域，计数平面跟随相机居中、开盒平移和缩放。
            Item {
                x:tabletopRig.x; y:tabletopRig.y
                width:tabletopRig.width; height:tabletopRig.height
                scale:tabletopRig.scale
                transform:Translate {y:tableTranslation.y}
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
                if (event.kind === "life" || event.kind === "lifeSet") fieldStatus.playLife(event)
                else if(event.style==="phase")duelField.showPhase(event.duration)
                else {
                    if(event.kind==="chainSolve" || event.style==="negate" || (event.style==="activate" && event.number))
                        chainStrip.pulse(event)
                    duelAnimations.play(event)
                }
            }
            function resetPresentation() {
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
    MyCardDialog {id:mycardDialog;presentationCenter:workspace.dialogCenter;avatarLookupEnabled:window.avatarLookupEnabled}
    ConnectionDialog { id: connectionDialog; presentationCenter: workspace.dialogCenter; onEditDeckRequested: {connectionDialog.close();deckEditorDialog.open()} }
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
            UiButton {objectName:"soundDone";Layout.alignment:Qt.AlignRight;text:"完成";onClicked:soundSettings.close()}
        }
    }
    AnimatedDialog {
        id: duelLogDialog; objectName: "duelLogDialog"
        presentationCenter: workspace.dialogCenter; title: "对局记录"
        width: Math.min(620, workspace.width - 64); height: Math.min(480, workspace.height - 80)
        modal: true; rightClickEnabled: true; onRightClicked: close()
        ColumnLayout {
            anchors.fill: parent; spacing: 12
            ListView {
                id: duelLogList; objectName: "duelLogList"
                Layout.fillWidth: true; Layout.fillHeight: true; clip: true; spacing: 1
                model: window.session.messages
                ScrollBar.vertical: ScrollBar {}
                delegate: Rectangle {
                    required property string modelData
                    required property int index
                    width: ListView.view.width; height: recordText.implicitHeight + 20
                    color: index % 2 ? Theme.panel : Theme.input; radius: 5
                    Text {
                        id: recordText; x: 12; y: 10; width: parent.width - 24
                        text: modelData; textFormat: Text.PlainText; wrapMode: Text.Wrap
                        color: modelData.indexOf("G")===0 ? Theme.own : Theme.text
                        font.pixelSize: 13
                    }
                }
                Label { anchors.centerIn: parent; visible: duelLogList.count===0; text: "暂无记录"; color: Theme.muted }
            }
            RowLayout {
                Layout.fillWidth: true
                UiButton { text: "最新"; enabled: duelLogList.count>0; onClicked: duelLogList.positionViewAtEnd() }
                Item { Layout.fillWidth: true }
                UiButton { objectName: "duelLogCloseButton"; text: "关闭"; onClicked: duelLogDialog.close() }
            }
        }
        onOpened: duelLogList.positionViewAtEnd()
    }
    ReplayLibrary { id: replayLibrary; presentationCenter: workspace.dialogCenter }
    Connections {
        target: client
        function onLibraryWarning(message) { libraryWarningText.text=message; libraryWarning.open() }
    }
    AnimatedDialog {
        id: libraryWarning; presentationCenter: workspace.dialogCenter; modal: true; width: 450; title: "未能保存本地副本"
        standardButtons: Dialog.Ok
        Label { id: libraryWarningText; textFormat: Text.PlainText; color: Theme.text; wrapMode: Text.Wrap }
    }
    FileDialog {
        id:practiceReplaySaveFile;title:"保存练习录像";currentFolder:client.replayDirectory;fileMode:FileDialog.SaveFile
        defaultSuffix:"yrp";nameFilters:["YGOPro 录像 (*.yrp)"]
        onAccepted:client.engine.savePracticeReplay(selectedFile)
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
        parent: editor.siding ? duelStage : editorLayer
        z: editor.siding ? 30 : 110
    }
    PracticeOpeningDialog {id:practiceOpening;anchors.centerIn:parent}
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
            Label { text: "卡组有未保存的修改。"; visible: client.deckEditor.hasUnsavedDraft; color: Theme.text }
            Label { text: window.session.unsavedReplayCount+" 份录像尚未保存。"; visible: window.session.unsavedReplayCount>0; color: Theme.text }
            Label { text: "现在可以安全退出。"; visible: !window.unfinishedDuel && !client.deckEditor.hasUnsavedDraft && !window.session.unsavedReplayCount; color: Theme.text }
            Label { text: client.deckEditor.error; visible: !!text; color: Theme.error; Layout.fillWidth: true; wrapMode: Text.Wrap }
            Flow {
                Layout.fillWidth: true; spacing: 6
                UiButton {
                    text: "保存卡组"; visible: client.deckEditor.hasUnsavedDraft
                    onClicked: {
                        if(String(client.deckEditor.draftFile).length)client.deckEditor.saveDraft(client.deckEditor.draftFile)
                        else exitDeckSaveFile.open()
                    }
                }
                UiButton { text: "保存录像"; visible: window.session.unsavedReplayCount>0; onClicked: {exitDialog.close();replayDialog.open()} }
            }
            RowLayout {
                Layout.fillWidth: true
                UiButton { objectName: "exitCancelButton"; text: "返回"; primary: true; onClicked: exitDialog.close() }
                Item { Layout.fillWidth: true }
                UiButton { text: "退出"; onClicked: {window.exitApproved=true;window.close()} }
            }
        }
    }
    FileDialog {
        id: exitDeckSaveFile; title: "保存卡组"; currentFolder:client.deckDirectory; fileMode: FileDialog.SaveFile; defaultSuffix: "ydk"; nameFilters: ["YGOPro 卡组 (*.ydk)"]
        onAccepted: client.deckEditor.saveDraft(selectedFile)
    }
    AnimatedDialog {
        id:replayDialog;presentationCenter:workspace.dialogCenter;title:"保存录像";width:570;height:400;modal:true
        property var selectedReplayId:0
        ColumnLayout {
            anchors.fill:parent
            Label {text:"收到的各局录像会保留在此列表，关闭程序前可分别保存。";Layout.fillWidth:true;wrapMode:Text.Wrap}
            ListView {
                Layout.fillWidth:true;Layout.fillHeight:true;clip:true;model:window.session.replays
                delegate:ItemDelegate {
                    required property var modelData
                    width:ListView.view.width;text:(modelData.saved?"已保存 · ":"未保存 · ")+modelData.title
                    onClicked:{replayDialog.selectedReplayId=modelData.id;replaySaveFile.open()}
                }
            }
            RowLayout {
                Layout.fillWidth: true
                UiButton {text:"关闭";onClicked:replayDialog.close()}
                Label {
                    Layout.fillWidth: true; Layout.minimumWidth: 0
                    text: window.session.error; color: Theme.error
                    textFormat: Text.PlainText; elide: Text.ElideRight
                    HoverHandler { id: replayErrorHover }
                    ToolTip.visible: truncated && replayErrorHover.hovered
                    ToolTip.text: text
                }
            }
        }
    }
    FileDialog {
        id:replaySaveFile;title:"保存本局录像";currentFolder:client.replayDirectory;fileMode:FileDialog.SaveFile;defaultSuffix:"yrp";nameFilters:["YGOPro 录像 (*.yrp)"]
        onAccepted:window.session.saveReplayById(replayDialog.selectedReplayId,selectedFile)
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
        phaseName: window.session.info.phaseName || ""
        clockWidth:Math.max(160,duelStage.handControlSpace-24)
        showSignal:!window.preparingPractice && !window.replayLayout && (window.session.practiceMode || (!window.session.observer && window.session.inDuel)) && !window.session.info.finished
        waiting:!!window.session.info.waiting
        presentationCenter: workspace.fieldCenter
        ownExtraCards: window.scene.ownExtra || []
        handCardHeight: ownHand.heightFor(ownHand.cards.length)
    }
    MouseArea {
        anchors.fill:parent;z:2000
        visible:duelAnimations.exitingPractice || homeTransition.departing
        acceptedButtons:Qt.AllButtons;onWheel:wheel=>wheel.accepted=true
    }
    MouseArea {
        anchors.fill:parent;z:101;enabled:!deckEditorDialog.visible;acceptedButtons:Qt.RightButton
        onClicked: {if(practiceDeckPicker.visible)practiceDeckPicker.close();else duelInteraction.cancelOrFinish()}
    }
    ResponseDialog {
        autoOpen: !duelInteraction.handlesRequest
        id: responseDialog; presentationCenter: workspace.fieldCenter
    }
    FolderDialog {
        id: folderDialog
        title: "选择 YGOPro 资源目录"
        onAccepted: client.loadData(selectedFolder)
    }
    AnimatedDialog {
        id: searchDialog
        objectName: "cardSearchDialog"
        closePolicy: Popup.CloseOnPressOutside
        title: "查找卡片"
        presentationCenter: workspace.dialogCenter
        width: Math.min(720, workspace.width - 80)
        height: Math.min(600, workspace.height - 80)
        modal: true
        footer: DialogButtonBox {
            ActionButton { text: "关闭"; DialogButtonBox.buttonRole: DialogButtonBox.RejectRole }
            onRejected: searchDialog.close()
        }
        property var matches: []
        onOpened: { matches = client.search(searchInput.text); searchInput.forceActiveFocus() }
        ColumnLayout {
            anchors.fill: parent
            spacing: 6
            TextField {
                id: searchInput
                objectName: "cardSearchInput"
                Layout.fillWidth: true
                placeholderText: "输入卡名或完整卡号"
                onTextChanged: searchDialog.matches = client.search(text)
            }
            ListView {
                Layout.fillWidth: true; Layout.fillHeight: true
                clip: true
                model: searchDialog.matches
                ScrollBar.vertical: ScrollBar {}
                delegate: ItemDelegate {
                    required property var modelData
                    objectName: "search-result-" + modelData.code
                    width: ListView.view.width
                    height: 48
                    text: modelData.name + "  ·  " + modelData.code
                    onClicked: { client.inspectCode(modelData.code); searchDialog.close() }
                }
            }
        }
    }
    AnimatedDialog {
        id: duelResult
        objectName: "duelResultDialog"
        closePolicy: Popup.CloseOnPressOutside
        presentationCenter: workspace.fieldCenter
        title: window.session.info.winner === 2 ? "平局" : window.session.observer
            ? ((window.session.info.winner === 0 ? window.session.info.ownName : window.session.info.opponentName) || "获胜方") + " 获胜"
            : window.session.info.winner === 0 ? "我方胜利" : "对方胜利"
        width: 360
        Label { text: window.session.info.match ? "本局决斗已结束。比分 "+window.session.info.ownWins+" : "+window.session.info.opponentWins : "本局决斗已结束。" }
        footer: DialogButtonBox {
            ActionButton { text: "确定"; DialogButtonBox.buttonRole: DialogButtonBox.AcceptRole }
            onAccepted: duelResult.close()
        }
        Connections {
            target: window.session
            function onChanged() {
                // 离开录像后仍保留最后一帧的胜负信息，此时不能再弹一次对局结算。
                if(window.session.active && window.session.info.finished && !window.session.replayMode && !duelResult.shown) { duelResult.shown = true; duelResult.open() }
                else if(!window.session.info.finished) { duelResult.shown = false; duelResult.close() }
            }
        }
        property bool shown: false
    }
    }
}
