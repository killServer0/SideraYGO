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
            model: [["local","本地 MyCard"],["jp","日文"],["en","英文"],["sc","简中官方"],["ygopro","YGOPro"]]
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
        text: "译名与在线卡图来自百鸽，日英卡文来自 Yaml Yugi。在线卡图按卡号请求并缓存。"
        color: Theme.muted; font.pixelSize: 13; wrapMode: Text.Wrap
    }
    Rectangle {
        Layout.fillWidth: true; Layout.fillHeight: true
        Layout.minimumHeight: 126
        radius: 12; color: Theme.input; border.color: Theme.borderSoft
        readonly property var sample: {
            const language = pane.display.language
            const count = client.cardCount
            return pane.visible ? client.cardInfo(23434538) : ({})
        }
        id: preview
        RowLayout {
            anchors.fill: parent; anchors.margins: 12; spacing: 16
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
                spacing: 4
                Label {
                    text: preview.sample.ruby || ""; visible: !!text
                    textFormat: Text.PlainText; color: Theme.secondary; font.pixelSize: 12
                }
                Label {
                    objectName: "cardDisplayPreviewName"
                    text: preview.sample.name || ""
                    textFormat: Text.PlainText; color: Theme.text; font.pixelSize: 18; font.bold: true
                }
                Label {
                    Layout.fillWidth: true; Layout.minimumWidth: 0
                    text: preview.sample.text || ""
                    textFormat: Text.PlainText; color: Theme.secondary; font.pixelSize: 14
                    wrapMode: Text.Wrap; maximumLineCount: 5; elide: Text.ElideRight
                }
                Item { Layout.fillHeight: true }
            }
        }
    }
}
