import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import "Theme.js" as Theme

ColumnLayout {
    id: picker
    objectName: "cardBackPicker"
    required property color accent
    spacing: 10
    readonly property var defaults: ["stardust", "stardust", "stardust", "stardust"]
    readonly property string stardust: Qt.resolvedUrl("art/stardust.png").toString()
    readonly property string opponentStardust: Qt.resolvedUrl("art/stardust-violet.png").toString()
    function stardustFor(index) { return index >= 2 ? opponentStardust : stardust }
    // 沿用我方主、额外和对方主、额外四个设置。只在确认选择时合并对应的两个位置。
    property var choices: defaults
    readonly property string selected: selectedFor(-1)
    property int editingSide: -1
    function selectedFor(side) {
        const pair = side < 0 ? choices : choices.slice(side * 2, side * 2 + 2)
        return pair.every(value => value === pair[0]) ? pair[0] : ""
    }
    function choose(key, side = -1) {
        choices = choices.map((old, index) => side < 0 || (index >> 1) === side ? key : old)
    }
    function editLocal(path, side = -1) {
        editingSide = side
        crop.edit(path, selectedFor(side))
    }
    function selectLocal(side) {
        const current = selectedFor(side)
        if (current.startsWith("file:") && previews.itemAt(side === 1 ? 2 : 0)?.ready)
            editLocal(current, side)
        else {
            editingSide = side
            file.open()
        }
    }
    onVisibleChanged: if (!visible) {
        if (crop.visible) crop.reject()
        both.checked = false
    }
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
        Layout.fillWidth: true; spacing: 12
        Label { text: "卡背"; font.pixelSize: 17; font.weight: Font.DemiBold; color: Theme.text }
        Rectangle { height: 1; Layout.fillWidth: true; color: "#284C789F" }
        AbstractButton {
            id: both
            objectName: "backTogether"
            text: "双方一起换"
            checkable: true; hoverEnabled: true
            implicitWidth: 96; implicitHeight: 30
            contentItem: Label {
                text: both.text; font.pixelSize: 14
                horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                color: both.checked || both.hovered ? picker.accent : Theme.secondary
            }
            background: Rectangle { color: both.checked ? Qt.alpha(picker.accent, 0.12) : "transparent"; radius: 6 }
        }
    }
    RowLayout {
        Layout.fillWidth: true; spacing: 16
        Repeater {
            model: 2
            delegate: RowLayout {
                id: band
                required property int index
                readonly property int side: both.checked ? -1 : index
                readonly property int position: index * 2
                readonly property string choice: picker.selectedFor(side)
                readonly property string suffix: index ? "-opponent" : ""
                visible: !both.checked || index === 0
                Layout.fillWidth: true; Layout.preferredWidth: 1; spacing: 7
                Label {
                    visible: !both.checked; Layout.preferredWidth: 43
                    horizontalAlignment: Text.AlignHCenter
                    text: band.index ? "对方" : "我方"
                    color: band.index ? "#d3c1ff" : "#96e7fa"; font.pixelSize: 14
                }
                Repeater {
                    model: ["stardust", "classic", "local"]
                    delegate: AbstractButton {
                        id: option
                        required property string modelData
                        readonly property bool local: modelData === "local"
                        objectName: "backChoice-" + modelData + band.suffix
                        checked: local ? band.choice.startsWith("file:") : band.choice === modelData
                        text: picker.labelFor(modelData)
                        Accessible.name: (both.checked ? "双方" : band.index ? "对方" : "我方") + text
                        Accessible.checkable: true
                        Layout.fillWidth: true; Layout.preferredWidth: 1; implicitHeight: 102
                        enabled: modelData !== "classic" || !!client.assets.cover
                        opacity: enabled ? 1 : 0.45
                        hoverEnabled: true
                        onClicked: local ? picker.selectLocal(band.side) : picker.choose(modelData, band.side)
                        background: Rectangle {
                            radius: 8
                            color: option.hovered || option.visualFocus ? Theme.buttonHover
                                 : option.checked ? Qt.alpha(picker.accent, 0.08) : "#085ca6d4"
                            border.color: option.checked ? Qt.alpha(picker.accent, 0.29) : "transparent"
                        }
                        contentItem: Item {
                            Item {
                                id: art
                                width: both.checked ? 52 : 39; height: both.checked ? 74 : 56
                                x: both.checked ? 15 : (parent.width - width) / 2
                                y: both.checked ? 14 : 9
                                readonly property bool pair: option.modelData === "stardust" && both.checked
                                Image {
                                    anchors.right: parent.right; visible: art.pair
                                    width: art.width * 0.78; height: art.height * 0.78
                                    source: visible ? picker.opponentStardust : ""; mipmap: true
                                }
                                Image {
                                    objectName: "backPreview-" + option.modelData + band.suffix
                                    anchors.bottom: parent.bottom
                                    width: art.pair ? art.width * 0.78 : art.width
                                    height: art.pair ? art.height * 0.78 : art.height
                                    source: option.local ? (option.checked ? Theme.backSource(picker.sourceFor(band.position)) : "")
                                                         : picker.pathFor(option.modelData, band.position)
                                    sourceSize: Qt.size(354, 508); asynchronous: option.local; mipmap: true
                                }
                                ControlIcon {
                                    anchors.centerIn: parent; width: 25; height: width; kind: "import"; ink: Theme.secondary
                                    visible: option.local && !option.checked
                                }
                            }
                            Label {
                                text: option.text; color: option.checked ? picker.accent : Theme.text
                                font.pixelSize: both.checked ? 15 : 13
                                x: both.checked ? 82 : (parent.width - width) / 2
                                y: both.checked ? (parent.height - height) / 2 : 73
                            }
                            ControlIcon {
                                visible: option.checked; kind: "confirm"; ink: picker.accent
                                width: both.checked ? 17 : 12; height: width
                                x: parent.width - width - (both.checked ? 13 : 3)
                                y: both.checked ? (parent.height - height) / 2 : 4
                            }
                        }
                    }
                }
            }
        }
    }
    Label {
        visible: !!text; color: Theme.error; font.pixelSize: 12
        text: previews.count === 4 && [0, 1, 2, 3].some(i => previews.itemAt(i)?.failed)
              ? "图片不可用，已使用星尘磨砂" : ""
    }
    FileDialog {
        id: file
        title: "选择卡背图片"
        nameFilters: ["图片 (*.png *.jpg *.jpeg)"]
        onAccepted: picker.editLocal(selectedFile.toString(), picker.editingSide)
    }
    ImageCropDialog {
        id: crop
        title: "调整卡背"
        prefix: "backCrop"
        aspectRatio: 354 / 508
        sourcePrefix: "image://cardtone/back-edit/"
        onChangeFile: file.open()
        onAccepted: picker.choose(resultPath(), picker.editingSide)
    }
}
