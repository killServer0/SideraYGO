import QtQuick

Item {
    id: markers
    required property var links
    required property Item field
    required property Item hand
    required property Item otherHand
    property real playbackRate: 1
    property int hoveredNumber: 0
    property int hoveredInstance: 0
    FontLoader { id: digits; source: "art/Oxanium.ttf" }
    onHoveredNumberChanged: {
        if (hoveredInstance && client.hoveredInstance === hoveredInstance) client.hoveredInstance = 0
        hoveredInstance = links.find(l => l.number === hoveredNumber)?.traceInstance || 0
        if (hoveredInstance) client.hoveredInstance = hoveredInstance
    }
    readonly property var active: links.filter(l => !l.solved && !l.negated)
    // 共用相位，追加和移除环号都不重播已有环的流光。
    property real phase: 0
    FrameAnimation {
        running: markers.visible && markers.active.length > 0
        onTriggered: markers.phase += frameTime * 1.95 * markers.playbackRate
    }
    readonly property var previewLink: active.find(l => l.number === hoveredNumber)
        || active.find(l => l.resolving) || active[active.length-1] || null
    onActiveChanged: if (!active.some(l => l.number === hoveredNumber)) hoveredNumber = 0

    function poseFor(zone) {
        if (!zone) return null
        if (zone.location === 2) return {center:(zone.player ? otherHand : hand).markerCenter(zone.sequence,markers)}
        return field.pointFor(zone,markers)
    }
    // 叠放时按牌堆分组。铺开后改按实际卡位分组，同一张卡上的多环仍要错开。
    function groupKey(link, spread) {
        const z = link.traceZone
        if (!z) return ""
        const shared = !spread && [16,32,64].includes(z.location)
        return [z.player,z.location,shared ? -1 : z.sequence].join("/")
    }
    // 追加一环只创建一个新标记，避免原有环号重新入场或丢失悬停。
    ListModel { id: markerRows }
    function syncSlots() {
        while (markerRows.count < links.length) markerRows.append({slotIndex:markerRows.count})
        if (markerRows.count > links.length) markerRows.remove(links.length,markerRows.count-links.length)
    }
    onLinksChanged: syncSlots()
    Component.onCompleted: syncSlots()
    Repeater {
        model: markerRows
        delegate: Item {
            id: badge
            required property int index
            readonly property var link: markers.links[index] || ({})
            readonly property var pose: {
                const layout = [markers.width,markers.height,markers.field.fitScale,markers.field.spreadProgress,
                                markers.hand.width,markers.hand.height,markers.hand.cards.length,markers.otherHand.cards.length]
                return markers.poseFor(link.traceZone)
            }
            readonly property string key: markers.groupKey(link,pose?.spread)
            readonly property var peers: markers.active.filter(l => markers.groupKey(l,pose?.spread) === key)
            readonly property int rank: peers.findIndex(l => l.number === link.number)
            // 第六环补在第五环右侧，避免第三、四环在换列时相互穿过。
            readonly property int columns: peers.length <= 3 ? 1 : peers.length <= 6 ? 2
                : Math.ceil(Math.sqrt(peers.length*0.8))
            readonly property int rows: Math.ceil(peers.length/columns)
            readonly property int row: Math.floor(rank/columns)
            readonly property int rowSize: Math.min(columns,peers.length-row*columns)
            // 只缓动相对卡心的排布。切换区域或缩放窗口时，卡心仍然紧跟牌桌。
            readonly property real step: Math.min(46, 82/Math.max(1,rows), 70/columns)
            property real offsetX: (rank%columns-(rowSize-1)/2)*step
            property real offsetY: (row-(rows-1)/2)*step
            property real diameter: step*0.93
            component Reflow: NumberAnimation {
                duration: 200/markers.playbackRate
                easing.type: Easing.OutCubic
            }
            Behavior on offsetX { enabled: badge.visible; Reflow {} }
            Behavior on offsetY { enabled: badge.visible; Reflow {} }
            Behavior on diameter { enabled: badge.visible; Reflow {} }

            objectName: "chainMarker-"+(link.number || 0)
            visible: !!pose && rank >= 0
            x: (pose?.center.x || 0)+offsetX*markers.field.fitScale-width/2
            y: (pose?.center.y || 0)+offsetY*markers.field.fitScale-height/2
            width: diameter*markers.field.fitScale; height: width
            onVisibleChanged: {
                if (visible) enter.restart()
                else if (markers.hoveredNumber === link.number) markers.hoveredNumber = 0
            }
            property real entrance: 1
            property real resolving: link.resolving ? 1 : 0
            Behavior on resolving {
                NumberAnimation { duration: 180/markers.playbackRate; easing.type: Easing.InOutQuad }
            }
            ParallelAnimation {
                id: enter
                NumberAnimation { target: badge; property: "entrance"; from: 0; to: 1; duration: 380/markers.playbackRate }
                NumberAnimation { target: badge; property: "scale"; from: 0.82; to: 1; duration: 340/markers.playbackRate; easing.type: Easing.OutCubic }
                NumberAnimation { target: badge; property: "opacity"; from: 0; to: 1; duration: 150/markers.playbackRate; easing.type: Easing.InOutQuad }
            }
            ChainAurora {
                anchors.centerIn: parent
                scale: badge.width*1.6/width
                phase: visible ? markers.phase+(badge.link.number || 0)*1.56 : 0
                opponent: !!badge.link.player
                entrance: badge.entrance
                resolving: badge.resolving
            }
            Text {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: badge.width*0.03
                color: Qt.tint("#f6fbff",Qt.alpha("#ffe3a6",badge.resolving))
                text: badge.link.number || ""
                font.family: digits.name; font.weight: Font.Bold
                font.pixelSize: Math.round(parent.width*(text.length > 1 ? 0.44 : 0.67))
                style: Text.Raised; styleColor: "#99122648"
            }
            HoverHandler {
                blocking: false
                onHoveredChanged: {
                    if (hovered) {
                        markers.hoveredNumber = badge.link.number
                        if (badge.link.code) client.inspectEffect(badge.link)
                    } else if (markers.hoveredNumber === badge.link.number) markers.hoveredNumber = 0
                }
            }
        }
    }
}
