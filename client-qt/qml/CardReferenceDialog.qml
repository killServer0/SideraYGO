import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

AnimatedDialog {
    id: dialog
    objectName: "cardReferenceDialog"
    modal: true
    focus: true
    duelPanel: true
    inlineHeading: true
    width: Math.min(510, parent.width - 32)
    height: Math.min(630, parent.height - 32, Math.max(380, 86 + (preview.item?.detailHeight || 0)))
    rightClickEnabled: true
    onRightClicked: back()

    // 所有引用共用一扇预览窗，不改变原卡、场上效果状态或组卡检索结果。
    property Item origin: null
    property var trail: []
    function showCard(source, code) {
        if (!visible) origin = source
        const index = trail.indexOf(code)
        trail = index < 0 ? trail.concat([code]) : trail.slice(0,index+1)
        if (!visible) open()
    }
    function back() {
        if (trail.length > 1) trail = trail.slice(0,-1)
        else close()
    }
    onClosed: {
        trail = []
        origin = null
    }
    ColumnLayout {
        anchors.fill: parent
        spacing: 10
        RowLayout {
            Layout.fillWidth: true
            IconAction {
                symbol: "back"
                objectName: "referenceBack"
                visible: dialog.trail.length > 1
                text: "返回"
                onClicked: dialog.back()
            }
            Label {
                Layout.fillWidth: true
                text: "卡片详情"
                color: Theme.text; font.pixelSize: 18; font.bold: true
            }
            IconAction { symbol: "close"; text: "关闭"; onClicked: dialog.close() }
        }
        Loader {
            id: preview
            Layout.fillWidth: true; Layout.fillHeight: true
            active: dialog.trail.length > 0
            sourceComponent: CardInformationPanel {
                objectName: "referencePreview"
                inSidebar: true
                standalone: true
                card: dialog.trail.length ? client.cardDetails(dialog.trail[dialog.trail.length-1]) : ({})
                onSeriesRequested: name => {
                    dialog.origin?.seriesRequested(name)
                    dialog.close()
                }
            }
        }
    }
}
