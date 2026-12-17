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
    // 对局内累计淘汰的行数，即使连续内容完全一致也能跟随原行。
    property int firstSerial: 0
    property int savedSerial: 0
    property bool unread: false
    property string lastRow: ""
    onFirstSerialChanged: {
        if (readingIndex >= 0 && firstSerial > savedSerial && !atYEnd) unread = true
        Qt.callLater(restore)
    }

    function showLatest() {
        unread = false
        readingIndex = -1
        readingKey = ""
        positionViewAtEnd()
    }
    function rowKey(i) {
        // 结算、公开对象等会原位更新同一条记录。
        if (model[i]?.serial) return String(model[i].serial)
        // 用相邻记录区分同一人连续发送的相同消息，不把界面标记写入对局。
        return JSON.stringify([model[i], i > 0 ? model[i-1] : null, i > 1 ? model[i-2] : null])
    }
    onMovementEnded: savePosition()
    function savePosition() {
        if (atYEnd) { showLatest(); return }
        readingIndex = indexAt(1,contentY)
        if (readingIndex < 0) readingIndex = indexAt(1,contentY + spacing)
        const first = itemAtIndex(readingIndex)
        if (first) {
            readingOffset = contentY - first.y
            readingKey = rowKey(readingIndex)
        }
            savedSerial = firstSerial
    }
    function restore() {
        if (moving) return
        if (readingIndex < 0 || readingIndex >= count) { showLatest(); return }
        // 达到条数上限后旧行从头部退出，原来的首行只会前移。
        if (firstSerial < savedSerial) { showLatest(); return }
        let index = Math.max(0,readingIndex - (firstSerial-savedSerial))
        if (firstSerial === savedSerial)
            while (index > 0 && rowKey(index) !== readingKey) --index
        savedSerial = firstSerial
        readingKey = rowKey(index)
        readingIndex = index
        positionViewAtIndex(readingIndex, ListView.Beginning)
        const first = itemAtIndex(readingIndex)
        if (first) contentY = Math.max(originY, first.y + readingOffset)
        returnToBounds()
    }
    onModelChanged: {
        const tail=model && model.length ? JSON.stringify([model.length,model[model.length-1]]) : ""
        if (readingIndex >= 0 && !atYEnd && tail!==lastRow) unread=true
        lastRow=tail
        Qt.callLater(restore)
    }
    onAtYEndChanged: if (atYEnd) unread = false
    onHeightChanged: Qt.callLater(restore)
    onContentHeightChanged: if (readingIndex < 0) Qt.callLater(restore)
}
