import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme
import "CardTypes.js" as CardTypes

ColumnLayout {
    id: facts
    required property var card
    required property bool inSidebar
    property bool duelReader: false
    signal seriesRequested(string name)
    readonly property var category: CardTypes.describe(card)
    readonly property bool monster: !!(card.type & 1) || (!card.type && !!card.stats)
    readonly property bool link: !!(card.type & 0x4000000)
    readonly property bool xyz: !!(card.type & 0x800000)
    readonly property int attribute: card.currentAttribute ?? card.baseAttribute ?? 0
    readonly property bool singleAttribute: attribute !== 0 && !(attribute & (attribute - 1))
    readonly property bool narrow: width < 150
    readonly property bool pendulum: !!(card.type & 0x1000000)
    readonly property int pairedStatsWidth: 114
    readonly property real scalesSpace: width - badge.Layout.preferredWidth - badge.Layout.leftMargin
        - race.implicitWidth - scales.implicitWidth - 2 * identity.spacing
    readonly property bool inlineScales: inSidebar && pendulum && scalesSpace >= 0
    // 只给首排系列预留高度，额外的行不再挤小整块资料。
    readonly property real firstRowHeight: implicitHeight - (seriesButtons.count > 1
        ? seriesRow.implicitHeight - (seriesButtons.itemAt(0)?.height ?? seriesRow.implicitHeight) : 0)
    spacing: duelReader ? 6 : narrow ? 1 : 3

    Label {
        objectName: "cardReading"
        Layout.fillWidth: true; Layout.minimumWidth: 0
        visible: !!text
        text: facts.card.ruby || ""
        textFormat: Text.PlainText
        color: Theme.secondary; font.pixelSize: 12
        wrapMode: Text.WrapAnywhere
    }
    GridLayout {
        Layout.fillWidth: true; Layout.minimumWidth: 0
        columns: facts.inSidebar || title.implicitWidth + passcode.implicitWidth + columnSpacing <= width ? 2 : 1
        rowSpacing: 1; columnSpacing: 8
        Label {
            id: title
            objectName: facts.inSidebar ? "detailName" : "editorPreviewName"
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: facts.card.name || "卡片详情"
            textFormat: Text.PlainText
            color: Theme.text
            TextMetrics {
                id: titleMetrics
                text: facts.inSidebar ? facts.card.name || "" : ""
                font.bold: true
                font.pixelSize: facts.duelReader ? 26 : 17
            }
            font.pixelSize: {
                if (!facts.inSidebar) return 18
                const fit = Math.floor(titleMetrics.font.pixelSize * width / Math.max(1, titleMetrics.advanceWidth))
                if (facts.duelReader) return fit < 22 ? 23 : Math.min(26, fit)
                return fit < 14 ? 16 : Math.min(17, fit)
            }
            font.bold: true
            maximumLineCount: 2
            wrapMode: Text.Wrap
            elide: Text.ElideRight
        }
        Label {
            id: passcode
            objectName: "cardPasscode"
            visible: !facts.inSidebar && !!text
            text: facts.card.code || ""; color: Theme.muted; font.pixelSize: 12
        }
    }

    GridLayout {
        Layout.fillWidth: true; Layout.minimumWidth: 0
        // 资料与攻守沿同一条中线分栏。按标签的原始宽度判断，避免换行后反复切换列数。
        readonly property bool paired: facts.duelReader && facts.monster && !facts.pendulum
            && Math.max(classification.lineWidth, identity.implicitWidth) * 2 + columnSpacing <= width
        columns: paired || (!facts.inSidebar && width >= classification.implicitWidth + identity.implicitWidth + columnSpacing) ? 2 : 1
        uniformCellWidths: paired
        columnSpacing: facts.duelReader ? 13 : 10
        rowSpacing: facts.duelReader ? 4 : 2
        Flow {
            id: classification
            objectName: "detailType"
            readonly property string text: facts.category.label
            readonly property real lineWidth: {
                let total = level.visible ? level.implicitWidth : 0
                for (let i = 0; i < tags.count; ++i)
                    total += (total ? spacing : 0) + (tags.itemAt(i)?.implicitWidth ?? 0)
                return Math.ceil(total)
            }
            Accessible.name: text
            visible: facts.category.tags.length > 0 || (facts.monster && !facts.link)
            readonly property int lineHeight: facts.duelReader ? 30 : facts.narrow ? 19 : 22
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: facts.narrow ? 3 : 4
            Label {
                id: level
                objectName: "detailLevel"
                visible: facts.monster && !facts.link
                height: classification.lineHeight
                verticalAlignment: Text.AlignVCenter
                text: facts.xyz ? (facts.card.rank ?? facts.card.level ?? "?") + " 阶"
                    : "★ " + (facts.card.level ?? "?")
                color: Theme.gold
                font.pixelSize: facts.duelReader ? 21 : facts.narrow ? 14 : 16
                font.bold: true
            }
            Repeater {
                id: tags
                model: facts.category.tags
                delegate: Label {
                    id: chip
                    required property var modelData
                    required property int index
                    objectName: "detailTag-" + index
                    height: classification.lineHeight
                    verticalAlignment: Text.AlignVCenter
                    text: modelData.label
                    color: modelData.accent
                    font.pixelSize: facts.duelReader ? 20 : facts.narrow ? 12 : 13
                    font.bold: true
                    leftPadding: facts.narrow ? 3 : 5; rightPadding: leftPadding
                    background: Rectangle {
                        radius: 4
                        color: Qt.alpha(chip.color, 0.13)
                    }
                }
            }
        }
        RowLayout {
            id: identity
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            visible: facts.monster
            spacing: facts.narrow ? 2 : 5
            AttributeBadge {
                id: badge
                objectName: "detailAttribute"
                visible: facts.singleAttribute && !!label
                Layout.preferredWidth: facts.duelReader ? 32 : facts.narrow ? 24 : 27; Layout.preferredHeight: Layout.preferredWidth
                Layout.leftMargin: -2
                attribute: facts.attribute
                label: facts.card.attribute || ""
                selected: false; hovered: false
            }
            Label {
                id: race
                objectName: "detailRace"
                Layout.fillWidth: true; Layout.minimumWidth: 0
                text: {
                    const race = facts.card.race || ""
                    return [facts.singleAttribute ? "" : facts.card.attribute,
                            race && !race.endsWith("族") ? race + "族" : race].filter(Boolean).join(" · ")
                }
                color: Theme.text
                font.bold: true
                font.pixelSize: facts.duelReader ? 21 : facts.narrow && facts.link ? 12 : facts.narrow ? 13 : 14
                wrapMode: Text.Wrap
            }
            LayoutItemProxy {
                target: scales
                visible: facts.inlineScales
                // 优先与 DEF 左对齐，同时为完整的种族名留出空间。
                Layout.rightMargin: Math.max(0, Math.min(facts.scalesSpace, defense.width - scales.implicitWidth))
            }
            // 卡库以防御力字段保存连接标记。对局查询的防御力可能已被置零。
            Item {
                id: arrows
                objectName: "detailLinkMarkers"
                visible: facts.link
                implicitWidth: 30; implicitHeight: 30
                readonly property int markers: facts.card.linkMarkers ?? facts.card.printedDefense ?? 0
                Canvas {
                    anchors.centerIn: parent
                    width: 90; height: 90; scale: 1/3
                    antialiasing: true
                    readonly property int markers: arrows.markers
                    onMarkersChanged: requestPaint()
                    onVisibleChanged: if (visible) requestPaint()
                    onPaint: {
                        const c = getContext("2d")
                        c.reset()
                        c.translate(45,45)
                        c.scale(3,3)
                        const triangle = (bit,x,y,u,v,a,b) => {
                            const lit = markers & bit
                            c.beginPath()
                            c.moveTo(x,y); c.lineTo(u,v); c.lineTo(a,b); c.closePath()
                            c.fillStyle = lit ? "#ff7966" : "#344561"
                            c.strokeStyle = lit ? "#ffb49b" : "#647794"
                            c.lineWidth = 0.85
                            c.fill(); c.stroke()
                        }
                        // 左上角的直角贴住外框，上边用扁三角。每转 90° 画下一对。
                        for (const [corner,edge] of [[64,128],[256,32],[4,2],[1,8]]) {
                            triangle(corner,-13,-13, -6,-13, -13,-6)
                            triangle(edge,0,-14, 5.5,-8, -5.5,-8)
                            c.rotate(Math.PI/2)
                        }
                    }
                }
            }
        }
    }

    FontLoader { id: digits; source: "art/Oxanium.ttf" }
    component Stat: GridLayout {
        required property string caption
        required property var value
        required property color ink
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredWidth: 1
        // 小于一行两组四位数所需的宽度时，单位放到数值上方。
        columns: facts.width < facts.pairedStatsWidth ? 1 : 2
        columnSpacing: facts.narrow ? 2 : 5
        rowSpacing: 0
        Text {
            text: parent.caption
            font.family: digits.name
            font.pixelSize: facts.duelReader ? 17 : facts.narrow ? 10 : 12
            font.bold: true
            color: parent.ink
        }
        Text {
            objectName: "detail" + parent.caption
            Layout.fillWidth: true; Layout.minimumWidth: 0
            text: parent.value === undefined || parent.value < 0 ? "?" : String(parent.value)
            font.family: digits.name
            font.pixelSize: facts.duelReader ? 26 : facts.narrow ? 16 : 20
            minimumPixelSize: 11; fontSizeMode: Text.HorizontalFit
            font.bold: true
            color: Theme.number
        }
    }
    RowLayout {
        Layout.fillWidth: true; Layout.minimumWidth: 0
        visible: facts.monster
        spacing: facts.narrow ? 3 : 6
        Stat {
            caption: "ATK"; ink: "#ffb48b"
            value: facts.card.faceDown ? facts.card.printedAttack : facts.card.attack
        }
        Rectangle { implicitWidth: 1; implicitHeight: facts.duelReader ? 18 : 14; color: Theme.borderSoft }
        Stat {
            id: defense
            visible: !facts.link
            caption: "DEF"; ink: Theme.own
            value: facts.card.faceDown ? facts.card.printedDefense : facts.card.defense
        }
        Stat {
            visible: facts.link
            caption: "LINK"; ink: Theme.link
            value: facts.card.link ?? facts.card.level
        }
    }

    LayoutItemProxy {
        visible: facts.pendulum && !facts.inlineScales
        target: RowLayout {
            id: scales
            spacing: facts.narrow ? 2 : 5
            Label { text: "刻度"; color: Theme.muted; font.pixelSize: facts.duelReader ? 16 : 13 }
            Label {
                objectName: "detailLeftScale"
                text: "◀ " + (facts.card.lscale ?? facts.card.leftScale ?? "?")
                color: Theme.link; font.pixelSize: facts.duelReader ? 19 : 14; font.bold: true
            }
            Label {
                objectName: "detailRightScale"
                text: (facts.card.rscale ?? facts.card.rightScale ?? "?") + " ▶"
                color: Theme.opponent; font.pixelSize: facts.duelReader ? 19 : 14; font.bold: true
            }
        }
    }
    Flow {
        id: seriesRow
        objectName: "detailSeries"
        Layout.fillWidth: true; Layout.minimumWidth: 0
        visible: !!facts.card.series?.length
        spacing: 4
        Repeater {
            id: seriesButtons
            model: facts.card.series || []
            delegate: AbstractButton {
                id: series
                required property string modelData
                required property int index
                objectName: "detailSeries-" + index
                text: modelData
                width: Math.min(implicitWidth,seriesRow.width)
                hoverEnabled: true
                horizontalPadding: facts.narrow ? 3 : 6
                verticalPadding: 2
                Accessible.name: "查看「" + text + "」系列卡片"
                onClicked: facts.seriesRequested(text)
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                background: Rectangle {
                    radius: 5
                    color: Qt.alpha(Theme.own,series.down ? 0.28 : series.hovered ? 0.18 : 0.07)
                    border.color: series.hovered || series.visualFocus ? Theme.own : Qt.alpha(Theme.own,0.35)
                }
                contentItem: RowLayout {
                    spacing: facts.narrow ? 2 : 4
                    Item {
                        implicitWidth: 11; implicitHeight: 11
                        Rectangle {
                            width: 8; height: 8; radius: 4
                            color: "transparent"; border.color: Theme.own
                        }
                        Rectangle {
                            x: 7; y: 6; width: 5; height: 2; radius: 1
                            color: Theme.own; rotation: 45; transformOrigin: Item.Left
                        }
                    }
                    Text {
                        Layout.fillWidth: true; Layout.minimumWidth: 0
                        text: series.text; textFormat: Text.PlainText
                        font.pixelSize: facts.duelReader ? 17 : facts.narrow ? 12 : 13; color: Theme.own
                        wrapMode: Text.Wrap
                    }
                }
            }
        }
    }
}
