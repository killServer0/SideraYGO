import QtQuick
import QtQuick.Controls
import "Theme.js" as Theme

Item {
    id: grid
    required property var editor
    required property Item dragLayer
    signal inspect(var card)

    readonly property var sections: visible ? editor.sections : []
    readonly property int gap: width >= 800 ? 4 : 3
    readonly property int inset: 10
    readonly property int heading: height >= 700 ? 44 : 36
    readonly property int zoneGap: 8
    // 换备过程允许临时移入、移出卡片。按主卡组容量排版，避免跨行时带动额外和副卡组。
    readonly property int mainCount: editor.siding ? 60 : sections.length ? Math.min(60, sections[0].cards.length) : 0
    readonly property int available: height - 3 * (heading + inset) - 2 * zoneGap
    // 以 10 × 4 主卡和两行 15 张为基准，宽屏多出的空间给检索区。
    readonly property real maximumSpan: 2 * inset + (available + 16) * 177 / 254 / (4 / 10 + 2 / 15)

    // 同时预算行数和列数，较高的窗口允许多排一行，避免末行只放一张。
    function fit(rows) {
        const columns = Math.ceil(Math.max(40, mainCount) / rows)
        const span = width - 2 * inset + gap
        const small = Math.max(10, Math.floor(Math.min(span, maximumSpan - 2 * inset) / 15) - gap)
        const smallHeight = Math.round(small * 254 / 177)
        const rowHeight = (available - 2 * smallHeight + gap) / rows - gap
        const large = Math.max(10, Math.floor(Math.min(span / columns - gap, rowHeight * 177 / 254)))
        return {rows, columns, large, small}
    }
    readonly property var layout: {
        let best = fit(4)
        if (mainCount > 40 || height > width * 1.25) {
            const five = fit(5)
            if (five.large > best.large) best = five
        }
        if (mainCount >= 55) {
            const six = fit(6)
            if (six.large > best.large) best = six
        }
        return best
    }
    readonly property int smallHeight: Math.round(layout.small * 254 / 177)
    readonly property int rowGap: Math.max(gap, Math.min(9,
        Math.floor((available - 2 * smallHeight - layout.rows * Math.round(layout.large * 254 / 177)) / (layout.rows - 1))))
    readonly property int mainHeight: layout.rows * (Math.round(layout.large * 254 / 177) + rowGap) - rowGap
    readonly property int spare: Math.max(0, available - mainHeight - 2 * smallHeight)
    readonly property int shortSection: heading + smallHeight + inset + Math.floor(spare / 4)

    Repeater {
        model: grid.sections
        delegate: Rectangle {
            id: section
            required property var modelData
            required property int index
            readonly property int zoneIndex: index
            readonly property int columns: index === 0 ? grid.layout.columns : 15
            readonly property int tileWidth: index === 0 ? grid.layout.large : grid.layout.small
            readonly property int tileHeight: Math.round(tileWidth * 254 / 177)
            readonly property color accent: [Theme.own, Theme.gold, Theme.link][index]
            width: grid.width
            height: index === 0 ? grid.height - 2 * (grid.shortSection + grid.zoneGap) : grid.shortSection
            y: index === 0 ? 0 : grid.height - height - (2 - index) * (height + grid.zoneGap)
            color: drop.containsDrag ? Theme.chatOwn : Theme.input
            radius: 8
            border.color: drop.containsDrag ? accent : "#404b55"

            Rectangle {
                x: 1; y: 1
                width: parent.width - 2
                height: grid.heading - 7
                radius: 7
                color: Theme.buttonDisabled
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 8; color: parent.color }
            }
            Row {
                x: grid.inset + 2
                height: grid.heading - 6
                spacing: 9
                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 3; height: 14; radius: 1; color: section.accent }
                Label { anchors.verticalCenter: parent.verticalCenter; text: section.modelData.name; color: Theme.text; font.pixelSize: 14; font.bold: true }
                Label { anchors.verticalCenter: parent.verticalCenter; text: section.modelData.cards.length; color: section.accent; font.pixelSize: 16; font.bold: true }
            }
            Row {
                visible: section.index === 0
                anchors.right: parent.right
                anchors.rightMargin: grid.inset + 2
                height: grid.heading - 6
                spacing: 16
                Repeater {
                    model: ["怪兽", "魔法", "陷阱"]
                    delegate: Label {
                        required property int index
                        required property string modelData
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData + "  " + section.modelData.cards.filter(c => c.type & (1 << index)).length
                        color: ["#e1bd92", Theme.own, "#e5aeca"][index]
                        font.pixelSize: 12
                    }
                }
            }
            GridView {
                id: cards
                objectName: "editorZone-" + section.index
                cellWidth: section.tileWidth + grid.gap
                readonly property int rowGap: section.index === 0 ? grid.rowGap : grid.gap
                cellHeight: section.tileHeight + rowGap
                width: cellWidth * section.columns
                height: cellHeight * (section.index === 0 ? grid.layout.rows : 1)
                x: Math.round((parent.width - width + grid.gap) / 2)
                y: grid.heading + Math.max(0, Math.floor((parent.height - grid.heading - grid.inset - height + rowGap) / 2))
                clip: true
                model: section.modelData.cards
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar {}
                delegate: Item {
                    id: deckCard
                    required property var modelData
                    required property int index
                    width: section.tileWidth
                    height: section.tileHeight
                    Item {
                        id: proxy
                        width: section.tileWidth
                        height: section.tileHeight
                        z: 1000
                        property int fromZone: section.zoneIndex
                        property int fromIndex: deckCard.index
                        property int code: deckCard.modelData.code
                        Drag.active: mouse.drag.active; Drag.source: proxy; Drag.keys: ["deckCard"]
                        Drag.onActiveChanged: if(Drag.active)client.playUiSound("cardpick")
                        Drag.hotSpot.x: width/2; Drag.hotSpot.y: height/2
                        states: State { when: mouse.drag.active; ParentChange { target: proxy; parent: grid.dragLayer } }
                        CardTile {
                            anchors.fill: parent
                            compact: true
                            cardData: deckCard.modelData
                            edgeColor: mouse.containsMouse ? section.accent : Theme.input
                        }
                        DeckLimitMarker {
                            objectName: "deckLimit-" + section.index + "-" + deckCard.index
                            x: 1; y: 1
                            limit: deckCard.modelData.limit
                        }
                    }
                    MouseArea {
                        id: mouse
                        objectName: "editorCardMouse-" + section.index + "-" + deckCard.index
                        preventStealing: true
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | (grid.editor.siding ? 0 : Qt.MiddleButton)
                        z: 1001
                        drag.target: (pressedButtons & Qt.MiddleButton) ? null : proxy
                        drag.smoothed: false
                        onEntered: grid.inspect(deckCard.modelData)
                        onReleased: { if (drag.active && proxy.Drag.drop()!==Qt.IgnoreAction)client.playUiSound("carddrop"); proxy.x = 0; proxy.y = 0 }
                        onClicked: event => {
                            grid.inspect(deckCard.modelData)
                            grid.forceActiveFocus()
                            const right = event.button === Qt.RightButton
                            if (event.button === Qt.MiddleButton) {
                                grid.editor.duplicateCard(section.index, deckCard.index)
                            } else if (grid.editor.siding ? right : !right && (event.modifiers & Qt.ShiftModifier)) {
                                const target = section.index === 2 ? (Theme.extraDeckType(deckCard.modelData) ? 1 : 0) : 2
                                grid.editor.move(section.index, deckCard.index, target)
                            } else if (right) {
                                grid.editor.remove(section.index, deckCard.index)
                            }
                        }
                    }
                }
            }
            Label {
                visible: cards.count === 0
                anchors.centerIn: cards
                text: "拖入卡片"
                color: Theme.muted
            }
            DropArea {
                id: drop; objectName: "editorDrop-"+section.zoneIndex; anchors.fill: parent; keys: ["deckCard","searchCard"]
                onDropped: event=>{
                    if(!grid.enabled)return
                    const source=event.source
                    // 延后修改模型，避免在正在处理拖放的委托中销毁它自身。
                    const from=source.fromZone,at=source.fromIndex,code=source.code,to=section.zoneIndex
                    grid.forceActiveFocus()
                    const editor = grid.editor
                    Qt.callLater(()=>{if(from>=0)editor.move(from,at,to);else editor.add(code,to)})
                    event.acceptProposedAction()
                }
            }
        }
    }

    ToolButton {
        id: helpButton
        objectName: "deckShortcutButton"
        x: 102
        y: (grid.heading - 6 - height) / 2
        width: 30; height: 30
        visible: !grid.editor.siding
        onVisibleChanged: if (!visible) shortcuts.close()
        Accessible.name: "组卡快捷键"
        ToolTip.visible: hovered && !shortcuts.visible
        ToolTip.text: "组卡快捷键"
        background: Rectangle {
            anchors.centerIn: parent
            width: 21; height: 21; radius: 11
            color: helpButton.hovered || shortcuts.visible ? Theme.buttonHover : Theme.button
            border.color: helpButton.hovered || helpButton.visualFocus || shortcuts.visible ? Theme.own : Theme.border
        }
        contentItem: Text {
            text: "?"
            font.pixelSize: 15; font.bold: true
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            color: Theme.own
        }
        onClicked: shortcuts.open()
    }
    Popup {
        id: shortcuts
        objectName: "deckShortcutPopup"
        x: helpButton.x
        y: grid.heading
        width: 390
        padding: 16
        focus: true
        modal: true
        dim: false
        background: Rectangle { radius: 12; color: "#101e39"; border.color: "#506584" }
        component Hint: Row {
            id: hint
            required property string keyText
            required property string action
            spacing: 14
            Rectangle {
                width: 104; height: 26; radius: 6
                color: Theme.button
                border.color: Theme.borderSoft
                Text { anchors.centerIn: parent; text: hint.keyText; color: Theme.own; font.pixelSize: 13; font.bold: true }
            }
            Text { anchors.verticalCenter: parent.verticalCenter; text: hint.action; color: Theme.text; font.pixelSize: 14 }
        }
        contentItem: Column {
            spacing: 8
            Item {
                width: parent.width; height: 26
                Label { anchors.verticalCenter: parent.verticalCenter; text: "组卡快捷键"; color: Theme.text; font.pixelSize: 17; font.bold: true }
                UiButton {
                    objectName: "closeDeckShortcuts"
                    anchors.right: parent.right
                    width: 26; height: 26; padding: 0; leftPadding: 0; rightPadding: 0
                    text: "×"; font.pixelSize: 18
                    Accessible.name: "关闭快捷键说明"
                    onClicked: shortcuts.close()
                }
            }
            Label { text: "卡组内"; color: Theme.gold; font.pixelSize: 13; font.bold: true }
            Hint { keyText: "中键"; action: "在原卡旁复制一张（最多三张）" }
            Hint { keyText: "右键"; action: "移除一张" }
            Hint { keyText: "Shift + 左键"; action: "主卡组或额外卡组 ↔ 副卡组" }
            Hint { keyText: "拖动"; action: "移动到目标区域" }
            Hint { keyText: "Ctrl + Z"; action: "撤销上一步" }
            Rectangle { width: parent.width; height: 1; color: Theme.borderSoft }
            Label { text: "检索结果"; color: Theme.gold; font.pixelSize: 13; font.bold: true }
            Hint { keyText: "左键"; action: "加入主卡组或额外卡组" }
            Hint { keyText: "右键"; action: "加入副卡组" }
            Hint { keyText: "拖动"; action: "加入目标区域" }
        }
    }
}
