import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme
import "CardTypes.js" as CardTypes

AbstractButton {
    id: result
    required property var modelData
    readonly property bool monster: !!(modelData.type & 1)
    readonly property bool link: !!(modelData.type & 0x4000000)
    function stat(value) {
        return value >= 0 ? String(value) : "?"
    }
    property bool selected: false
    width: ListView.view ? ListView.view.width - 12 : implicitWidth
    property string groupTitle: ""
    readonly property bool groupStart: groupTitle.length > 0
    enum Metrics { RowHeight = 76 }
    implicitHeight: CardSearchResult.RowHeight + (groupStart ? 28 : 0)
    topPadding: groupStart ? 34 : 6
    Label {
        visible:result.groupStart
        x:6; y:4; text:result.groupTitle
        color:"#ffbf9f";font.pixelSize:13
    }
    padding: 6
    hoverEnabled: true
    Accessible.name: modelData.name
    background: Rectangle {
        y:result.groupStart?28:0; height:result.height-y
        color: result.selected ? Qt.alpha(Theme.accent(Window.window), 0.14)
            : result.hovered ? Theme.buttonHover : "transparent"
        Rectangle { visible: result.selected; width: 2; height: parent.height; color: Theme.accent(Window.window) }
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
                Layout.minimumWidth: 0
                spacing: 6
                AttributeBadge {
                    visible: result.monster && attribute > 0 && !(attribute & (attribute - 1))
                    Layout.preferredWidth: 21; Layout.preferredHeight: 21
                    attribute: result.modelData.baseAttribute || 0
                    label: result.modelData.attribute || ""
                    selected: false; hovered: false
                }
                Label {
                    visible: result.monster
                    text: !result.monster ? "" : result.link ? "LINK-" + result.modelData.link
                        : result.modelData.type & 0x800000 ? result.modelData.rank + " 阶" : "★ " + result.modelData.level
                    color: result.link ? Theme.link : Theme.gold
                    font.pixelSize: 13; font.bold: true
                }
                Label {
                    objectName: "searchCardType"
                    Layout.fillWidth: true; Layout.minimumWidth: 0; elide: Text.ElideRight
                    text: {
                        const card = result.modelData, type = CardTypes.describe(card).label
                        if (!result.monster) return [type, ...(card.series || [])].join(" · ")
                        const race = card.race || ""
                        return [race && !race.endsWith("族") ? race + "族" : race, type].filter(Boolean).join(" · ")
                    }
                    textFormat: Text.PlainText
                    color: Theme.muted; font.pixelSize: 13
                }
                Label {
                    objectName: "searchCardStats"
                    visible: result.monster
                    text: result.link ? "ATK " + result.stat(result.modelData.attack)
                        : result.stat(result.modelData.attack) + " / " + result.stat(result.modelData.defense)
                    color: Theme.secondary; font.pixelSize: 13
                }
            }
        }
    }
}
