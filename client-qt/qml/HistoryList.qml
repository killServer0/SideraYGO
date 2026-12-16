import QtQuick
import QtQuick.Controls

// 聊天、对局记录都整批刷新。按首行和行内位置回看，贴底时才追随新消息。
ListView {
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: ScrollBar {}
    property int readingIndex: -1
    property real readingOffset: 0
    property string readingKey: ""

    function showLatest() {
        readingIndex = -1
        readingKey = ""
        positionViewAtEnd()
    }
    function rowKey(i) {
        // 用相邻记录区分同一人连续发送的相同消息，不把界面标记写入对局。
        return JSON.stringify([model[i], i > 0 ? model[i-1] : null, i > 1 ? model[i-2] : null])
    }
    onMovementEnded: {
        if (atYEnd) { showLatest(); return }
        readingIndex = indexAt(1,contentY)
        if (readingIndex < 0) readingIndex = indexAt(1,contentY + spacing)
        const first = itemAtIndex(readingIndex)
        if (first) {
            readingOffset = contentY - first.y
            readingKey = rowKey(readingIndex)
        }
    }
    function restore() {
        if (moving) return
        if (readingIndex < 0 || readingIndex >= count) { showLatest(); return }
        // 达到条数上限后旧行从头部退出，原来的首行只会前移。
        let index = readingIndex
        while (index > 0 && rowKey(index) !== readingKey) --index
        readingIndex = index
        positionViewAtIndex(readingIndex, ListView.Beginning)
        const first = itemAtIndex(readingIndex)
        if (first) contentY = Math.max(originY, first.y + readingOffset)
        returnToBounds()
    }
    onModelChanged: Qt.callLater(restore)
    onHeightChanged: Qt.callLater(restore)
    onContentHeightChanged: if (readingIndex < 0) Qt.callLater(restore)
}
