import QtQuick
import QtQuick.Controls
import "Theme.js" as Theme

Item {
    id: picker
    required property string title
    required property var options
    required property var amounts
    required property int total
    required property int limit
    required property real maximumWidth
    signal adjust(int index, int delta)
    signal undo()
    signal reset()

    readonly property int slotWidth: 136
    readonly property int sideWidth: prompt.width + actions.width
    readonly property int columns: Math.max(1, Math.floor((maximumWidth - sideWidth) / slotWidth))
    implicitWidth: sideWidth + slotWidth * Math.min(columns, options.length)
    // 加减键下方原有 11 像素留白，溢出时补足拖动区，保持卡图和按钮尺寸。
    readonly property int extraSpace: options.length > columns ? counterBar.hitSize - 11 : 0
    implicitHeight: 188 + extraSpace
    function positionViewAtBeginning() { cards.positionViewAtBeginning() }

    Column {
        id: prompt
        anchors.verticalCenter: parent.verticalCenter
        width: 148
        spacing: 6
        Text {
            width: parent.width - 12
            // 把数量留在动词旁，让指示物名称从下一行开始。
            text: picker.title.replace(/^(移除\s*\d+\s*个)(.+)$/, "$1\n$2")
            textFormat: Text.PlainText
            color: Theme.text
            font.pixelSize: 23; font.bold: true
            fontSizeMode: Text.Fit; minimumPixelSize: 16
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            maximumLineCount: 3; elide: Text.ElideRight
            HoverHandler { id: titleHover }
            ToolTip.visible: truncated && titleHover.hovered
            ToolTip.text: text
        }
        Text {
            objectName: "counterProgress"
            width: parent.width - 12
            text: picker.total + " / " + picker.limit
            horizontalAlignment: Text.AlignHCenter
            color: Theme.own
            font.pixelSize: 26; font.bold: true
            fontSizeMode: Text.HorizontalFit; minimumPixelSize: 16
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.horizontalCenterOffset: -6
            spacing: 4
            Repeater {
                model: picker.limit > 1 && picker.limit <= 6 ? picker.limit : 0
                Rectangle {
                    required property int index
                    width: 13; height: 3
                    color: index < picker.total ? Theme.own : Theme.border
                }
            }
        }
    }

    // 按请求顺序独立计数，同名卡也不能合并。只滚动卡片，进度与撤回始终留在两侧。
    ListView {
        id: cards
        objectName: "counterList"
        anchors.left: prompt.right; anchors.right: actions.left
        height: parent.height
        orientation: ListView.Horizontal
        snapMode: ListView.SnapToItem
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: picker.options
        ScrollBar.horizontal: SideraScrollBar { id: counterBar; largeTarget: true }
        WheelHandler {
            enabled: cards.contentWidth > cards.width
            target: null
            onWheel: event => {
                cards.cancelFlick()
                const delta = event.pixelDelta.y || event.angleDelta.y * picker.slotWidth / 120
                cards.contentX = Math.max(0, Math.min(cards.contentWidth - cards.width, cards.contentX - delta))
                event.accepted = true
            }
        }
        delegate: Item {
            id: slot
            required property var modelData
            required property int index
            readonly property int amount: picker.amounts[index] || 0
            width: picker.slotWidth
            height: cards.height - picker.extraSpace
            CardTile {
                id: tile
                objectName: "counterCard-" + slot.index
                anchors.horizontalCenter: parent.horizontalCenter
                width: height * 177 / 254; height: parent.height - 48
                compact: true
                cardData: client.cardInfo(slot.modelData.code)
                previewByCode: true
                previewContext: [0,1].includes(slot.modelData.relativePlayer)
                    ? {player:slot.modelData.relativePlayer,instance:slot.modelData.instance || 0} : null
                Accessible.name: slot.modelData.label || cardData.name || ""
            }
            Row {
                anchors.top: tile.bottom; anchors.topMargin: 3
                anchors.horizontalCenter: parent.horizontalCenter
                DuelPromptButton {
                    objectName: "counterMinus-" + slot.index
                    width: 34; height: 34
                    text: "−"; enabled: slot.amount > 0
                    onClicked: picker.adjust(slot.index, -1)
                }
                Text {
                    objectName: "counterAmount-" + slot.index
                    width: 62; height: 34
                    text: slot.amount + "/" + slot.modelData.available
                    color: slot.amount ? Theme.own : Theme.text
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    font.pixelSize: 16; font.bold: slot.amount > 0
                    fontSizeMode: Text.HorizontalFit; minimumPixelSize: 10
                }
                DuelPromptButton {
                    objectName: "counterPlus-" + slot.index
                    width: 34; height: 34
                    text: "+"; enabled: slot.amount < slot.modelData.available
                    onClicked: picker.adjust(slot.index, 1)
                }
            }
        }
    }
    Column {
        id: actions
        width: 86
        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
        spacing: 8
        enabled: picker.total > 0
        DuelPromptButton {
            objectName: "counterUndo"
            width: 76; height: 40; x: 10
            text: "撤回"
            onClicked: picker.undo()
        }
        DuelPromptButton {
            objectName: "counterReset"
            width: 76; height: 40; x: 10
            text: "重置"
            onClicked: picker.reset()
        }
    }
}
