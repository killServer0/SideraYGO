import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

ColumnLayout {
    id: filters
    required property int resultCount
    signal searchRequested(string text, var options)
    spacing: 7

    property var currentType: types[0]
    readonly property int category: currentType.value
    property int subtype: -1
    property int attribute: 0
    property int race: 0
    readonly property var attributes: client.cardCount ? client.declarationFlags(false).slice(1) : []
    readonly property var races: client.cardCount ? client.declarationFlags(true).slice(1) : []
    readonly property var types: [
        {name: "全部", value: 0, accent: Theme.own, columns: 1, options: []},
        {name: "怪兽", value: 1, accent: "#f4c48c", columns: 5, options: [
            ["通常", 0x10], ["效果", 0x20], ["仪式", 0x80], ["调整", 0x1000], ["灵摆", 0x1000000],
            ["融合", 0x40], ["同调", 0x2000], ["超量", 0x800000], ["连接", 0x4000000], ["特召", 0x2000000],
            ["反转", 0x200000], ["灵魂", 0x200], ["同盟", 0x400], ["二重", 0x800], ["卡通", 0x400000]
        ]},
        {name: "魔法", value: 2, accent: "#75e4c9", columns: 3, options: [
            ["通常", 0], ["速攻", 0x10000], ["永续", 0x20000], ["装备", 0x40000], ["场地", 0x80000], ["仪式", 0x80]
        ]},
        {name: "陷阱", value: 4, accent: "#f4a5ce", columns: 3, options: [
            ["通常", 0], ["永续", 0x20000], ["反击", 0x100000]
        ]}
    ]

    function search() {
        delay.stop()
        const options = {type: category, subtype, attribute, race, level: level.value,
                         scale: scaleFilter.value, effects: effects.checked}
        for (const [key, field] of [["attackMin", attackMin], ["attackMax", attackMax],
                                    ["defenseMin", defenseMin], ["defenseMax", defenseMax]]) {
            if (field.text === "?") options[key.startsWith("attack") ? "attackUnknown" : "defenseUnknown"] = true
            else if (field.text && field.acceptableInput) options[key] = Number(field.text)
        }
        searchRequested(query.text, options)
    }
    function clearMonster() {
        attribute = race = 0
        level.value = scaleFilter.value = -1
        for (const field of [attackMin, attackMax, defenseMin, defenseMax]) field.clear()
    }
    function chooseType(type) {
        currentType = type
        subtype = -1
        if (category !== 1) {
            clearMonster()
            advanced.checked = false
        }
        search()
    }
    function reset() {
        query.clear()
        effects.checked = false
        currentType = types[0]
        subtype = -1
        clearMonster()
        search()
    }
    Timer { id: delay; interval: 180; onTriggered: filters.search() }

    component Option: AbstractButton {
        id: option
        property color accent: Theme.own
        property bool heading: false
        property bool selected: false
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredWidth: 1
        Layout.preferredHeight: 28
        hoverEnabled: true
        padding: 0
        Accessible.checkable: true
        Accessible.checked: selected
        background: Rectangle {
            radius: 5
            color: option.down ? Theme.primaryDown : option.selected ? option.accent
                 : option.hovered ? Theme.buttonHover : option.heading ? Qt.alpha(option.accent, 0.15) : Theme.button
            border.color: option.visualFocus ? Theme.text : option.hovered ? option.accent
                        : option.heading ? Qt.alpha(option.accent, 0.4) : "transparent"
        }
        contentItem: Text {
            text: option.text
            font.pixelSize: option.heading ? 15 : 13
            font.bold: option.heading || option.selected
            color: option.selected || option.down ? Theme.primaryInk : option.heading ? option.accent : Theme.text
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
    }
    component SearchField: TextField {
        id: field
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredWidth: 70
        Layout.preferredHeight: 32
        leftPadding: 10
        background: Rectangle {
            radius: 5
            color: Theme.canvas
            border.color: field.activeFocus ? Theme.own : Theme.borderSoft
        }
        onAccepted: filters.search()
    }
    component StatField: SearchField {
        validator: RegularExpressionValidator { regularExpression: /\?|\d{0,7}/ }
        onTextChanged: delay.restart()
    }
    component NumberFilter: SpinBox {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredWidth: 100
        Layout.preferredHeight: 32
        from: -1
        value: -1
        Component.onCompleted: {
            up.indicator.width = 30
            down.indicator.width = 30
        }
        textFromValue: value => value < 0 ? "全部" : String(value)
        onValueModified: filters.search()
    }
    component Caption: Label {
        Layout.preferredWidth: 50
        horizontalAlignment: Text.AlignHCenter
        color: Theme.muted
        font.pixelSize: 13
    }

    RowLayout {
        Layout.fillWidth: true
        Label { text: "卡片检索"; color: Theme.text; font.bold: true; font.pixelSize: 16 }
        Item { Layout.fillWidth: true }
        UiButton {
            objectName: "resetDeckFilters"
            Layout.preferredHeight: 27
            text: "重置"
            onClicked: filters.reset()
        }
    }
    RowLayout {
        Layout.fillWidth: true
        SearchField {
            id: query
            objectName: "deckSearchInput"
            placeholderText: effects.checked ? "卡名、卡号或效果文本" : "输入卡名或卡号"
            rightPadding: 30
            onTextChanged: delay.restart()
            Option {
                objectName: "clearDeckQuery"
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 28; height: 28
                visible: query.text.length > 0
                text: "×"
                Accessible.name: "清空关键词"
                onClicked: { query.clear(); query.forceActiveFocus(); filters.search() }
            }
        }
        Option {
            id: effects
            objectName: "deckSearchEffects"
            Layout.fillWidth: false
            Layout.preferredWidth: 76
            Layout.preferredHeight: 32
            text: "含卡文"
            checkable: true
            selected: checked
            onClicked: filters.search()
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 5
        Repeater {
            model: filters.types
            delegate: Option {
                required property var modelData
                objectName: "deckType-" + modelData.value
                Layout.preferredHeight: 36
                text: modelData.name
                accent: modelData.accent
                heading: true
                selected: filters.category === modelData.value
                onClicked: filters.chooseType(modelData)
            }
        }
    }
    GridLayout {
        objectName: "deckSubtypes"
        visible: filters.category !== 0
        Layout.fillWidth: true
        columns: filters.currentType.columns
        rowSpacing: 5
        columnSpacing: 5
        Repeater {
            model: filters.currentType.options
            delegate: Option {
                required property var modelData
                objectName: "deckSubtype-" + filters.category + "-" + modelData[1]
                Layout.preferredHeight: 30
                text: modelData[0]
                Accessible.name: text + filters.currentType.name
                accent: filters.currentType.accent
                selected: filters.subtype === modelData[1]
                onClicked: {
                    filters.subtype = selected ? -1 : modelData[1]
                    filters.search()
                }
            }
        }
    }

    Rectangle { visible: filters.category === 1; Layout.fillWidth: true; implicitHeight: 1; color: Theme.borderSoft }
    RowLayout {
        visible: filters.category === 1 && filters.attributes.length > 0
        Layout.fillWidth: true
        spacing: 4
        Caption { text: "属性" }
        Repeater {
            model: filters.attributes
            delegate: Option {
                required property var modelData
                objectName: "deckAttribute-" + modelData.value
                text: modelData.name
                selected: filters.attribute === modelData.value
                onClicked: { filters.attribute = selected ? 0 : modelData.value; filters.search() }
            }
        }
    }
    RowLayout {
        visible: filters.category === 1
        Layout.fillWidth: true
        spacing: 3
        Caption { text: filters.subtype === 0x4000000 ? "LINK" : filters.subtype === 0x800000 ? "阶级" : "等级" }
        Repeater {
            model: 12
            delegate: Option {
                required property int index
                objectName: "deckLevel-" + (index + 1)
                text: index + 1
                accent: Theme.gold
                selected: level.value === index + 1
                onClicked: { level.value = selected ? -1 : index + 1; filters.search() }
            }
        }
    }
    GridLayout {
        visible: filters.category === 1 && filters.races.length > 0
        Layout.fillWidth: true
        columns: 7
        columnSpacing: 3
        rowSpacing: 3
        uniformCellWidths: true
        Caption { text: "种族"; Layout.columnSpan: 2; Layout.fillWidth: true; Layout.preferredWidth: 1 }
        Repeater {
            model: filters.races
            delegate: Option {
                required property var modelData
                objectName: "deckRace-" + modelData.value
                text: modelData.name
                selected: filters.race === modelData.value
                onClicked: { filters.race = selected ? 0 : modelData.value; filters.search() }
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        Label {
            Layout.fillWidth: true
            text: filters.resultCount === 200 ? "前 200 张" : filters.resultCount + " 张"
            color: Theme.secondary
            font.pixelSize: 13
        }
        UiButton {
            id: advanced
            visible: filters.category === 0 || filters.category === 1
            objectName: "advancedDeckFilters"
            checkable: true
            Layout.preferredHeight: 28
            readonly property bool filtered: (filters.category === 0 && level.value >= 0)
                || level.value > 12 || level.value === 0 || scaleFilter.value >= 0
                || !!attackMin.text || !!attackMax.text || !!defenseMin.text || !!defenseMax.text
            text: checked ? "收起筛选" : filtered ? "进阶筛选 •" : "进阶筛选"
        }
    }
    GridLayout {
        visible: advanced.checked
        Layout.fillWidth: true
        columns: 2
        Label { text: "等级 / 阶级 / LINK"; color: Theme.muted; font.pixelSize: 12 }
        Label { text: "灵摆刻度"; color: Theme.muted; font.pixelSize: 12 }
        NumberFilter { id: level; to: 99 }
        NumberFilter { id: scaleFilter; to: 255 }
    }
    GridLayout {
        visible: advanced.checked
        Layout.fillWidth: true
        columns: 4
        Label { text: "ATK"; color: Theme.secondary }
        StatField { id: attackMin; objectName: "attackMinFilter"; placeholderText: "下限" }
        Label { text: "–"; color: Theme.muted }
        StatField { id: attackMax; placeholderText: "上限" }
        Label { text: "DEF"; color: Theme.secondary }
        StatField { id: defenseMin; placeholderText: "下限" }
        Label { text: "–"; color: Theme.muted }
        StatField { id: defenseMax; placeholderText: "上限" }
    }
    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.borderSoft }
}
