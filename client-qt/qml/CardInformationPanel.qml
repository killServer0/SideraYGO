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
        // 详情区的分隔线只跟随窗口。小窗优先留出正文，信息过多时在卡图右侧滚动。
        readonly property int sidebarHeaderHeight: Math.round(Math.max(120, Math.min(174, height - 338)))
        GridLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            columns: panel.inSidebar ? 2 : 1
            columnSpacing: 10
            rowSpacing: stack.spacing
            CardTile {
                objectName: panel.inSidebar ? "detailArtwork" : "editorArtwork"
                Layout.alignment: Qt.AlignHCenter | Qt.AlignTop
                Layout.preferredWidth: panel.inSidebar
                    ? Math.floor(Math.min(stack.width * 0.34, stack.height * 0.17, stack.sidebarHeaderHeight * 177 / 254, 112))
                    : Math.max(30, Math.floor(Math.min(stack.width * 0.8, stack.height * 0.32)))
                Layout.preferredHeight: Math.round(Layout.preferredWidth * 254 / 177)
                Layout.minimumWidth: 0; Layout.minimumHeight: 0
                enabled: false
                knownBackAmount: 0
                cardData: panel.card.name ? panel.card : ({kind: "hidden"})
            }
            Flickable {
                id: factsView
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                implicitHeight: panel.inSidebar ? stack.sidebarHeaderHeight : facts.implicitHeight
                contentWidth: width; contentHeight: facts.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                interactive: panel.inSidebar && contentHeight > height
                ScrollBar.vertical: ScrollBar { policy: factsView.interactive ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff }
                readonly property string identity: [panel.card.instance, panel.card.code, panel.card.name].join("/")
                onIdentityChanged: contentY = 0
                CardFacts {
                    id: facts
                    width: factsView.width
                    card: panel.card.known === false || panel.card.kind === "hidden"
                        ? {name: "未公开卡片"} : panel.card
                    inSidebar: panel.inSidebar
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
                text: EffectText.formatted(panel.plainText, panel.highlight, panel.visibleUsedSpans, font.pixelSize)
                placeholderText: panel.inSidebar ? "悬停卡片查看详情" : ""
                readOnly: true
                selectByMouse: true
                activeFocusOnPress: false
                cursorVisible: false
                cursorDelegate: Item {}
                textFormat: TextEdit.RichText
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
