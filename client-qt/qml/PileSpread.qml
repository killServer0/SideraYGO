import QtQuick
import "CardGeometry.js" as Geometry
import "PileLayout.js" as Layout

Item {
    id: spread
    required property var fieldItem
    required property int player
    required property int location
    required property real originX
    required property real originY
    required property var cards
    required property int covered
    readonly property var plan: Layout.layout(fieldItem,player,location,cards.length,covered,originX,originY)
    readonly property var poses: visible ? Layout.frame(plan,fieldItem.spreadProgress) : []
    visible: cards.length > 0 && fieldItem.spreadProgress > 0
    readonly property var controller: fieldItem.interaction
    Repeater {
        model: spread.cards.length
        delegate: Item {
            id: layer
            required property int index
            readonly property var card: spread.cards[index] || ({empty:true})
            readonly property var pose: spread.poses[index]
            width: height * 177 / 254; height: 113
            z: tile.detailHovered ? 500 : tile.related || tile.effectActive ? 200 + index : index
            visible: !!pose
            transform: Matrix4x4 {
                id: projection
                matrix: layer.pose ? Geometry.matrix(layer.pose.corners,layer.width,layer.height) : Qt.matrix4x4()
            }
            Rectangle {
                width: parent.width; height: parent.height
                x: -1.2; y: 1.4; radius: 2; color: "#81000714"
            }
            Rectangle {
                width: parent.width; height: parent.height
                x: spread.player ? .5 : -.5; y: spread.player ? -.7 : .7
                radius: 2; color: "#9da9b9"
            }
            CardTile {
                id: tile
                objectName: "spreadCard-" + (layer.card.instance || 0)
                anchors.fill: parent
                compact: true
                cardData: layer.card
                edgeColor: "#a4adba"
                hoverEnabled: false
                detailHovered: hit.containsMouse
                targetHint: spread.controller?.targetHints?.find(h=>h.instance===layer.card.instance) || null
                chosen: !!spread.controller?.chosen(layer.card.instance)
                activatable: !!spread.controller?.actionRequest && spread.controller.selectable(layer.card.instance)
                Rectangle {
                    anchors.fill: parent; radius: 2
                    opacity: layer.pose ? Math.min(.16,Math.abs(layer.pose.a)*1.65+Math.abs(layer.pose.b)) : 0
                    gradient: Gradient {
                        GradientStop { position: 0; color: "white" }
                        GradientStop { position: 0.38; color: "transparent" }
                    }
                }
            }
            // 命中顺序始终按原有叠放次序，悬停置顶的卡不能抢走邻牌的露出区域。
            MouseArea {
                id: hit
                parent: spread
                z: 1000 + layer.index
                width: layer.width; height: layer.height
                transform: Matrix4x4 { matrix: projection.matrix }
                enabled: spread.fieldItem.spreadProgress === 1
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onContainsMouseChanged: {
                    const instance=layer.card.instance
                    if (containsMouse && instance) {
                        client.hoveredInstance=instance
                        Window.window.previewOnHover(hit,()=>client.hoverCard(instance))
                    } else if (client.hoveredInstance===instance) client.hoveredInstance=0
                }
                onClicked: spread.controller.browseZone(spread.player,spread.location,layer.card.instance)
            }
        }
    }
}
