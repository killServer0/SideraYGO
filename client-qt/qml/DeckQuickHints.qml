import QtQuick
import QtQuick.Controls
import "Theme.js" as Theme

Item {
    id: bar
    objectName: "deckQuickHints"
    required property Item grid
    required property Item search
    implicitHeight: 36
    readonly property int typeSize: {
        const h = Window.window?.height ?? 940
        return h < 680 ? 16 : h < 820 ? 15 : 14
    }
    readonly property color ink: Qt.lighter(Theme.muted, 1.04)
    readonly property color keyInk: "#addced"
    onVisibleChanged: if (!visible) shortcuts.close()

    component PointerShape: Item {
        id: mouse
        required property int button
        width: 15; height: 20
        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: "transparent"
            border.color: Qt.alpha(bar.keyInk, 0.75)
        }
        Rectangle { x: 1; y: 9; width: 13; height: 1; color: Qt.alpha(bar.keyInk, 0.53) }
        Rectangle { x: 6.5; y: 1; width: 1; height: 8; color: Qt.alpha(bar.keyInk, 0.45) }
        Rectangle {
            visible: mouse.button === Qt.MiddleButton
            x: 5.5; y: 2.5; width: 4; height: 6; radius: 2
            color: Theme.own
        }
        Canvas {
            anchors.fill: parent
            visible: mouse.button !== Qt.MiddleButton
            onPaint: {
                const g = getContext("2d")
                g.reset()
                if (mouse.button === Qt.RightButton) { g.translate(width, 0); g.scale(-1, 1) }
                g.fillStyle = bar.keyInk
                g.beginPath()
                g.moveTo(2, 8)
                g.lineTo(2, 6.5)
                g.quadraticCurveTo(2, 2.5, 6, 1.7)
                g.lineTo(6, 8)
                g.closePath()
                g.fill()
            }
        }
    }
    component Gesture: Row {
        id: gesture
        required property string label
        property int button: Qt.NoButton
        property bool icon: button !== Qt.NoButton
        property string keyName: button === Qt.MiddleButton ? "中键" : button === Qt.LeftButton ? "左键" : "右键"
        readonly property real textWidth: key.implicitWidth + spacing + description.implicitWidth
        readonly property real withIcon: pointer.width + spacing + textWidth
        anchors.verticalCenter: parent.verticalCenter
        spacing: 5
        PointerShape {
            id: pointer
            anchors.verticalCenter: parent.verticalCenter
            visible: gesture.icon
            button: gesture.button
        }
        Text {
            id: key
            anchors.verticalCenter: parent.verticalCenter
            text: gesture.keyName
            color: bar.keyInk
            font.pixelSize: bar.typeSize
            font.weight: Font.Medium
        }
        Text {
            id: description
            anchors.verticalCenter: parent.verticalCenter
            text: gesture.label
            color: bar.ink
            font.pixelSize: bar.typeSize
        }
    }
    component Section: Item {
        height: bar.height
        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left; anchors.right: parent.right
            anchors.leftMargin: 9; anchors.rightMargin: 9
            height: 1; color: Theme.glassLine
        }
    }
    Section {
        id: guide
        objectName: "deckCardHints"
        x: bar.grid.x
        width: bar.grid.width
        Row {
            id: items
            objectName: "deckHintItems"
            x: 13; height: parent.height
            spacing: guide.width < 750 ? 15 : 22
            // 先留出复制、移除、换区和帮助入口，宽裕时再补充拖动与撤销。
            readonly property real space: helpButton.x - x - copyHint.withIcon - removeHint.withIcon
                                          - moveHint.textWidth - 3 * spacing
            Gesture { id: copyHint; objectName: "deckCopyHint"; button: Qt.MiddleButton; label: "复制一张" }
            Gesture { id: removeHint; button: Qt.RightButton; label: "移除" }
            Gesture { id: moveHint; keyName: "Shift + 左键"; label: "移入或移出副卡组" }
            Gesture {
                id: dragHint
                visible: items.space >= textWidth + 9 * bar.typeSize
                keyName: "拖动"; label: "调整顺序"
            }
            Gesture {
                visible: guide.width >= 1000 && items.space >= dragHint.textWidth + items.spacing + textWidth + 12
                keyName: "Ctrl + Z"; label: "撤销"
            }
        }
        ToolButton {
            id: helpButton
            objectName: "deckShortcutButton"
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right; anchors.rightMargin: 6
            width: clue.width + 16; height: parent.height - 2
            hoverEnabled: true
            Accessible.name: "全部快捷键"
            readonly property color ink: hovered || visualFocus || shortcuts.visible ? Theme.own : bar.ink
            onClicked: shortcuts.open()
            background: Item {}
            contentItem: Item {
                Row {
                    id: clue
                    anchors.centerIn: parent
                    spacing: 6
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 19; height: 13; radius: 2
                        border.color: helpButton.ink
                        color: "transparent"
                        Grid {
                            x: 3; y: 3; columns: 5; rowSpacing: 2; columnSpacing: 1
                            Repeater {
                                model: 10
                                Rectangle { width: 2; height: 1; color: helpButton.ink }
                            }
                        }
                        Rectangle { x: 5; y: 9; width: 9; height: 1; color: helpButton.ink }
                    }
                    Text { text: "全部快捷键"; font.pixelSize: bar.typeSize; color: helpButton.ink }
                }
            }
        }
    }
    Section {
        objectName: "deckSearchHints"
        x: bar.search.x
        width: bar.search.width
        Row {
            id: results
            objectName: "searchHintItems"
            anchors.centerIn: parent
            height: parent.height
            spacing: parent.width < 385 ? 13 : 20
            // 直接按两组实际字宽判断，窄栏只收起图标，保留完整的目标卡组名。
            readonly property bool showIcons: regular.withIcon + side.withIcon + spacing + 24 <= parent.width
            Gesture { id: regular; button: Qt.LeftButton; label: "加入主卡组或额外卡组"; icon: results.showIcons }
            Gesture { id: side; button: Qt.RightButton; label: "加入副卡组"; icon: results.showIcons }
        }
    }
    Popup {
        id: shortcuts
        objectName: "deckShortcutPopup"
        closePolicy: parent?.Window.window?.popupPolicy ?? (Popup.CloseOnEscape | Popup.CloseOnPressOutside)
        x: guide.x + helpButton.x + helpButton.width - width
        y: -height - 4
        width: 438
        padding: 16
        focus: true
        modal: true
        dim: false
        background: AstralGlass { floating: true; tintOpacity: 0.90 }
        component Hint: Row {
            id: hint
            required property string keyText
            required property string action
            spacing: 14
            Rectangle {
                width: 116; height: 26; radius: 6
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
                IconAction {
                    objectName: "closeDeckShortcuts"
                    anchors.right: parent.right
                    width: 26; height: 26; iconSize: 16
                    text: "关闭快捷键说明"; symbol: "close"
                    onClicked: shortcuts.close()
                }
            }
            Label { text: "卡组内"; color: Theme.gold; font.pixelSize: 13; font.bold: true }
            Hint { keyText: "中键（按下滚轮）"; action: "在原卡旁复制一张（同名卡合计最多三张）" }
            Hint { keyText: "右键"; action: "移除一张" }
            Hint { keyText: "Shift + 左键"; action: "移入或移出副卡组" }
            Hint { keyText: "拖动"; action: "调整顺序或移动到目标区域" }
            Hint { keyText: "Ctrl + Z"; action: "撤销上一步" }
            Rectangle { width: parent.width; height: 1; color: Theme.borderSoft }
            Label { text: "检索结果"; color: Theme.gold; font.pixelSize: 13; font.bold: true }
            Hint { keyText: "左键"; action: "加入主卡组或额外卡组" }
            Hint { keyText: "右键"; action: "加入副卡组" }
            Hint { keyText: "拖动"; action: "加入目标区域" }
        }
    }
}
