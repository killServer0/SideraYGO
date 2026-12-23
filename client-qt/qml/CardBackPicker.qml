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
    readonly property string opponentStardust: Qt.resolvedUrl("art/stardust-violet.png").toString()
    function stardustFor(index) { return index >= 2 ? opponentStardust : stardust }
    // 兼容旧配置的四个键，主动选择后统一写入。
    property var choices: defaults
    readonly property string selected: choices.every(value => value === choices[0]) ? choices[0] : ""
    function choose(key) { choices = [key, key, key, key] }
    function editLocal(path) { crop.edit(path, selected) }
    onVisibleChanged: if (!visible && crop.visible) crop.reject()
    function pathFor(key, index = 0) {
        if (key === "stardust") return stardustFor(index)
        if (key === "classic") return client.assets.cover || ""
        return key.startsWith("file:") ? key : ""
    }
    function labelFor(key) {
        return key === "stardust" ? "星尘磨砂" : key === "classic" ? "原版" : "本地图片"
    }
    // 未读完或原图失效时，完整背面和透视叠层一起回退到该位置的内置图。
    function sourceFor(index) {
        const slot = previews.count === 4 ? previews.itemAt(index) : null
        return slot?.ready ? slot.path : stardustFor(index)
    }
    Repeater {
        id: previews
        model: 4
        delegate: Image {
            required property int index
            objectName: "backSlot-" + index
            visible: false
            readonly property string path: picker.pathFor(picker.choices[index], index)
            readonly property bool ready: status === Image.Ready
            readonly property bool failed: !path || status === Image.Error
            source: Theme.backSource(path)
            asynchronous: true; sourceSize: Qt.size(354,508)
        }
    }
    RowLayout {
        Label { text: "卡背"; font.pixelSize: 15; font.bold: true }
        Label {
            visible: !!text; color: picker.selected ? Theme.error : Theme.secondary; font.pixelSize: 12
            text: !picker.selected ? "沿用分区设置" : previews.itemAt(0)?.failed ? "图片不可用，已使用星尘磨砂" : ""
        }
    }
    RowLayout {
        Layout.fillWidth: true; spacing: 10
        Repeater {
            model: ["stardust", "classic", "local"]
            delegate: AbstractButton {
                id: option
                required property string modelData
                readonly property bool local: modelData === "local"
                readonly property bool selected: local ? picker.selected.startsWith("file:") : picker.selected === modelData
                objectName: "backChoice-" + modelData
                text: picker.labelFor(modelData)
                checked: selected
                Accessible.checkable: true
                readonly property color accent: Theme.accent(option.Window.window)
                enabled: modelData !== "classic" || !!client.assets.cover
                opacity: enabled ? 1 : 0.45
                Layout.fillWidth: true; Layout.preferredWidth: 1; implicitHeight: 108
                hoverEnabled: true
                onClicked: {
                    if (!local) picker.choose(modelData)
                    else if (selected && previews.itemAt(0)?.ready) picker.editLocal(picker.selected)
                    else file.open()
                }
                background: Rectangle {
                    color: option.hovered || option.visualFocus ? Theme.buttonHover : "transparent"
                    Rectangle {
                        anchors.bottom: parent.bottom
                        width: parent.width; height: 2
                        visible: option.selected; color: option.accent
                    }
                    ControlIcon {
                        anchors.right: parent.right; anchors.rightMargin: 13; anchors.verticalCenter: parent.verticalCenter
                        width: 18; height: width; kind: "confirm"; ink: option.accent; visible: option.selected
                    }
                }
                contentItem: Row {
                    leftPadding: 16; spacing: 14
                    Item {
                        width: 56; height: 80; anchors.verticalCenter: parent.verticalCenter
                        Image {
                            anchors.right: parent.right
                            visible: option.modelData === "stardust"
                            width: 43; height: 62
                            source: visible ? picker.opponentStardust : ""
                            sourceSize: Qt.size(168,240); mipmap: true
                        }
                        Image {
                            id: art
                            objectName: "backPreview-" + option.modelData
                            anchors.left: parent.left; anchors.bottom: parent.bottom
                            width: option.modelData === "stardust" ? 43 : parent.width
                            height: option.modelData === "stardust" ? 62 : parent.height
                            source: option.local ? (option.selected ? Theme.backSource(picker.sourceFor(0)) : "") : picker.pathFor(option.modelData)
                            sourceSize: option.local ? Qt.size(354,508) : Qt.size(168,240)
                            asynchronous: option.local; mipmap: true
                        }
                        ControlIcon {
                            anchors.centerIn: parent; width: 28; height: width; kind: "import"; ink: Theme.secondary
                            visible: option.local && !option.selected
                        }
                    }
                    Label { anchors.verticalCenter: parent.verticalCenter; text: option.text; font.pixelSize: 14; color: option.selected ? option.accent : Theme.text }
                }
            }
        }
    }
    FileDialog {
        id: file
        title: "选择卡背图片"
        nameFilters: ["图片 (*.png *.jpg *.jpeg)"]
        onAccepted: picker.editLocal(selectedFile.toString())
    }
    ImageCropDialog {
        id: crop
        title: "调整卡背"
        prefix: "backCrop"
        aspectRatio: 354 / 508
        sourcePrefix: "image://cardtone/back-edit/"
        onChangeFile: file.open()
        onAccepted: picker.choose(resultPath())
    }
}
