import QtQuick
import QtQuick.Controls
import "Theme.js" as Theme

Item {
    id: row
    required property var modelData
    property bool expanded: false
    readonly property var event: typeof modelData === "string" ? {label:modelData} : modelData
    readonly property string kind: event.kind || ""
    readonly property bool turn: kind==="turn"
    readonly property bool phase: kind==="phase"
    readonly property bool chain: kind==="chain"
    readonly property bool tight: width<186
    readonly property int gap: tight ? 3 : 8
    readonly property int size: expanded ? 36 : width<143 ? 26 : tight ? 30 : 37
    readonly property color ink: event.side===0 ? Theme.own : event.side===1 ? Theme.opponent : Theme.muted
    readonly property string who: event.side===0 ? "我方" : event.side===1 ? "对方" : ""
    readonly property bool costs: chain && !expanded && !event.cards?.length && !!event.costs?.length
    readonly property var cards: costs ? event.costs : event.cards || []
    readonly property bool source: chain || kind==="attack" || kind==="miss" || kind==="negate"
    readonly property bool hasFrom: (kind==="move" || kind==="summon") && !!zoneName(event.from) && !tight
    readonly property bool life: event.lp!==undefined
    readonly property int prefix: expanded ? 76 : tight ? 22 : 26
    readonly property string verb: {
        if(costs)return event.costLabel || "费用"
        if(tight && kind==="attack")return cards.length ? "" : "直攻"
        if(chain && !cards.length && event.from===2 && !tight)return "手卡发动"
        if(kind==="move" && event.why && (expanded || !tight))return event.why+"·"+event.label
        if(kind==="summon" && event.pending)return event.label+"中"
        return event.label || ""
    }
    function zoneName(n) {
        if(n&128)return "素材"
        return ({1:"卡组",2:"手卡",4:"场上",8:"场上",16:"墓地",32:"除外",64:"额外"})[n] || ""
    }
    function symbol() {
        if(kind==="swap")return "swap"
        if(kind==="attack")return "history-attack"
        if(kind==="summon")return "history-summon"
        if(kind==="draw" || event.to===2)return "history-hand"
        if(event.to===32)return "history-ban"
        if(event.to===16)return "history-grave"
        if(life)return "history-life"
        return "history-card"
    }
    width: Math.max(0,ListView.view.width-6)
    // 首次布局就按真实行高定位，滚轮回看时不等待 Column 下一帧再改变行高。
    height: turn ? 37 : phase ? 31 : Math.max(size+12,actions.height+10,verbText.implicitHeight+(arrow.visible ? 22 : 8))
    Rectangle {
        anchors.fill: parent; anchors.topMargin: row.turn ? 3 : 0; anchors.bottomMargin: row.turn ? 3 : 0
        radius: row.chain ? 0 : 5
        color: row.turn ? Qt.alpha(row.ink,0.12) : hover.hovered ? Theme.buttonHover
             : row.chain ? Qt.alpha(Theme.canvas,0.35) : "transparent"
    }
    HoverHandler {id:hover}
    Rectangle {
        width: parent.width; height: 1; y: parent.height-1
        color: Theme.borderSoft; opacity: 0.6
        visible: !row.chain && !row.turn && !row.phase
    }
    Text {
        anchors.right: parent.right; anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        visible: row.turn && !row.expanded && !row.tight
        text: row.event.phaseName || ""; font.pixelSize: 12; color: Theme.secondary
    }
    Text {
        visible: row.turn
        x: 7; anchors.verticalCenter: parent.verticalCenter
        text: row.turn ? (row.expanded || row.event.game>1 ? "第 "+row.event.game+" 局  " : "")
              +"第 "+row.event.turn+" 回合  "+row.who : ""
        font.pixelSize: row.tight ? 12 : 14; font.weight: Font.DemiBold
        color: row.ink
    }
    Item {
        anchors.fill: parent; visible: row.phase
        Text {
            id: phaseName; anchors.centerIn: parent
            text: row.phase ? row.verb : ""
            font.pixelSize: 13; font.weight: Font.DemiBold
            color: text==="战斗阶段" ? Theme.gold : Theme.secondary
        }
        Rectangle { x: 4; y: parent.height/2; height: 1; width: Math.max(0,phaseName.x-14);color:Qt.alpha(phaseName.color,0.32) }
        Rectangle { anchors.right:parent.right;anchors.rightMargin:4;y:parent.height/2;height:1;width:Math.max(0,phaseName.x-14);color:Qt.alpha(phaseName.color,0.32) }
    }
    Item {
        anchors.fill: parent; visible: !row.turn && !row.phase
        Text {
            visible: row.expanded
            x: 3; anchors.verticalCenter: parent.verticalCenter
            text: row.who
            color: row.ink; font.pixelSize: 13
        }
        Item {
            x: row.expanded ? 39 : row.tight ? -1 : 1
            width: 24; height: parent.height
            readonly property bool numbered: row.chain || (row.expanded && !!row.event.number)
            Rectangle {
                visible: row.chain && !row.expanded && row.event.number>1
                x: 11.5; width: 1; height: Math.max(0,parent.height-22); y: -height/2
                color: Theme.muted; opacity: 0.55
            }
            Rectangle {
                visible: parent.numbered
                anchors.centerIn: parent
                width: row.tight ? 19 : 22; height: width; radius: width/2
                color: Theme.panelRaised
                border.color: row.event.resolving ? Theme.gold : row.ink
                Text {
                    anchors.centerIn: parent
                    text: row.event.number || ""
                    font.pixelSize: 13; font.bold: true; color: row.ink
                }
            }
            ControlIcon {
                anchors.centerIn: parent
                width: 19; height: 19; visible: !parent.numbered
                ink: row.ink; kind: row.symbol()
            }
        }
        HistoryCard {
            id: origin
            x: row.prefix+row.gap; anchors.verticalCenter: parent.verticalCenter
            visible: row.source
            code: row.event.source || 0
            size: row.size
            nameWidth: row.expanded ? 136 : 0
            opacity: row.event.invalid ? 0.68 : 1
        }
        Text {
            id: fromZone
            x: origin.x; anchors.verticalCenter: parent.verticalCenter
            visible: row.hasFrom
            text: row.zoneName(row.event.from); font.pixelSize: 13; color: Theme.secondary
        }
        Column {
            id: verb
            x: row.source ? origin.x+origin.width+row.gap : row.hasFrom ? fromZone.x+fromZone.width+row.gap : origin.x
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(row.cards.length ? 16 : 1,Math.min(verbText.implicitWidth, result.x-x-row.gap-(row.cards.length ? row.size+row.gap : 0)))
            Text {
                id: verbText
                width: parent.width
                visible: text.length>0
                text: row.turn || row.phase ? "" : row.verb
                textFormat: Text.PlainText
                color: row.event.resolving ? Theme.gold : row.kind==="negate" ? Theme.opponent : Theme.text
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WrapAnywhere
                font.pixelSize: row.tight ? 12 : 14
            }
            ControlIcon {
                id: arrow
                visible: !!row.cards.length && (row.source || row.hasFrom)
                anchors.horizontalCenter: parent.horizontalCenter
                width: row.tight ? 16 : 20; height: 14; kind: "forward"; ink: Theme.muted
            }
        }
        Flow {
            id: actions
            x: verb.x+verb.width+row.gap
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(1,result.x-x)
            spacing: row.tight ? 3 : 5
            readonly property int slots: Math.max(1,Math.floor((width+spacing)/(row.size+spacing)))
            readonly property bool overflow: !row.expanded && row.cards.length>slots
            readonly property int limit: overflow ? Math.max(1,slots-1) : row.cards.length
            Repeater {
                model: actions.limit
                delegate: HistoryCard {
                    required property int index
                    code: row.cards[index] || 0
                    size: row.size
                    nameWidth: row.expanded && actions.width>row.size+80 ? Math.min(133,actions.width-row.size-7) : 0
                }
            }
            Rectangle {
                visible: actions.overflow
                width: Math.min(28,actions.width); height: actions.slots===1 ? 16 : row.size; radius: 4; color: Theme.button
                Text {anchors.centerIn: parent; text: "+"+(row.cards.length-actions.limit); color: Theme.secondary; font.pixelSize: 12}
            }
        }
        Row {
            id: result
            anchors.right: parent.right; anchors.rightMargin: row.tight ? 1 : 3
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3
            ControlIcon {
                anchors.verticalCenter: parent.verticalCenter
                visible: !!row.event.invalid || !!row.event.done
                width: 17; height: 17; ink: row.event.invalid ? Theme.opponent : Theme.increased
                kind: row.event.invalid ? "close" : "history-ok"
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: !!row.event.invalid && !row.tight && (row.expanded || !row.cards.length || row.width>=215)
                text: row.expanded && row.event.result ? row.event.result : "无效"
                color: Theme.opponent; font.pixelSize: 13
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: row.life
                text: !row.life ? "" : (row.expanded && row.kind==="attack" ? (row.event.recipient ? "对方 " : "我方 ") : "")
                     + (row.event.amount ? (row.event.amount>0 ? "+" : "−")+Math.abs(row.event.amount) : row.event.lp)
                     + (row.expanded && row.event.amount ? "  →  "+row.event.lp : "")
                color: row.event.amount>0 ? Theme.increased : row.event.amount<0 ? Theme.opponent : Theme.text
                font.pixelSize: row.tight ? 13 : 16; font.weight: Font.DemiBold
            }
        }
    }
}
