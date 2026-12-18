import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

ColumnLayout {
    id: pane
    readonly property var display: client.cardDisplay
    spacing: 12
    RowLayout {
        Layout.fillWidth: true
        Label { text: "卡片展示名"; font.pixelSize: 16; font.bold: true }
        Item { Layout.fillWidth: true }
        Label { text: pane.display.status; color: Theme.secondary; font.pixelSize: 13 }
        UiButton {
            text: "更新译名与卡文"
            enabled: !pane.display.busy && pane.display.language !== "local"
            onClicked: pane.display.refresh()
        }
    }
    GridLayout {
        Layout.fillWidth: true
        columns: 4
        rowSpacing: 8; columnSpacing: 8
        Repeater {
            model: [["local","YGOPro"],["sc_name","简中官方"],["md_name","Master Duel"],["nwbbs_n","NWBBS"],
                    ["cnocg_n","CNOCG"],["jp_name","日文"],["en_name","英文"]]
            UiButton {
                required property var modelData
                objectName: "cardName-" + modelData[0]
                Layout.fillWidth: true; Layout.preferredWidth: 1; implicitHeight: 38
                text: modelData[1]
                enabled: !pane.display.busy
                checked: pane.display.language === modelData[0]
                onClicked: pane.display.language = modelData[0]
            }
        }
    }
    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.borderSoft }
    Label { text: "卡图来源"; font.pixelSize: 16; font.bold: true }
    RowLayout {
        Layout.fillWidth: true; spacing: 8
        Repeater {
            model: [["local","YGOPro 标清"],["ygopro","YGOPro 高清"],["jp","日文"],["en","英文"],["sc","简中官方"]]
            UiButton {
                required property var modelData
                objectName: "cardArt-" + modelData[0]
                Layout.fillWidth: true; Layout.preferredWidth: 1; implicitHeight: 38
                text: modelData[1]
                checked: pane.display.pictures === modelData[0]
                onClicked: pane.display.pictures = modelData[0]
            }
        }
    }
    Label {
        Layout.fillWidth: true
        text: "百鸽提供译名和在线卡图，Yaml Yugi 提供简中、日英卡文。在线卡图按卡号请求并缓存。"
        color: Theme.muted; font.pixelSize: 13; wrapMode: Text.Wrap
    }
    RowLayout {
        Layout.fillWidth: true; Layout.fillHeight: true
        Layout.minimumHeight: 126
        spacing: 10
        Repeater {
            // 两张卡的译名组合可以区分五套中文来源。
            model: [31425736, 11587414]
            Rectangle {
                id: preview
                required property int modelData
                Layout.fillWidth: true; Layout.preferredWidth: 1
                Layout.fillHeight: true
                radius: 12; color: Theme.input; border.color: Theme.borderSoft
                readonly property var sample: {
                    const language = pane.display.language
                    const count = client.cardCount
                    return pane.visible ? client.cardInfo(modelData) : ({})
                }
                RowLayout {
                    anchors.fill: parent; anchors.margins: 10; spacing: 10
                    CardImage {
                        Layout.preferredHeight: parent.height
                        Layout.preferredWidth: Math.round(parent.height * 177 / 254)
                        record: preview.sample
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true; mipmap: true
                        sourceSize: Qt.size(354,508)
                    }
                    ColumnLayout {
                        Layout.fillWidth: true; Layout.fillHeight: true
                        Layout.minimumWidth: 0
                        spacing: 3
                        Label {
                            objectName: "previewRuby-" + preview.modelData
                            Layout.fillWidth: true
                            visible: pane.display.language === "jp_name"
                            Layout.preferredHeight: 16
                            text: preview.sample.ruby || ""
                            textFormat: Text.PlainText; color: Theme.secondary; font.pixelSize: 12
                        }
                        Label {
                            objectName: "previewName-" + preview.modelData
                            Layout.fillWidth: true
                            text: preview.sample.name || ""
                            textFormat: Text.PlainText; color: Theme.text; font.pixelSize: 16; font.bold: true
                            elide: Text.ElideRight
                        }
                        Label {
                            objectName: "previewText-" + preview.modelData
                            Layout.fillWidth: true; Layout.fillHeight: true
                            Layout.minimumWidth: 0; Layout.minimumHeight: 0
                            text: preview.sample.text || ""
                            textFormat: Text.PlainText; color: Theme.secondary; font.pixelSize: 14
                            wrapMode: Text.Wrap; elide: Text.ElideRight
                        }
                    }
                }
            }
        }
    }
}
