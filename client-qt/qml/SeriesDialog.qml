import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme
import "CardTypes.js" as CardTypes

AnimatedDialog {
    id: dialog
    objectName: "seriesDialog"
    modal: true
    focus: true
    duelPanel: true
    inlineHeading: true
    width: Math.min(840, parent.width - 32)
    height: Math.min(580, parent.height - 32)
    rightClickEnabled: true
    onRightClicked: close()
    property var matches: []
    // 预览使用本地卡库记录，不替换场上正在读的卡片或其效果状态。
    function lookup(name, code) {
        matches = client.deckSearch("", {series:name})
        title = "「" + name + "」"
        results.currentIndex = matches.length ? Math.max(0,matches.findIndex(c => c.code === code)) : -1
        if (!visible) open()
        else Qt.callLater(revealSelection)
    }
    function revealSelection() {
        if (results.currentIndex >= 0) results.positionViewAtIndex(results.currentIndex,ListView.Center)
    }
    onOpened: revealSelection()
    onClosed: matches = []
    ColumnLayout {
        anchors.fill: parent
        spacing: 12
        RowLayout {
            Label {
                text: dialog.title; textFormat: Text.PlainText
                font.pixelSize: 20; font.bold: true; color: Theme.own
            }
            Label {
                Layout.fillWidth: true
                text: dialog.matches.length + " 张"; color: Theme.secondary
            }
            UiButton { text: "关闭"; onClicked: dialog.close() }
        }
        RowLayout {
            Layout.fillWidth: true; Layout.fillHeight: true
            spacing: 14
            ListView {
                id: results
                objectName: "seriesResults"
                Layout.preferredWidth: 342; Layout.fillHeight: true
                clip: true
                model: dialog.matches
                spacing: 4
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar {}
                delegate: AbstractButton {
                    id: result
                    required property var modelData
                    required property int index
                    width: results.width - 12; height: 76
                    padding: 6
                    hoverEnabled: true
                    Accessible.name: modelData.name
                    onClicked: results.currentIndex = index
                    background: Rectangle {
                        radius: 7
                        color: result.ListView.isCurrentItem ? Qt.alpha(Theme.own,0.14)
                            : result.hovered ? Theme.buttonHover : Theme.input
                        border.color: result.ListView.isCurrentItem ? Theme.own : "transparent"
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
                            Label {
                                text: CardTypes.describe(result.modelData).label
                                color: Theme.muted; font.pixelSize: 13
                            }
                        }
                    }
                }
            }
            Loader {
                Layout.fillWidth: true; Layout.fillHeight: true
                active: results.currentIndex >= 0 && !!dialog.matches[results.currentIndex]
                sourceComponent: CardInformationPanel {
                    objectName: "seriesPreview"
                    inSidebar: true
                    card: dialog.matches[results.currentIndex] || ({})
                    onSeriesRequested: name => dialog.lookup(name,card.code)
                }
            }
            Label {
                Layout.fillWidth: true; visible: !results.count
                text: "卡库中暂无该系列卡片"; color: Theme.muted
            }
        }
    }
}
