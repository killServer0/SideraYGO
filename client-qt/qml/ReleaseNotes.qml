import QtQuick
import QtQuick.Controls
import "Theme.js" as Theme

Flickable {
    id: noteList
    objectName: "updateNotesList"
    required property string notes
    implicitHeight: Math.min(noteBody.height, 346)
    onNotesChanged: contentY = 0
    onVisibleChanged: if (visible) contentY = 0
    clip: true
    contentHeight: noteBody.height
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: SideraScrollBar {}
    Column {
        id: noteBody
        width: noteList.width - 18
        spacing: 9
        Repeater {
            model: noteList.notes ? noteList.notes.split("\n") : []
            delegate: Row {
                required property string modelData
                required property int index
                readonly property bool itemLine: modelData.startsWith("• ")
                width: noteBody.width
                topPadding: itemLine || index === 0 ? 0 : 8
                Text { visible: parent.itemLine; width: 17; text: "•"; color: Theme.accent(Window.window); font.pixelSize: 16 }
                Text {
                    width: parent.width - (parent.itemLine ? 17 : 0)
                    text: parent.itemLine ? parent.modelData.slice(2) : parent.modelData.replace(/^【(.+)】$/, "$1")
                    textFormat: Text.PlainText
                    color: parent.itemLine ? Theme.text : Theme.accent(Window.window)
                    font.pixelSize: parent.itemLine ? 15 : 17
                    font.weight: parent.itemLine ? Font.Normal : Font.DemiBold
                    wrapMode: Text.Wrap
                    lineHeight: 1.2
                }
            }
        }
    }
}
