import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme
import "CardTypes.js" as CardTypes

AbstractButton {
    id: result
    required property var modelData
    property bool selected: false
    width: ListView.view ? ListView.view.width - 12 : implicitWidth
    property bool groupStart: false
    implicitHeight: groupStart ? 104 : 76
    topPadding: groupStart ? 34 : 6
    Label {
        visible:result.groupStart
        x:6; y:4; text:"记述卡名"
        color:"#ffbf9f";font.pixelSize:13
    }
    padding: 6
    hoverEnabled: true
    Accessible.name: modelData.name
    background: Rectangle {
        y:result.groupStart?28:0; height:result.height-y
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
            spacing: 1
            Label {
                Layout.fillWidth: true; Layout.minimumWidth: 0
                text: result.modelData.ruby || ""; visible: !!text
                textFormat: Text.PlainText; elide: Text.ElideRight
                color: Theme.secondary; font.pixelSize: 11
            }
            Label {
                Layout.fillWidth: true; Layout.minimumWidth: 0
                text: result.modelData.name; textFormat: Text.PlainText
                color: Theme.text; font.pixelSize: 15; font.bold: true
                wrapMode: Text.Wrap; maximumLineCount: result.modelData.ruby ? 1 : 2; elide: Text.ElideRight
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Label {
                    Layout.fillWidth: true; Layout.minimumWidth: 0; elide: Text.ElideRight
                    text: CardTypes.describe(result.modelData).label + (result.modelData.prints?.length>1 ? "  ·  "+result.modelData.prints.length+" 幅卡图" : "")
                    color: Theme.muted; font.pixelSize: 13
                }
            }
        }
    }
}
