import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme
import "EffectText.js" as EffectText

Rectangle {
    id: panel
    required property var card
    property bool inSidebar: false
    property int effectPixelSize: 18
    property var effectLink: null
    readonly property int effectCode: inSidebar && effectLink && !effectLink.solved && !effectLink.negated
        && card.code === effectLink.code && (!card.instance || card.instance === effectLink.instance)
        ? card.code : 0
    readonly property real description: effectCode ? effectLink.description : -1
    readonly property real selectedOption: effectCode ? (effectLink.selectedOption || 0) : 0
    readonly property int activationLocation: effectCode ? (effectLink.location || 0) : 0
    readonly property string plainText: (card.text || "").replace(/\r\n?/g, "\n")
    function effectContext(code, desc, location) {
        return Object.assign({location}, client.effectContext(code, desc))
    }
    readonly property var highlight: effectCode && description >= 0
        ? EffectText.locate(plainText, effectContext(effectCode, description, activationLocation), description, selectedOption) : null
    // 只有当前卡的记录变化才重新读脚本，场面和倒计时刷新不重排正文。
    readonly property string usageKey: inSidebar && card.effectUses?.length
        ? JSON.stringify([card.code,card.effectUses]) : ""
    readonly property var usedSpans: {
        const spans = []
        if (!usageKey) return spans
        const [code, uses] = JSON.parse(usageKey)
        for (const use of uses) {
            const context = effectContext(code, use.description, use.location)
            const part = EffectText.locate(plainText, context, use.description, use.selectedOption, use)
            if (part && !spans.some(s => s.start === part.start)) spans.push(part)
        }
        return spans
    }
    // 选项正在发动时，整条效果的已用标记也等到结算后再显示。
    readonly property var visibleUsedSpans: highlight
        ? usedSpans.filter(s => s.end <= highlight.start || s.start >= highlight.end) : usedSpans
    color: Theme.surface(Window.window)
    radius: 15
    border.color: Theme.border

    ColumnLayout {
        id: stack
        anchors.fill: parent
        anchors.margins: panel.inSidebar ? 8 : 12
        spacing: panel.inSidebar ? 6 : 10
        GridLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            columns: panel.inSidebar ? 2 : 1
            columnSpacing: 10
            rowSpacing: stack.spacing
            CardTile {
                objectName: panel.inSidebar ? "detailArtwork" : "editorArtwork"
                Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter
                Layout.preferredWidth: panel.inSidebar
                    ? Math.floor(Math.min(stack.width * 0.34, stack.height * (panel.card.stats ? 0.17 : 0.15), 112))
                    : Math.max(30, Math.floor(Math.min(stack.width, stack.height * 0.40)))
                Layout.preferredHeight: Math.round(Layout.preferredWidth * 254 / 177)
                Layout.minimumWidth: 0; Layout.minimumHeight: 0
                enabled: false
                knownBackAmount: 0
                cardData: panel.card.name ? panel.card : ({kind: "hidden"})
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.alignment: Qt.AlignVCenter
                spacing: panel.inSidebar ? 5 : stack.spacing
                Label {
                    objectName: panel.inSidebar ? "detailName" : "editorPreviewName"
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: panel.card.name || "卡片详情"
                    color: Theme.text
                    // 只差一两个字时略缩卡名，长标题仍按两行排版。
                    TextMetrics {
                        id: titleMetrics
                        text: panel.inSidebar ? panel.card.name || "" : ""
                        font.bold: true
                        font.pixelSize: 17
                    }
                    font.pixelSize: {
                        if (!panel.inSidebar) return 18
                        const fit = Math.floor(17 * width / Math.max(1, titleMetrics.advanceWidth))
                        return fit < 14 ? 16 : Math.min(17, fit)
                    }
                    font.bold: true
                    maximumLineCount: 2
                    wrapMode: Text.Wrap
                    elide: Text.ElideRight
                }
                Label {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    font.pixelSize: panel.inSidebar ? 14 : 13
                    readonly property var info: panel.card
                    readonly property string level: !info.level || info.kind === "link" ? ""
                        : info.level + (info.kind === "xyz" ? "阶" : "星")
                    text: panel.inSidebar
                        ? [[info.typeLabel,level], [info.attribute,info.race]].map(row => row.filter(Boolean).join(" · ")).filter(Boolean).join("\n")
                        : [info.typeLabel, info.attribute, info.race, level].filter(Boolean).join("  ·  ")
                    visible: !panel.inSidebar || text.length > 0
                    color: Theme.secondary
                    wrapMode: Text.Wrap
                    maximumLineCount: 2; elide: Text.ElideRight
                }
                RowLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    visible: !panel.inSidebar || !!panel.card.stats
                    Label {
                        Layout.fillWidth: true; Layout.minimumWidth: 0
                        text: panel.card.stats || ""; color: Theme.own; font.bold: true
                        font.pixelSize: panel.inSidebar ? 14 : 12
                        minimumPixelSize: 9; fontSizeMode: Text.HorizontalFit
                    }
                    Label {
                        objectName: "cardPasscode"
                        visible: !panel.inSidebar
                        text: panel.card.code || ""; color: Theme.muted; font.pixelSize: 12
                    }
                }
            }
        }
        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.borderSoft }
        ScrollView {
            id: scroll
            objectName: panel.inSidebar ? "detailEffectScroll" : "editorEffectScroll"
            Layout.minimumWidth: 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 0
            clip: true
            contentWidth: availableWidth
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
            TextArea {
                id: body
                objectName: panel.inSidebar ? "cardEffectText" : "editorEffectText"
                text: panel.inSidebar ? EffectText.formatted(panel.plainText, panel.highlight, panel.visibleUsedSpans, font.pixelSize)
                                      : panel.plainText
                placeholderText: panel.inSidebar ? "悬停卡片查看详情" : ""
                readOnly: true
                selectByMouse: true
                activeFocusOnPress: false
                cursorVisible: false
                cursorDelegate: Item {}
                textFormat: panel.inSidebar ? TextEdit.RichText : TextEdit.PlainText
                wrapMode: TextEdit.Wrap
                color: Theme.secondary
                font.pixelSize: panel.inSidebar ? panel.effectPixelSize : 14
                padding: 0
                rightPadding: panel.inSidebar ? 5 : 6
                background: null
                component EffectMark: Item {
                    required property var span
                    property bool active: false
                    visible: !!span
                    width: 18
                    height: line.height
                    y: line.y
                    readonly property rect line: {
                        const layout = [body.text,body.width,body.contentHeight]
                        return body.positionToRectangle(Math.min(body.length,span?.start || 0))
                    }
                    Rectangle {
                        width:16; height:16; radius:8
                        anchors.centerIn: parent
                        visible: !parent.active
                        color: "#70e6bd"
                    }
                    Canvas {
                        anchors.centerIn: parent
                        width:16; height:16
                        onPaint: {
                            const c=getContext("2d")
                            c.reset()
                            c.beginPath()
                            if (parent.active) {
                                c.fillStyle="#ffda78"
                                c.moveTo(2,1.5); c.lineTo(13,8); c.lineTo(2,14.5); c.fill()
                            } else {
                                c.strokeStyle="#0d2934"; c.lineWidth=2.2; c.lineCap="round"; c.lineJoin="round"
                                c.moveTo(3.5,8.5); c.lineTo(6.5,11.5); c.lineTo(12.5,4.5); c.stroke()
                            }
                        }
                    }
                }
                EffectMark { objectName: "effectHighlight"; active: true; span: panel.highlight }
                Repeater {
                    model: panel.visibleUsedSpans
                    delegate: EffectMark {
                        required property var modelData
                        objectName: "usedEffect-" + modelData.start
                        span: modelData
                    }
                }
                function revealEffect() {
                    const span = panel.highlight
                    if (!span) return
                    const first = positionToRectangle(span.start)
                    const view = scroll.contentItem
                    view.contentY = Math.max(0, Math.min(first.y, view.contentHeight - view.height))
                }
                onContentHeightChanged: if (panel.highlight) Qt.callLater(revealEffect)
                // 同名卡切换选项或确认次数时，富文本换色可能重建文档但不改变高度。
                onTextChanged: if (panel.highlight) Qt.callLater(revealEffect)
                onWidthChanged: if (panel.highlight) Qt.callLater(revealEffect)
                Connections {
                    target: panel
                    function onHighlightChanged() { Qt.callLater(body.revealEffect) }
                    function onPlainTextChanged() { scroll.contentItem.contentY = 0 }
                }
            }
        }
    }
}
