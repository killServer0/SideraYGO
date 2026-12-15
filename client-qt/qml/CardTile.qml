import "Theme.js" as Theme
import QtQuick
import QtQuick.Controls

AbstractButton {
    id: tile
    objectName: "card-" + (cardData.instance || 0)
    property var cardData: ({})
    property bool compact: false
    property bool showName: true
    property bool chosen: false
    property bool selectable: false
    property bool activatable: false
    property bool muted: false
    // 场上由卡位分配空隙，连锁缩略图则在卡图内显示。
    property var negationOffset: null
    property bool counterHovered: false
    property bool grayscale: false
    property real grayscaleOpacity: 1
    // 翻转和移动只调整卡背覆盖程度，卡面始终不透明。
    property real knownBackAmount: Theme.showsKnownBack(cardData, false) ? 1 : 0
    readonly property real backOpacity: concealed ? 0 : knownBackAmount
    property int backIndex: Theme.backIndex(cardData.relativePlayer, cardData.location, cardData)
    readonly property string backPath: (concealed || backOpacity > 0)
        ? (Window.window?.appearance?.cardBacks?.sourceFor(backIndex) || "") : ""
    readonly property bool stardustBack: concealed && backPath === Window.window?.appearance?.cardBacks?.stardust
    function menuPoint(target) { return tile.mapToItem(target, width/2, 0) }
    readonly property bool selectingCandidate: selectable && !chosen && [15,20,23,25,26].indexOf(client.session.request.message) >= 0
    property var fieldHint: null
    property var targetHint: fieldHint?.motion === "target" ? fieldHint : null
    readonly property bool showingTarget: targetHint?.departed === true
    // 目标常显，来源只在悬停其目标时显示。兼任来源和目标的卡不向下传递高亮。
    readonly property bool isRelationTarget: enabled && !!cardData.instance && !!cardData.targetSources?.length
    readonly property bool relationFocused: enabled && !!cardData.instance && client.hoveredInstance > 0
        && (cardData.instance === client.hoveredInstance ? isRelationTarget
            : !!Window.window?.hoveredTargetSources?.includes(cardData.instance))
    readonly property var trace: enabled && cardData.instance ? tile.Window.window?.tracedLink : null
    readonly property bool tracedTarget: trace?.targets?.includes(cardData.instance) ?? false
    readonly property bool related: isRelationTarget || relationFocused || tracedTarget
    readonly property bool effectQuestion: !!cardData.instance && client.session.request.highlightInstance === cardData.instance
    property bool traceable: true
    property bool effectActive: trace ? traceable && trace.traceInstance===cardData.instance
        : fieldHint?.motion === "highlight" || (cardData.effectActive === true && client.session.active)
    property color edgeColor: "#354254"
    readonly property real markerScale: Math.min(width/80, height/(80*254/177))
    readonly property color operableColor: Theme.operable
    readonly property bool artworkReady: artwork.status === Image.Ready
    readonly property bool emptySlot: cardData.empty === true
    readonly property bool concealed: cardData.kind === "hidden"
    readonly property color cardColor: {
        switch (cardData.kind) {
        case "spell": return "#4da99b"
        case "trap": return "#be87b7"
        case "fusion": return "#a78ed0"
        case "synchro": return "#c8d2d6"
        case "xyz": return "#8992a0"
        case "link": return "#729bd8"
        default: return "#c6a376"
        }
    }
    implicitWidth: 70
    implicitHeight: implicitWidth * 254 / 177
    padding: 0
    enabled: !emptySlot
    hoverEnabled: true
    // 选卡预览可能只有卡号，不能只用场上实例判断玩家是否正在读卡。
    property bool detailHovered: hovered
    property bool previewByCode: false
    readonly property bool readingDetail: visible && detailHovered && !emptySlot
        && !!cardData.code && !cardData.viewLocked && cardData.known !== false
    onReadingDetailChanged: Window.window?.trackReading?.(tile,readingDetail)
    onHoveredChanged: {
        if(hovered && previewByCode && cardData.code && !emptySlot) {
            Window.window.previewOnHover(tile, () => client.inspectCode(cardData.code))
        } else if(hovered && cardData.instance && !emptySlot) {
            client.hoveredInstance=cardData.instance
            Window.window.previewOnHover(tile, () => client.hoverCard(cardData.instance))
        }
        else if(!hovered && client.hoveredInstance === cardData.instance) client.hoveredInstance=0
    }
    focusPolicy: Qt.NoFocus
    Accessible.name: cardData.name || "空卡位"
    Accessible.description: concealed ? "身份未公开" : (knownBackAmount ? "里侧，身份已知" : "")
    property bool actionMenuOpen:false
    readonly property alias hoverTip: cardTip
    ToolTip.text: (!concealed && cardData.changedName
        ? "现名：" + cardData.changedName + "\n原名：" + cardData.name : (cardData.name || ""))
        + (!concealed && cardData.stats ? "\n" + cardData.stats : "")
        + (!concealed && cardData.race ? "\n" + cardData.race + " / " + (cardData.attribute || "") : "")
        + (muted && !concealed ? "\n已无效" : "")
        + (!concealed && cardData.overlayCount ? "\n超量素材：" + cardData.overlayCount : "")
        + (!concealed && cardData.counterText ? "\n" + cardData.counterText : "")
    ToolTip {
        id: cardTip
        parent: Overlay.overlay
        visible: (tile.hovered || tile.counterHovered) && !tile.actionMenuOpen && !tile.emptySlot && !tile.cardData.viewLocked && text.trim().length>0
        delay: tile.counterHovered ? 100 : 450
        text: tile.counterHovered && !tile.concealed ? tile.cardData.counterText || "" : tile.ToolTip.text
        width: Math.min(320,implicitWidth,parent ? parent.width-16 : 320)
        contentItem: Text {text: cardTip.text;wrapMode: Text.Wrap;color: Theme.text;font.pixelSize: 13}
        background: Rectangle {color: Theme.panelRaised;border.color: Theme.borderSoft;radius: 4}
        onAboutToShow: {
            if(!parent)return
            // 在弹层坐标中取四角包围盒，避开 180° 旋转和场地矩阵对默认提示定位的影响。
            const points=[[0,0],[tile.width,0],[tile.width,tile.height],[0,tile.height]].map(p=>tile.mapToItem(parent,p[0],p[1]))
            const left=Math.min(...points.map(p=>p.x)),right=Math.max(...points.map(p=>p.x)),top=Math.min(...points.map(p=>p.y))
            x=Math.max(8,Math.min(parent.width-width-8,right+8+width<=parent.width-8 ? right+8 : left-width-8))
            y=Math.max(8,Math.min(parent.height-height-8,top))
        }
    }
    background: Rectangle {
        radius: tile.stardustBack ? width * 0.04 : 2
        color: tile.emptySlot ? "#151e29" : (tile.concealed ? "#202c3a" : "#283240")
        border.width: 1
        border.color: tile.hovered ? "#8b9db1" : tile.stardustBack ? "#484854" : tile.edgeColor
    }
    contentItem: Item {
        clip: true
        Rectangle {
            visible: !tile.emptySlot && !tile.concealed && !tile.artworkReady
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 4 }
            height: 3
            radius: 1
            color: tile.cardColor
        }
        Image {
            id: artwork
            anchors.fill: parent
            anchors.margins: 1
            source: tile.concealed ? Theme.backSource(tile.backPath) : (tile.cardData.image || "")
            fillMode: tile.concealed ? Image.Stretch : Image.PreserveAspectFit
            asynchronous: true
            // 固定解码尺寸可复用纹理缓存；窗口缩放和飞行动画不重复解码原始大图。
            sourceSize: Qt.size(354,508)
            mipmap: true
            visible: status === Image.Ready
        }
        Image {
            objectName: "setCardBack"
            anchors.fill: artwork
            opacity: tile.backOpacity
            source: opacity > 0 ? Theme.backSource(tile.backPath, true) : ""
            sourceSize: artwork.sourceSize
            asynchronous: true; mipmap: true
        }
        // 仅中央大卡在放电前预载灰阶终帧，场上和连锁栏始终使用原图。
        Loader {
            anchors.fill: artwork
            opacity: tile.grayscaleOpacity
            active: tile.grayscale && !tile.concealed && !!tile.cardData.image
            sourceComponent: Image {
                objectName: "grayscaleArtwork"
                source: "image://cardtone/power/" + encodeURIComponent(tile.cardData.image)
                sourceSize: artwork.sourceSize
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                mipmap: true
            }
        }
        Column {
            visible: !tile.emptySlot && artwork.status !== Image.Ready
            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 6 }
            anchors.verticalCenterOffset: tile.cardData.faceDown === true && !tile.concealed ? -5 : 0
            spacing: 5
            Text {
                visible: tile.concealed || !tile.compact || tile.height >= 60
                width: parent.width
                text: tile.concealed ? "?" : (tile.cardData.typeLabel || "卡片")
                color: tile.concealed ? "#687b92" : tile.cardColor
                font.pixelSize: tile.compact ? 11 : 13
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
            }
            Text {
                visible: !tile.concealed && tile.showName
                width: parent.width
                text: tile.cardData.name || ""
                color: Theme.text
                font.pixelSize: tile.compact ? 11 : 12
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                maximumLineCount: tile.compact ? (tile.height < 60 ? 2 : 3) : 4
                elide: Text.ElideRight
            }
        }
        Text {
            visible: tile.emptySlot
            anchors.centerIn: parent
            text: "+"
            color: "#334252"
            font.pixelSize: 18
        }
    }
    // 抵消守备和对方卡的旋转，让无效标记始终正向。
    Loader {
        objectName: "negationBadge"
        active: tile.muted && tile.visible && !tile.concealed && !tile.emptySlot
        z: 3
        enabled: false
        anchors.centerIn: parent
        readonly property bool sideways: Math.abs(tile.rotation % 180) === 90
        width: Math.max(0, (sideways ? tile.height : tile.width) - 2)
        height: Math.max(0, (sideways ? tile.width : tile.height) - 2)
        rotation: -tile.rotation
        sourceComponent: Item {
            Item {
                id: mark
                objectName: "negationSign"
                readonly property real unit: Math.min(parent.width, parent.height) / 80
                x: tile.negationOffset ? (parent.width - width) / 2 + tile.negationOffset.x : parent.width - width - 5 * unit
                y: tile.negationOffset ? (parent.height - height) / 2 + tile.negationOffset.y : 6 * unit
                width: (tile.negationOffset ? 23 : 30) * unit
                height: width
                Accessible.name: "已无效"
                Canvas {
                    objectName: "negationIcon"
                    anchors.centerIn: parent
                    width: 96; height: 96
                    scale: mark.width / width
                    antialiasing: true
                    onPaint: {
                        const c = getContext("2d")
                        c.reset()
                        c.translate(48, 48)
                        c.scale(4, 4)
                        c.fillStyle = "#42132a"
                        c.strokeStyle = "#ff8692"
                        c.lineWidth = 1
                        c.beginPath(); c.arc(0, 0, 11.4, 0, 2 * Math.PI); c.fill(); c.stroke()
                        // 两截断开的链环，断口留空，缩到连锁栏时仍能分清两端。
                        c.rotate(-Math.PI / 4)
                        c.lineCap = "round"
                        for (let i = 0; i < 2; ++i) {
                            c.strokeStyle = "#fff1eb"
                            c.lineWidth = 2.2
                            c.beginPath()
                            c.moveTo(-2.1, -3.1)
                            c.arc(-5.1, 0, 3.1, -Math.PI / 2, Math.PI / 2, true)
                            c.lineTo(-2.1, 3.1)
                            c.stroke()
                            c.strokeStyle = "#ff7a87"
                            c.lineWidth = 2
                            c.beginPath(); c.moveTo(0, -5.4); c.lineTo(0, -8.1); c.stroke()
                            c.rotate(Math.PI)
                        }
                    }
                }
            }
        }
    }
    Rectangle {
        objectName: "cardSelectionOutline"
        anchors.fill: parent; color: "transparent"; radius: 2
        anchors.margins: -border.width - 0.6*tile.markerScale
        visible: tile.chosen || (tile.selectable && !tile.activatable && !tile.selectingCandidate)
        border.width: tile.chosen ? 3.2*tile.markerScale : 1.6*tile.markerScale
        border.color: tile.chosen ? Theme.selected : tile.operableColor
    }
    SelectionOutline {
        objectName: "cardCandidateOutline"
        anchors.fill: parent; anchors.margins: -lineWidth - 0.8*tile.markerScale
        visible: tile.selectingCandidate; accent: Theme.available; lineWidth: 2.8*tile.markerScale
    }
    Rectangle {
        anchors.fill: parent; color: "transparent"; radius: 2
        visible: tile.effectQuestion
        border.color: Theme.active; border.width: 3.5*tile.markerScale
    }
    Loader {
        objectName: "cardActivityLoader"
        anchors.fill: parent
        active: tile.visible && (tile.effectActive || (tile.activatable && !tile.chosen))
        sourceComponent: CardActivity { effectActive: tile.effectActive }
    }
    // 蓝色流光和选择框都在卡外。洋红色角光始终贴着同一条内缘，只有主动悬停才收放。
    Loader {
        objectName: "cardRelationOutline"
        anchors.fill: parent
        z: 2
        active: tile.related || tile.showingTarget
        visible: active
        readonly property real pulse: tile.relationFocused ? (Window.window?.relationPulse ?? 0) : 0
        // 只动边框，不改变卡图、蓝色发动流光或点击区域。
        scale: 1 - 0.10 * pulse
        // 等待分批取对象时不提前亮框，只在自己的提示时段闪烁。
        opacity: tile.targetHint ? (tile.showingTarget ? tile.targetHint.pulse : 0) : 1
        sourceComponent: Canvas {
            antialiasing: true
            readonly property real inset: 2.5 * tile.markerScale
            readonly property bool focused: tile.relationFocused || tile.tracedTarget
            onFocusedChanged: requestPaint()
            onInsetChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d"), unit = tile.markerScale
                const w = width - 2 * inset, h = height - 2 * inset
                ctx.reset()
                if(w <= 0 || h <= 0) return
                ctx.translate(inset, inset)
                ctx.lineCap = "round"; ctx.lineJoin = "round"
                ctx.strokeStyle = Qt.alpha(Theme.relation, focused ? 0.95 : 0.55)
                ctx.lineWidth = (focused ? 2.4 : 1.4) * unit
                ctx.strokeRect(0, 0, w, h)
                for(let i = 0; i < 4; ++i) {
                    ctx.save()
                    ctx.translate(i % 2 ? w : 0, i >= 2 ? h : 0)
                    ctx.scale(i % 2 ? -1 : 1, i >= 2 ? -1 : 1)
                    ctx.beginPath()
                    ctx.moveTo(0, 21 * unit); ctx.lineTo(0, 4 * unit)
                    ctx.quadraticCurveTo(0, 0, 4 * unit, 0); ctx.lineTo(18 * unit, 0)
                    if (focused) {
                        ctx.strokeStyle = Qt.alpha(Theme.relation, 0.45); ctx.lineWidth = 11 * unit; ctx.stroke()
                    }
                    ctx.strokeStyle = Theme.relationShadow; ctx.lineWidth = 8 * unit; ctx.stroke()
                    ctx.strokeStyle = Theme.relation; ctx.lineWidth = (focused ? 6 : 5.6) * unit; ctx.stroke()
                    ctx.strokeStyle = Theme.relationHighlight; ctx.lineWidth = (focused ? 3 : 1.9) * unit; ctx.stroke()
                    ctx.restore()
                }
            }
        }
    }
}
