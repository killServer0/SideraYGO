import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme
import "CardTypes.js" as CardTypes

ColumnLayout {
    id: facts
    required property var card
    required property bool inSidebar
    readonly property var category: CardTypes.describe(card)
    readonly property bool monster: !!(card.type & 1) || (!card.type && !!card.stats)
    readonly property bool link: !!(card.type & 0x4000000)
    readonly property bool xyz: !!(card.type & 0x800000)
    readonly property int attribute: card.currentAttribute ?? card.baseAttribute ?? 0
    readonly property bool singleAttribute: attribute !== 0 && !(attribute & (attribute - 1))
    readonly property bool narrow: width < 150
    spacing: narrow ? 1 : 3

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
                font.pixelSize: 17
            }
            font.pixelSize: {
                if (!facts.inSidebar) return 18
                const fit = Math.floor(17 * width / Math.max(1, titleMetrics.advanceWidth))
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
        columns: !facts.inSidebar && width >= classification.implicitWidth + identity.implicitWidth + columnSpacing ? 2 : 1
        columnSpacing: 10; rowSpacing: 2
        Flow {
            id: classification
            objectName: "detailType"
            readonly property string text: facts.category.label
            Accessible.name: text
            visible: facts.category.tags.length > 0 || (facts.monster && !facts.link)
            readonly property int lineHeight: facts.narrow ? 19 : 22
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: facts.narrow ? 3 : 4
            Label {
                objectName: "detailLevel"
                visible: facts.monster && !facts.link
                height: classification.lineHeight
                verticalAlignment: Text.AlignVCenter
                text: facts.xyz ? (facts.card.rank ?? facts.card.level ?? "?") + " 阶"
                    : "★ " + (facts.card.level ?? "?")
                color: Theme.gold
                font.pixelSize: facts.narrow ? 14 : 16
                font.bold: true
            }
            Repeater {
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
                    font.pixelSize: facts.narrow ? 12 : 13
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
                objectName: "detailAttribute"
                visible: facts.singleAttribute && !!label
                Layout.preferredWidth: facts.narrow ? 24 : 27; Layout.preferredHeight: Layout.preferredWidth
                Layout.leftMargin: -2
                attribute: facts.attribute
                label: facts.card.attribute || ""
                selected: false; hovered: false
            }
            Label {
                objectName: "detailRace"
                Layout.fillWidth: true; Layout.minimumWidth: 0
                text: {
                    const race = facts.card.race || ""
                    return [facts.singleAttribute ? "" : facts.card.attribute,
                            race && !race.endsWith("族") ? race + "族" : race].filter(Boolean).join(" · ")
                }
                color: Theme.secondary
                font.pixelSize: facts.narrow && facts.link ? 12 : facts.narrow ? 13 : 14
                wrapMode: Text.Wrap
            }
            // 卡库以防御力字段保存连接标记。对局查询的防御力可能已被置零。
            Item {
                id: arrows
                objectName: "detailLinkMarkers"
                visible: facts.link
                implicitWidth: 30
                implicitHeight: 30
                readonly property int markers: facts.card.linkMarkers ?? facts.card.printedDefense ?? 0
                Repeater {
                    model: facts.link ? [128, 256, 32, 4, 2, 1, 8, 64] : []
                    delegate: Item {
                        required property int modelData
                        required property int index
                        anchors.centerIn: parent
                        width: 30; height: 30
                        rotation: index * 45
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: -2
                            text: "▲"; font.pixelSize: 10
                            color: arrows.markers & parent.modelData ? "#ff917e" : "#435371"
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
        columns: facts.width < 114 ? 1 : 2
        columnSpacing: facts.narrow ? 2 : 5
        rowSpacing: 0
        Text {
            text: parent.caption
            font.family: digits.name
            font.pixelSize: facts.narrow ? 10 : 12
            font.bold: true
            color: parent.ink
        }
        Text {
            objectName: "detail" + parent.caption
            Layout.fillWidth: true; Layout.minimumWidth: 0
            text: parent.value === undefined || parent.value < 0 ? "?" : String(parent.value)
            font.family: digits.name
            font.pixelSize: facts.narrow ? 16 : 20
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
        Rectangle { implicitWidth: 1; implicitHeight: 14; color: Theme.borderSoft }
        Stat {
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

    RowLayout {
        visible: !!(facts.card.type & 0x1000000)
        spacing: facts.narrow ? 2 : 5
        Label { text: "刻度"; color: Theme.muted; font.pixelSize: 13 }
        Label {
            objectName: "detailLeftScale"
            text: "◀ " + (facts.card.lscale ?? facts.card.leftScale ?? "?")
            color: Theme.link; font.pixelSize: 14; font.bold: true
        }
        Label {
            objectName: "detailRightScale"
            text: (facts.card.rscale ?? facts.card.rightScale ?? "?") + " ▶"
            color: Theme.opponent; font.pixelSize: 14; font.bold: true
        }
    }
    Label {
        objectName: "detailSeries"
        Layout.fillWidth: true; Layout.minimumWidth: 0
        visible: text.length > 0
        text: facts.card.series?.length ? "系列  " + facts.card.series.join(" / ") : ""
        textFormat: Text.PlainText
        color: Theme.secondary; font.pixelSize: 13
        wrapMode: Text.Wrap
    }
}
