import QtQuick
import "Theme.js" as Theme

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
            readonly property int columns: peers.length <= 3 ? 1 : Math.ceil(Math.sqrt(peers.length*0.8))
            readonly property int rows: Math.ceil(peers.length/columns)
            readonly property int row: Math.floor(rank/columns)
            readonly property int rowSize: Math.min(columns,peers.length-row*columns)
            readonly property real step: Math.min(46, 82/Math.max(1,rows), 70/columns)*markers.field.fitScale
            readonly property color accent: link.resolving ? Theme.gold : link.player ? Theme.opponent : Theme.own
            objectName: "chainMarker-"+(link.number || 0)
            visible: !!pose && rank >= 0
            x: (pose?.center.x || 0)+(rank%columns-(rowSize-1)/2)*step-width/2
            y: (pose?.center.y || 0)+(row-(rows-1)/2)*step-height/2
            width: step*0.93; height: width
            onVisibleChanged: {
                if (visible) enter.restart()
                else if (markers.hoveredNumber === link.number) markers.hoveredNumber = 0
            }
            ParallelAnimation {
                id: enter
                NumberAnimation { target: badge; property: "scale"; from: 1.22; to: 1; duration: 180/markers.playbackRate; easing.type: Easing.OutCubic }
                NumberAnimation { target: badge; property: "opacity"; from: 0; to: 1; duration: 125/markers.playbackRate }
                NumberAnimation { target: orbit; property: "rotation"; from: -48; to: 0; duration: 200/markers.playbackRate; easing.type: Easing.OutCubic }
            }
            Canvas {
                id: orbit
                anchors.centerIn: parent
                width: 160; height: width
                scale: badge.width * (badge.peers.length > 1 ? 1.08 : 1.2) / width
                antialiasing: true
                readonly property color ink: badge.link.resolving ? "#ffb536" : badge.link.player ? "#ff6289" : "#33ceff"
                onInkChanged: requestPaint()
                onPaint: {
                    const ctx = getContext("2d")
                    ctx.reset()
                    ctx.translate(width/2,height/2)
                    ctx.scale(width/120,height/120)
                    const glass = ctx.createLinearGradient(-12,-44,12,44)
                    glass.addColorStop(0,Qt.tint("#f008122a",Qt.alpha(ink,0.58)))
                    glass.addColorStop(0.48,"#ee081329")
                    glass.addColorStop(1,Qt.tint("#fa060d22",Qt.alpha(ink,0.2)))
                    ctx.beginPath()
                    ctx.arc(0,0,44,0,2*Math.PI)
                    ctx.fillStyle = glass
                    ctx.fill()
                    ctx.lineWidth = 2
                    ctx.strokeStyle = badge.accent
                    ctx.stroke()
                    // 两段弧光在斜对角收尖，数字保持正向。
                    for (let i=0;i<2;++i) {
                        const edge = ctx.createLinearGradient(-44,-30,42,0)
                        edge.addColorStop(0,Qt.alpha(ink,0.4))
                        edge.addColorStop(0.55,ink)
                        edge.addColorStop(0.87,badge.accent)
                        edge.addColorStop(1,"#ffffff")
                        ctx.beginPath()
                        ctx.arc(0,0,49,-3.45,-0.48)
                        ctx.lineTo(50,-27)
                        ctx.bezierCurveTo(21,-74,-57,-55,-47,15)
                        ctx.closePath()
                        ctx.strokeStyle = "#99041328"
                        ctx.stroke()
                        ctx.fillStyle = edge
                        ctx.fill()
                        ctx.rotate(Math.PI)
                    }
                }
            }
            Text {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: badge.width*0.035
                color: badge.link.resolving ? "#ffe7a6" : "white"
                text: badge.link.number || ""
                font.family: digits.name; font.weight: Font.Bold
                font.pixelSize: parent.width*(text.length > 1 ? 0.48 : 0.7)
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
