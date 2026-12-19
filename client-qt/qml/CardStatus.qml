import "Theme.js" as Theme
import QtQuick

Item {
    id: cardStatus
    property var cardData: ({})
    signal materialsRequested()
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
    readonly property bool faceUp: visibleStatus && !cardData.faceDown
    readonly property int attribute: cardData.currentAttribute || 0
    readonly property bool changedAttribute: attribute > 0 && attribute !== cardData.baseAttribute && !!cardData.attribute
    readonly property bool singleAttribute: changedAttribute && attribute <= 64 && !(attribute & (attribute - 1))
    readonly property bool changedRace: !!cardData.currentRace && cardData.currentRace !== cardData.baseRace && !!cardData.race
    readonly property bool counterHovered: counters.visible && countHover.hovered
    // 标记位置按持牌方向转半圈，文字始终正向。
    function along(x, w) { return opponent ? width - x - w : x }
    function fromTitle(y, h) { return opponent ? height - y - h : y }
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
        x: cardStatus.along(0, width)
        y: cardStatus.fromTitle(0, height)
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
        // 里侧宿主的身份可能未知，已公开的叠放素材仍可查看。
        visible: count > 0 && (cardStatus.visibleStatus || !!cardStatus.cardData.overlayCards?.length)
        x: cardStatus.along(parent.width - width, width)
        y: cardStatus.fromTitle(seal.visible || newName.visible ? 25 : 0, height)
        textSize: 15
        horizontalPadding: 6
        border.color: materialButton.containsMouse ? "#bdeaff" : "#6095cfff"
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
    MouseArea {
        id: materialButton
        objectName: "viewMaterials-" + (cardStatus.cardData.instance || 0)
        anchors.fill: materials
        visible: materials.visible && !!cardStatus.cardData.overlayCards?.length
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        Accessible.role: Accessible.Button
        Accessible.name: "查看超量素材 " + materials.count + " 张"
        onClicked: cardStatus.materialsRequested()
    }
    Loader {
        id: seal
        active: cardStatus.faceUp && cardStatus.singleAttribute
        visible: active
        width: 27; height: 27
        x: cardStatus.along(82, width)
        y: cardStatus.fromTitle(0, height)
        sourceComponent: AttributeBadge {
            objectName: "fieldAttribute-" + (cardStatus.cardData.instance || 0)
            attribute: cardStatus.attribute
            label: cardStatus.cardData.attribute || ""
            selected: false
            hovered: false
        }
    }
    Rectangle {
        id: newName
        objectName: "fieldChangedName-" + (cardStatus.cardData.instance || 0)
        visible: cardStatus.faceUp && !!cardStatus.cardData.changedName
        readonly property real start: levelBadge.visible ? levelBadge.width + 2 : 18
        x: cardStatus.along(start, width)
        y: cardStatus.fromTitle(2, height)
        width: (seal.visible ? 81 : 112) - start
        height: 20; radius: 4
        color: "#fa142843"
        border.color: "#9978ceee"
        Text {
            objectName: "fieldNameText-" + (cardStatus.cardData.instance || 0)
            anchors.fill: parent; anchors.leftMargin: 3; anchors.rightMargin: 3
            text: cardStatus.cardData.changedName || ""
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: 11
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            font.family: "Microsoft YaHei UI"
            font.pixelSize: 13; font.weight: Font.DemiBold
            color: "#bceaff"
        }
    }
    Rectangle {
        id: counters
        objectName: "fieldCounters-" + (cardStatus.cardData.instance || 0)
        readonly property string text: cardStatus.cardData.counterText || ""
        visible: cardStatus.faceUp && cardStatus.cardData.counterTotal > 0
        x: cardStatus.along(2, width)
        y: cardStatus.fromTitle(levelBadge.visible || newName.visible ? 26 : 2, height)
        height: 21; width: Math.max(height, digits.implicitWidth + 10)
        radius: height / 2
        color: "#142138"
        border.color: "#e4be76"
        Accessible.name: text
        HoverHandler { id: countHover }
        Text {
            id: digits
            objectName: "fieldCounterTotal-" + (cardStatus.cardData.instance || 0)
            anchors.centerIn: parent
            text: String(cardStatus.cardData.counterTotal || 0)
            font.family: stats.numberFamily
            font.pixelSize: text.length > 3 ? 13 : 16
            font.weight: Font.DemiBold
            color: "#ffda87"
        }
    }
    Rectangle {
        id: changes
        objectName: "fieldChangesBadge-" + (cardStatus.cardData.instance || 0)
        visible: cardStatus.faceUp && raceLabel.text.length > 0
        anchors.horizontalCenter: parent.horizontalCenter
        readonly property real inset: stats.visible ? stats.height + 2 : scaleBadge.visible ? scaleBadge.height + 2 : 3
        y: cardStatus.opponent ? inset : parent.height - height - inset
        width: Math.min(parent.width - 4, raceLabel.implicitWidth + 12)
        height: 19; radius: 4
        color: Theme.badge
        Text {
            id: raceLabel
            objectName: "fieldChanges-" + (cardStatus.cardData.instance || 0)
            anchors.centerIn: parent
            text: {
                const race = cardStatus.changedRace ? cardStatus.cardData.race : ""
                const value = race && !race.endsWith("族") ? race + "族" : race
                if (cardStatus.changedAttribute && !cardStatus.singleAttribute)
                    return [value, cardStatus.cardData.attribute].filter(Boolean).join(" · ")
                return value
            }
            width: Math.min(implicitWidth, changes.width - 8)
            elide: Text.ElideRight
            font.family: "Microsoft YaHei UI"
            font.pixelSize: 13
            font.weight: Font.DemiBold
            color: Theme.increased
        }
    }
}
