import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme
import "CardTypes.js" as CardTypes

AbstractButton {
    id: result
    required property var modelData
    property bool showCode: true
    property bool selected: false
    width: ListView.view ? ListView.view.width - 12 : implicitWidth
    implicitHeight: 76
    padding: 6
    hoverEnabled: true
    Accessible.name: modelData.name
    background: Rectangle {
        radius: 7
        color: result.selected ? Qt.alpha(Theme.own,0.14)
            : result.hovered ? Theme.buttonHover : Theme.input
        border.color: result.selected ? Theme.own : "transparent"
    }
    contentItem: RowLayout {
        spacing: 10
        CardTile {
            Layout.preferredWidth: 44; Layout.preferredHeight: 63
            cardData: result.modelData; compact: true; enabled: false
        }
        ColumnLayout {
            Layout.fillWidth: true
            Label {
                Layout.fillWidth: true; Layout.minimumWidth: 0
                text: result.modelData.name; textFormat: Text.PlainText
                color: Theme.text; font.pixelSize: 15; font.bold: true
                wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Label {
                    visible: !!result.modelData.mentioned
                    text: "记述卡名"
                    color: "#ffbf9f"; font.pixelSize: 13
                }
                Label {
                    Layout.fillWidth: true; Layout.minimumWidth: 0; elide: Text.ElideRight
                    text: CardTypes.describe(result.modelData).label + (result.showCode ? "  ·  " + result.modelData.code : "")
                    color: Theme.muted; font.pixelSize: 13
                }
            }
        }
    }
}
