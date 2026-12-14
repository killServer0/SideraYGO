import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import "Theme.js" as Theme

ColumnLayout {
    id: picker
    objectName: "cardBackPicker"
    spacing: 10
    readonly property var defaults: ["stardust", "stardust", "stardust", "stardust"]
    readonly property string stardust: Qt.resolvedUrl("art/stardust.png").toString()
    readonly property var positions: ["我方主卡组", "我方额外", "对方主卡组", "对方额外"]
    property var choices: defaults
    property int current: 0

    function choose(key) {
        const next = choices.slice()
        next[current] = key
        choices = next
    }
    function pathFor(key) {
        if (key === "stardust") return stardust
        if (key === "classic") return client.assets.cover || ""
        return key.startsWith("file:") ? key : ""
    }
    function labelFor(key) {
        return key === "stardust" ? "星尘磨砂" : key === "classic" ? "原版" : "本地图片"
    }
    // 未读完或原图失效时，完整背面和透视叠层一起回退到该位置的内置图。
    function sourceFor(index) {
        const slot = previews.count === 4 ? previews.itemAt(index) : null
        return slot?.ready ? slot.path : stardust
    }
    RowLayout {
        Layout.fillWidth: true
        Label { text: "卡背"; font.bold: true }
        Label { text: "选择位置后更换，仅在本机显示"; color: Theme.muted; font.pixelSize: 12 }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 10
        Repeater {
            id: previews
            model: 4
            delegate: AbstractButton {
                id: slot
                required property int index
                objectName: "backSlot-" + index
                readonly property string key: picker.choices[index]
                readonly property string path: picker.pathFor(key)
                readonly property bool ready: preview.status === Image.Ready
                readonly property bool failed: !path || preview.status === Image.Error
                readonly property bool selected: picker.current === index
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                implicitHeight: 116
                hoverEnabled: true
                Accessible.name: picker.positions[index] + " " + picker.labelFor(key)
                onClicked: picker.current = index
                background: Rectangle {
                    radius: 10
                    color: slot.selected ? Theme.buttonHover : Theme.input
                    border.color: slot.selected || slot.hovered ? Theme.accent(slot.Window.window) : Theme.border
                    border.width: slot.selected ? 2 : 1
                }
                contentItem: Row {
                    spacing: 8
                    leftPadding: 9
                    Item {
                        width: 60; height: 86
                        anchors.verticalCenter: parent.verticalCenter
                        Image {
                            id: preview
                            anchors.fill: parent
                            source: Theme.backSource(slot.path)
                            asynchronous: true; mipmap: true
                            sourceSize: Qt.size(354, 508)
                        }
                        Image {
                            anchors.fill: parent
                            source: slot.failed ? picker.stardust : ""
                            mipmap: true
                        }
                    }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6
                        Text { text: picker.positions[slot.index]; color: Theme.text; font.pixelSize: 12 }
                        Text {
                            text: slot.failed ? "已回退默认" : picker.labelFor(slot.key)
                            color: slot.failed ? Theme.error : Theme.secondary
                            font.pixelSize: 12
                        }
                    }
                }
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 6
        Repeater {
            model: ["stardust", "classic"]
            delegate: UiButton {
                required property string modelData
                objectName: "backChoice-" + modelData
                text: picker.labelFor(modelData)
                highlighted: picker.choices[picker.current] === modelData
                enabled: modelData !== "classic" || !!client.assets.cover
                Layout.fillWidth: true
                onClicked: picker.choose(modelData)
            }
        }
        UiButton {
            text: "本地图片…"
            highlighted: picker.choices[picker.current].startsWith("file:")
            onClicked: file.open()
        }
    }
    FileDialog {
        id: file
        title: "选择" + picker.positions[picker.current] + "卡背"
        nameFilters: ["图片 (*.png *.jpg *.jpeg)"]
        onAccepted: picker.choose(selectedFile.toString())
    }
}
