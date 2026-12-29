import QtQuick
import QtQuick.Controls
import "Theme.js" as Theme

// 书房底图的 1920 × 1080 坐标。镜头、底座和玻璃板共用同一组比例。
Item {
    id: room
    objectName: "observatory"
    required property var box
    required property real illumination
    required property bool canChoose
    readonly property bool selecting: picker.visible
    signal deckChosen(url file)
    signal newDeckRequested()
    readonly property real sx: width / 1920
    readonly property real sy: height / 1080
    readonly property point lens: Qt.point(x + 1546 * sx, y + 328 * sy)
    readonly property bool lit: choose.hovered || sphere.hovered || choose.visualFocus || selecting
    visible: opacity > 0
    onCanChooseChanged: if (!canChoose) picker.close()

    Image {
        anchors.fill: parent
        source: "art/observatory/reading.webp"
        mipmap: true
    }
    Image {
        source: "art/observatory/rays.webp"
        x: 1095 * room.sx; y: 61 * room.sy
        width: 565 * room.sx; height: 529 * room.sy
        opacity: room.illumination * (room.lit ? 1 : 0.8)
        Behavior on opacity { enabled: room.illumination === 1; NumberAnimation { duration: 110 } }
        mipmap: true
    }
    AbstractButton {
        id: sphere
        objectName: "observatorySphere"
        x: 1462 * room.sx; y: 205 * room.sy
        width: 320 * room.sx; height: 420 * room.sy
        enabled: room.canChoose
        focusPolicy: Qt.NoFocus
        hoverEnabled: true
        Accessible.name: choose.Accessible.name
        background: null
        contentItem: null
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        onClicked: picker.showDecks()
    }
    AbstractButton {
        id: choose
        objectName: "observatoryCase"
        x: 1430 * room.sx; y: 625 * room.sy
        width: 390 * room.sx; height: 124 * room.sy
        enabled: room.canChoose
        hoverEnabled: true
        padding: 0
        text: room.box.deckName
        Accessible.name: "切换卡组，当前卡组为" + text
        onClicked: picker.showDecks()
        ToolTip.visible: hovered && !room.selecting && room.box.showTitleTip && title.text !== text
        ToolTip.text: text
        ToolTip.delay: 450
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        background: Item {
            Image {
                x: -35 * room.sx; y: -15 * room.sy
                width: 460 * room.sx; height: 185 * room.sy
                source: "art/observatory/selector.webp"
                mipmap: true
            }
            Rectangle {
                x: parent.width * 0.035; width: parent.width * 0.93; height: 2
                color: "#fff1bc"; opacity: room.lit ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 110 } }
            }
        }
        contentItem: Item {
            CardImage {
                x: 57 * room.sx; y: 28 * room.sy
                width: 43 * room.sx; height: 62 * room.sy
                rotation: 13
                record: client.deckEditor.sections[0]?.cards[0] || ({})
                thumbnail: true
                asynchronous: true
                mipmap: true
            }
            DeckTitle {
                id: title
                x: 119 * room.sx; width: 200 * room.sx
                y: 17 * room.sy; height: 46 * room.sy
                fullName: choose.text
                maximumLineCount: 1
                font.pixelSize: Math.max(15, Math.round(26 * room.sy))
                font.bold: true
                color: "#ffedc5"
                verticalAlignment: Text.AlignVCenter
            }
            Text {
                x: title.x; y: 63 * room.sy
                text: "切换卡组"
                color: room.lit ? "#fff8e3" : "#bfe4ff"
                font.pixelSize: Math.max(13, Math.round(20 * room.sy))
            }
            Text {
                x: 326 * room.sx; y: 17 * room.sy
                width: 34 * room.sx; height: 46 * room.sy
                text: "❯"; rotation: room.selecting ? 90 : -90
                font.pixelSize: Math.max(13, 22 * room.sy)
                color: "#f4cb84"
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
        }
    }

    Popup {
        id: picker
        objectName: "observatoryDeckPicker"
        modal: true
        focus: true
        padding: 14
        width: Math.max(322, 508 * room.sx)
        height: Math.min(choose.y - 74, Math.max(340, 516 * room.sy))
        x: Math.min(room.width - width - 10, choose.x + (choose.width - width) / 2)
        y: choose.y - height - 8
        closePolicy: room.Window.window?.popupPolicy ?? (Popup.CloseOnEscape | Popup.CloseOnPressOutside)
        Overlay.modal: Rectangle { color: "#36010419" }
        background: Rectangle { radius: 8; color: "#fc071627"; border.color: "#cba76b" }
        enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 100 } }
        property var files: []
        readonly property string query: search.text.trim().toLowerCase()
        function showDecks() {
            if (!room.canChoose || visible) return
            search.clear()
            files = client.deckFiles()
            open()
            list.positionViewAtBeginning()
            search.forceActiveFocus()
        }
        // 关闭时会销毁列表项，后续的草稿确认和切换由弹窗持有。
        function selectDeck(file) {
            const change = !room.box.isCurrent(file)
            close()
            if (change) room.deckChosen(file)
        }
        // 新建入口与旧立体牌桌的「新建卡组」走同一个首页动作：先收起列表，再由首页处理草稿确认并进入组卡器。
        function createDeck() {
            if (!room.canChoose) return
            close()
            room.newDeckRequested()
        }
        onClosed: files = []
        contentItem: Column {
            spacing: 6
            Label {
                height: 34
                text: "选择卡组   " + list.count
                font.pixelSize: 18; font.bold: true; color: "#ffedc5"
                verticalAlignment: Text.AlignVCenter
                width: parent.width
                AbstractButton {
                    objectName: "closeStudyPicker"
                    width: 34; height: 34
                    hoverEnabled: true
                    background: null
                    contentItem: Text {
                        text: "×"; font.pixelSize: 23
                        color: parent.hovered ? "white" : Theme.secondary
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    text: "关闭"
                    onClicked: picker.close()
                }
            }
            TextField {
                id: search
                objectName: "studyDeckSearch"
                width: parent.width; height: 36
                placeholderText: "搜索卡组名"
                placeholderTextColor: Theme.secondary
                font.pixelSize: 15
                color: Theme.text
                background: Rectangle { radius: 4; color: "#040f1e"; border.color: "#466384" }
                onTextChanged: list.positionViewAtBeginning()
            }
            ListView {
                id: list
                objectName: "studyDeckList"
                width: parent.width; height: parent.height - y - newDeck.height - 6
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: picker.query ? picker.files.filter(d => d.name.toLowerCase().includes(picker.query)) : picker.files
                ScrollBar.vertical: ScrollBar { policy: list.contentHeight > list.height ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff }
                Label {
                    anchors.centerIn: parent; visible: !list.count
                    text: picker.files.length ? "没有找到匹配的卡组" : "暂无卡组"
                    color: Theme.secondary
                }
                delegate: AbstractButton {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool current: room.box.isCurrent(modelData.file)
                    objectName: "studyDeck-" + index
                    width: list.width - 10; height: Math.max(40, list.height / 6)
                    hoverEnabled: true
                    text: modelData.name
                    padding: 0
                    background: Rectangle {
                        color: row.hovered || row.visualFocus ? "#264665" : "transparent"
                        radius: 4
                    }
                    contentItem: Item {
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            x: 5; text: row.current ? "✓" : ""; color: "#ffda8e"
                        }
                        DeckTitle {
                            id: name
                            anchors.left: parent.left; anchors.leftMargin: 25
                            anchors.right: counts.left; anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            maximumLineCount: 1
                            fullName: row.text
                            font.pixelSize: 15; font.bold: row.current
                            color: row.current ? "#ffda8e" : Theme.text
                        }
                        Text {
                            id: counts
                            anchors.right: parent.right; anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            font.pixelSize: 13; color: row.current ? "#ffda8e" : Theme.secondary
                            text: row.modelData.counts || ""
                        }
                    }
                    ToolTip.visible: hovered && name.text !== text
                    ToolTip.text: text
                    ToolTip.delay: 450
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    onClicked: picker.selectDeck(modelData.file)
                }
            }
            // 次要操作用浮字：与卡组行共用左对齐和悬停底色，以细线同可选卡组分开。
            AbstractButton {
                id: newDeck
                objectName: "studyNewDeck"
                width: parent.width; height: 36
                hoverEnabled: true
                padding: 0
                enabled: room.canChoose
                text: "新建卡组"
                Accessible.name: "新建卡组"
                background: Rectangle {
                    radius: 4
                    color: newDeck.hovered || newDeck.visualFocus ? "#264665" : "transparent"
                    Rectangle {
                        anchors.top: parent.top
                        width: parent.width; height: 1
                        color: "#466384"; opacity: newDeck.enabled ? 0.7 : 0.35
                    }
                }
                contentItem: Item {
                    ControlIcon {
                        objectName: "studyNewDeckIcon"
                        kind: "new"; width: 18; height: 18
                        x: 6; anchors.verticalCenter: parent.verticalCenter
                        ink: newDeck.hovered || newDeck.visualFocus ? "#fff8e3" : "#bfe4ff"
                        opacity: newDeck.enabled ? 1 : 0.45
                    }
                    Text {
                        objectName: "studyNewDeckLabel"
                        x: 26; anchors.verticalCenter: parent.verticalCenter
                        text: newDeck.text
                        font.pixelSize: 15; font.bold: true
                        color: newDeck.hovered || newDeck.visualFocus ? "#fff8e3" : "#bfe4ff"
                        opacity: newDeck.enabled ? 1 : 0.45
                    }
                }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                onClicked: picker.createDeck()
            }
        }
    }
}
