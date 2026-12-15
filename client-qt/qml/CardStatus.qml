import "Theme.js" as Theme
import QtQuick

Item {
    id: cardStatus
    property var cardData: ({})
    property bool monsterZone: true
    property bool opponent: false
    property int pendulumSide: -1
    readonly property bool known: !!cardData.code && !cardData.empty && cardData.known !== false
    readonly property bool visibleStatus: known && !(opponent && cardData.faceDown)
    readonly property bool monster: monsterZone && known && (Number(cardData.type) & 1) !== 0
    // 里侧时不沿用翻面前的临时加成；卡面原始值不受对局查询覆盖。
    readonly property var attack: cardData.faceDown ? cardData.printedAttack : cardData.attack
    readonly property var defense: cardData.faceDown ? cardData.printedDefense : cardData.defense
    readonly property bool link: (Number(cardData.type) & 0x4000000) !== 0
    readonly property bool tuner: (Number(cardData.type) & 0x1000) !== 0
    readonly property bool xyz: (Number(cardData.type) & 0x800000) !== 0
    // 右侧空隙优先放无效标记。为素材和指示物让位时，仍与攻守保留间距。
    readonly property bool bottomRight: opponent && !scaleBadge.visible
    readonly property real rightStack: counters.inset + (counters.visible ? counters.height : 0)
    readonly property point negationOffset: Qt.point(cardData.defensePosition ? 34 : 42,
        (bottomRight ? Math.min(44, height - rightStack - 14) : Math.max(44, rightStack + 14)) - height / 2)
    function number(v) {
        return v === undefined || v < 0 ? "?" : String(v);
    }
    function valueColor(v, base) {
        return v > base ? Theme.increased : v < base ? Theme.decreased : Theme.number;
    }
    MetricBadge {
        id: stats
        objectName: "fieldStats-" + (cardStatus.cardData.instance || 0)
        color: Qt.alpha(Theme.badge, 1)
        visible: cardStatus.monster
        anchors.horizontalCenter: parent.horizontalCenter
        y: cardStatus.opponent ? 0 : parent.height - height
        scale: Math.min(1, (parent.width - 6) / Math.max(1, width))
        transformOrigin: cardStatus.opponent ? Item.Top : Item.Bottom
        verticalPadding: 2
        radius: 6
        Row {
            spacing: 5
            Text {
                objectName: "fieldAttack-" + (cardStatus.cardData.instance || 0)
                text: cardStatus.number(cardStatus.attack)
                color: cardStatus.cardData.faceDown ? Theme.number : cardStatus.valueColor(cardStatus.attack, cardStatus.cardData.baseAttack)
                font.family: stats.numberFamily
                font.pixelSize: 18
                font.weight: Font.Medium
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 1.4; height: 13; radius: width / 2
                color: "#8097b6"
                rotation: 18
                antialiasing: true
            }
            Text {
                objectName: "fieldDefense-" + (cardStatus.cardData.instance || 0)
                anchors.verticalCenter: parent.verticalCenter
                text: cardStatus.link ? "Link" + cardStatus.number(cardStatus.cardData.link) : cardStatus.number(cardStatus.defense)
                color: cardStatus.link ? Theme.link : cardStatus.cardData.faceDown ? Theme.number : cardStatus.valueColor(cardStatus.defense, cardStatus.cardData.baseDefense)
                font.family: stats.numberFamily
                font.pixelSize: cardStatus.link ? 15 : 18
                font.capitalization: cardStatus.link ? Font.AllUppercase : Font.MixedCase
                font.weight: Font.Medium
            }
        }
    }
    MetricBadge {
        id: levelBadge
        visible: cardStatus.monster && !cardStatus.link
        y: cardStatus.opponent ? parent.height - height : 0
        textObjectName: "fieldLevel-" + (cardStatus.cardData.instance || 0)
        text: (cardStatus.xyz ? "R" : "L") + cardStatus.number(cardStatus.xyz ? cardStatus.cardData.rank : cardStatus.cardData.level)
        ink: cardStatus.xyz ? Theme.gold : cardStatus.tuner && !cardStatus.cardData.faceDown ? Theme.tunerLevel : "#e2e9ee"
        border.color: cardStatus.xyz ? "#70f7d498" : "#60afc9e4"
        textSize: 15
    }
    MetricBadge {
        id: scaleBadge
        visible: cardStatus.visibleStatus && !cardStatus.monsterZone && cardStatus.pendulumSide >= 0 && !cardStatus.cardData.equipped && !cardStatus.cardData.faceDown && (Number(cardStatus.cardData.type) & 0x1000000) !== 0 && cardStatus.cardData.lscale !== undefined && cardStatus.cardData.rscale !== undefined
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        ink: cardStatus.pendulumSide === 0 ? Theme.link : Theme.opponent
        border.color: Qt.alpha(ink, 0.45)
        verticalPadding: 2
        Row {
            spacing: 4
            layoutDirection: cardStatus.pendulumSide === 0 ? Qt.LeftToRight : Qt.RightToLeft
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: cardStatus.pendulumSide === 0 ? "◀" : "▶"
                font.pixelSize: 11
                color: scaleBadge.ink
            }
            Text {
                objectName: "fieldScale-" + (cardStatus.cardData.instance || 0)
                text: String((cardStatus.pendulumSide === 0 ? cardStatus.cardData.lscale : cardStatus.cardData.rscale) ?? "?")
                font.family: scaleBadge.numberFamily
                font.pixelSize: 18
                font.weight: Font.DemiBold
                color: scaleBadge.ink
            }
        }
    }
    MetricBadge {
        id: materials
        readonly property int count: cardStatus.cardData.overlayCount || 0
        visible: cardStatus.visibleStatus && count > 0
        anchors.right: parent.right
        y: cardStatus.opponent ? parent.height - height : 0
        textSize: 15
        horizontalPadding: 6
        border.color: "#6095cfff"
        Row {
            spacing: 4
            Item {
                width: 15; height: 15
                anchors.verticalCenter: parent.verticalCenter
                Rectangle {
                    x: 1; y: 2; width: 9; height: 12; radius: 1.5
                    rotation: -16
                    color: "#376798"
                    border.color: "#89caff"
                }
                Rectangle {
                    x: 5; y: 1; width: 10; height: 13; radius: 1.5
                    color: "#15345a"
                    border.color: "#bdeaff"
                }
            }
            Text {
                objectName: "fieldMaterials-" + (cardStatus.cardData.instance || 0)
                text: materials.count
                font.family: materials.numberFamily
                font.pixelSize: materials.textSize
                font.weight: Font.DemiBold
                color: "#bdeaff"
                Accessible.name: "超量素材 " + text
            }
        }
    }
    Column {
        id: counters
        objectName: "fieldCounters-" + (cardStatus.cardData.instance || 0)
        readonly property string text: cardStatus.cardData.counterText || ""
        readonly property real inset: materials.visible ? materials.height + spacing : 0
        visible: cardStatus.visibleStatus && text.length > 0
        anchors.right: parent.right
        y: cardStatus.bottomRight ? parent.height - height - inset : inset
        spacing: 2
        // 牌面只留简称和数量。素材、指示物合计最多三行，悬停卡片可查完整清单。
        readonly property var rows: {
            if (!text) return []
            const lines = text.split("\n")
            const limit = materials.visible ? 2 : 3
            if (lines.length > limit)
                lines.splice(limit - 1, lines.length, "另 " + (lines.length - limit + 1) + " 种")
            return lines
        }
        Repeater {
            model: counters.rows
            delegate: Rectangle {
                id: chip
                required property string modelData
                required property int index
                objectName: "fieldCounter-" + (cardStatus.cardData.instance || 0) + "-" + index
                readonly property int separator: modelData.lastIndexOf("：")
                readonly property string label: {
                    if (separator < 0) return modelData
                    // 卡库同时有「捕食指示物」「指示物（古代的机械城）」和未知编号。
                    const fullName = modelData.slice(0, separator)
                    return fullName.replace(/^指示物（(.+)）$/, "$1")
                                   .replace(/指示物$|^指示物\s+/, "").trim() || fullName
                }
                readonly property string amount: separator < 0 ? "" : modelData.slice(separator + 1)
                anchors.right: parent.right
                height: 22
                width: Math.min(name.implicitWidth + 13 + token.width,
                                cardStatus.width - (levelBadge.visible ? levelBadge.width + 5 : 8))
                radius: height / 2
                antialiasing: true
                color: Theme.badge
                border.color: "#809b804e"
                Text {
                    id: name
                    anchors { left: parent.left; leftMargin: 7; right: token.left; rightMargin: 3; verticalCenter: parent.verticalCenter }
                    text: chip.label
                    elide: Text.ElideRight
                    font.family: "Microsoft YaHei UI"
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    color: "#ffe6b0"
                }
                Rectangle {
                    id: token
                    anchors { right: parent.right; rightMargin: 2; verticalCenter: parent.verticalCenter }
                    height: 18
                    width: visible ? Math.max(height, digits.implicitWidth + 6) : 0
                    visible: chip.amount.length > 0
                    radius: height / 2
                    antialiasing: true
                    border.color: "#ffdf92"
                    gradient: Gradient {
                        GradientStop { position: 0; color: "#fff2bb" }
                        GradientStop { position: 1; color: "#efb456" }
                    }
                    Text {
                        id: digits
                        anchors.centerIn: parent
                        text: chip.amount
                        font.family: stats.numberFamily
                        font.pixelSize: text.length > 3 ? 12 : 15
                        font.weight: Font.Bold
                        color: "#38250e"
                    }
                }
            }
        }
    }
    Rectangle {
        id: changes
        objectName: "fieldChangesBadge-" + (cardStatus.cardData.instance || 0)
        readonly property int attribute: cardStatus.cardData.currentAttribute || 0
        readonly property bool showSeal: attribute > 0 && attribute <= 64 && !(attribute & (attribute - 1))
            && attribute !== cardStatus.cardData.baseAttribute && !!cardStatus.cardData.attribute
        visible: cardStatus.visibleStatus && !cardStatus.cardData.faceDown && !!cardStatus.cardData.changesText
        readonly property real offset: Math.max(levelBadge.visible ? levelBadge.height + 3 : 0,
            materials.visible && width + 3 > materials.x ? materials.height + 3 : 0,
            counters.visible && width + 3 > counters.x ? counters.inset + counters.height + 3 : 0)
        y: cardStatus.opponent ? parent.height - height - offset : offset
        width: changeRow.width + (raceLabel.visible ? 10 : 0)
        height: 22
        color: raceLabel.visible ? Theme.badge : "transparent"
        radius: 5
        scale: Math.min(1, (parent.width / 2 + cardStatus.negationOffset.x - 14) / Math.max(1, width))
        transformOrigin: cardStatus.opponent ? Item.BottomLeft : Item.TopLeft
        Row {
            id: changeRow
            anchors.centerIn: parent
            spacing: 2
            Text {
                id: raceLabel
                objectName: "fieldChanges-" + (cardStatus.cardData.instance || 0)
                anchors.verticalCenter: parent.verticalCenter
                visible: text.length > 0
                text: changes.showSeal ? (cardStatus.cardData.changesText === cardStatus.cardData.attribute ? "" : cardStatus.cardData.race || "")
                                       : cardStatus.cardData.changesText || ""
                font.family: "Microsoft YaHei UI"
                font.pixelSize: 13
                font.weight: Font.DemiBold
                color: Theme.increased
            }
            Loader {
                active: changes.visible && changes.showSeal
                visible: active
                sourceComponent: AttributeBadge {
                    objectName: "fieldAttribute-" + (cardStatus.cardData.instance || 0)
                    width: 24; height: 24
                    attribute: changes.attribute
                    label: cardStatus.cardData.attribute || ""
                    selected: false
                    hovered: false
                }
            }
        }
    }
}
