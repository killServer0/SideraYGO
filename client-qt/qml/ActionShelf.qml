import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

// 只显示当前选卡请求或玩家主动点开的卡堆。连锁响应时不罗列可发动的卡。
Item {
    id: shelf
    required property var control
    readonly property bool pile: control.browsingPile
    readonly property bool picking: control.cardRequest || control.placeRequest
    readonly property bool active: pile || picking
    readonly property bool expanded: control.gallery.visible
    readonly property int serial: control.request.serial ?? -1
    readonly property var choices: {
        if(pile)return control.pileOptions
        if(!control.cardRequest)return []
        const request=control.request
        const selected=control.selected.map(i=>control.options.find(o=>o.index===i)).filter(o=>!!o)
        const preselected=control.options.filter(o=>o.alreadySelected)
        const list=selected.length || preselected.length ? preselected.concat(selected) : control.options
        return list.map(o=>({code:o.code,option:o}))
    }
    objectName:"cardResponseActions"
    visible:active
    ColumnLayout {
        anchors.fill:parent;spacing:4
        RowLayout {
            Layout.fillWidth:true
            Label {
                Layout.fillWidth:true;font.weight:Font.DemiBold;color:Theme.text;elide:Text.ElideRight
                text:shelf.pile ? shelf.control.pileTitle : shelf.control.request.title || (shelf.control.placeRequest?"选择区域":"选择卡片")
                ToolTip.visible:titleHover.hovered && truncated;ToolTip.text:text
                HoverHandler {id:titleHover}
            }
            Label {
                visible:!shelf.pile && shelf.control.request.message!==26;color:Theme.own
                text:"已选 "+shelf.control.selected.length+" / "+(shelf.control.request.max || 0)
            }
            UiButton {text:"关闭";visible:shelf.pile;onClicked:shelf.control.closePile()}
            UiButton {
                objectName:"expandGallery"
                visible:shelf.control.cardRequest
                text:shelf.expanded?"收起":shelf.control.selected.length?"继续选卡":"展开选卡"
                onClicked:if(shelf.expanded)shelf.control.gallery.close();else shelf.control.showChoices()
            }
        }
        ListView {
            id:strip
            Layout.fillWidth:true;Layout.fillHeight:true
            orientation:ListView.Horizontal;clip:true;spacing:8
            model:shelf.choices
            ScrollBar.horizontal:ScrollBar {policy:ScrollBar.AsNeeded}
            delegate:Column {
                id:entry
                required property var modelData
                required property int index
                width:Math.max(76,card.width+8);spacing:3
                CardTile {
                    id:card
                    objectName:"shelfCard-"+entry.index
                    height:Math.max(24,strip.height-29);width:height*177/254
                    anchors.horizontalCenter:parent.horizontalCenter
                    compact:true
                    cardData:entry.modelData.code ? client.cardInfo(entry.modelData.code) :
                        ({code:0,kind:"hidden",name:"未公开卡片",known:false,empty:false})
                    chosen:!!entry.modelData.option && (entry.modelData.option.alreadySelected===true || shelf.control.selected.includes(entry.modelData.option.index))
                    property int pressedSerial:-1
                    onPressed:pressedSerial=shelf.serial
                    onClicked:{
                        if(pressedSerial!==shelf.serial || !shelf.active)return
                        if(entry.modelData.choices)shelf.control.choosePile(entry.modelData,card)
                        else if(entry.modelData.option)shelf.control.toggle(entry.modelData.option.index)
                    }
                    onHoveredChanged:if(hovered && entry.modelData.code)client.inspectCode(entry.modelData.code)
                    Rectangle {
                        visible:card.chosen;anchors.right:parent.right;width:19;height:19;radius:10;color:Theme.own
                        Text {anchors.centerIn:parent;color:Theme.primaryInk;text:"✓"}
                    }
                }
                Label {
                    width:parent.width;elide:Text.ElideRight;horizontalAlignment:Text.AlignHCenter
                    font.pixelSize:12;color:Theme.secondary
                    text:entry.modelData.choices ? (entry.modelData.choices.length>1?"选择操作":entry.modelData.choices[0].action || "发动效果")
                        : (card.cardData.name || entry.modelData.option?.label || "")
                }
            }
        }
        RowLayout {
            visible:!shelf.pile && (shelf.control.canConfirm || shelf.control.selected.length>0 || shelf.control.request.cancelable===true)
            Layout.fillWidth:true
            UiButton {text:"清空";visible:shelf.control.selected.length>0;onClicked:shelf.control.selected=[]}
            Item {Layout.fillWidth:true}
            UiButton {text:shelf.control.request.cancelLabel || "取消";visible:shelf.control.request.cancelable===true
                onClicked:shelf.control.session.cancelRequest(shelf.serial)}
            UiButton {text:"确认";primary:true;visible:shelf.control.canConfirm;onClicked:shelf.control.confirm()}
        }
    }
}
