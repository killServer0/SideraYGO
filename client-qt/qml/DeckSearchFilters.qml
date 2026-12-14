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
    property var subtypes: []
    property int requiredTraits: 0
    property int minLevel: -1
    property int maxLevel: -1
    property int attribute: 0
    property int race: 0
    readonly property var attributes: client.cardCount ? client.declarationFlags(false).slice(1) : []
    readonly property var races: client.cardCount ? client.declarationFlags(true).slice(1) : []
    readonly property var types: [
        {name: "全部", value: 0, accent: Theme.own, columns: 1, options: []},
        {name: "怪兽", value: 1, accent: "#f4c48c", columns: 4, options: [
            ["通常", 0x10, "#f4d580"], ["效果", 0x20, "#ffab76"], ["仪式", 0x80, "#86c5ff"], ["灵摆", 0x1000000, "#69e0b0"],
            ["融合", 0x40, "#d5a4fc"], ["同调", 0x2000, "#eff6ff"], ["超量", 0x800000, "#bdc4d7"], ["连接", 0x4000000, "#6ca0ff"]
        ]},
        {name: "魔法", value: 2, accent: "#75e4c9", columns: 3, options: [
            ["通常", 0], ["速攻", 0x10000], ["永续", 0x20000], ["装备", 0x40000], ["场地", 0x80000], ["仪式", 0x80]
        ]},
        {name: "陷阱", value: 4, accent: "#f4a5ce", columns: 3, options: [
            ["通常", 0], ["永续", 0x20000], ["反击", 0x100000]
        ]}
    ]

    readonly property var traits: [
        ["调整", 0x1000], ["特召", 0x2000000], ["反转", 0x200000], ["灵魂", 0x200],
        ["同盟", 0x400], ["二重", 0x800], ["卡通", 0x400000]
    ]
    // 和对局中的属性徽记使用相同的位序与颜色，缺少某种属性的卡库也不影响其他颜色。
    readonly property var attributeColors: ({
        1: "#eabb83", 2: "#7ecbff", 4: "#ff997c", 8: "#76e9c1", 16: "#ffe588", 32: "#c6a8ff", 64: "#f6f2e6"
    })
    function selectLevels(first, last) {
        minLevel = first
        maxLevel = last
        search()
    }
    function chooseSubtype(value) {
        subtypes = subtypes.includes(value) ? subtypes.filter(bit => bit !== value) : subtypes.concat([value])
        search()
    }
    function search() {
        delay.stop()
        const options = {type: category, subtypes, requiredTraits, attribute, race,
                         levelMin: minLevel, levelMax: maxLevel,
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
        minLevel = maxLevel = scaleFilter.value = -1
        for (const field of [attackMin, attackMax, defenseMin, defenseMax]) field.clear()
    }
    function chooseType(type) {
        currentType = type
        subtypes = []
        requiredTraits = 0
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
        subtypes = []
        requiredTraits = 0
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
            up.indicator.width = 24
            down.indicator.width = 24
        }
        textFromValue: value => value < 0 ? "全部" : String(value)
    }
    component Caption: Label {
        color: Theme.secondary
        font.pixelSize: 13
    }

    RowLayout {
        Layout.fillWidth: true
        Label { text: "卡片检索"; color: Theme.text; font.bold: true; font.pixelSize: 16 }
        Label {
            Layout.fillWidth: true
            Layout.leftMargin: 5
            text: filters.resultCount === 200 ? "前 200 张" : filters.resultCount + " 张"
            color: Theme.muted
            font.pixelSize: 12
        }
        UiButton {
            id: advanced
            objectName: "advancedDeckFilters"
            visible: filters.category === 0 || filters.category === 1
            checkable: true
            Layout.preferredHeight: 27
            readonly property bool filtered: scaleFilter.value >= 0
                || !!attackMin.text || !!attackMax.text || !!defenseMin.text || !!defenseMax.text
            text: checked ? "收起筛选" : filtered ? "进阶筛选 •" : "进阶筛选"
        }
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
                id: frame
                objectName: "deckSubtype-" + filters.category + "-" + modelData[1]
                Layout.preferredHeight: 32
                text: modelData[0]
                Accessible.name: text + filters.currentType.name
                accent: modelData[2] || filters.currentType.accent
                selected: filters.subtypes.includes(modelData[1])
                readonly property bool monster: filters.category === 1
                readonly property bool xyz: monster && modelData[1] === 0x800000
                ToolTip.visible: hovered && monster && modelData[1] === 0x20
                ToolTip.delay: 500
                ToolTip.text: "主卡组效果怪兽，不含灵摆和仪式"
                background: Rectangle {
                    radius: 7
                    color: frame.selected ? frame.accent : frame.hovered ? Theme.buttonHover :
                           frame.xyz ? "#090e1c" : Qt.tint("#101d36", Qt.alpha(frame.accent, 0.1))
                    border.color: frame.visualFocus || frame.hovered ? frame.accent : Qt.alpha(frame.accent, 0.24)
                }
                contentItem: Item {
                    Row {
                        anchors.centerIn: parent
                        spacing: 7
                        Rectangle {
                            visible: frame.monster
                            anchors.verticalCenter: parent.verticalCenter
                            width: 13; height: 18; radius: 2
                            color: frame.xyz ? "#202332" : frame.modelData[1] === 0x1000000 ? "#ffad6e" : frame.accent
                            border.color: frame.selected ? Theme.primaryInk : frame.xyz ? "#c3ccde" : "#50ffffff"
                            Rectangle {
                                x: 3; y: 4; width: 7; height: 7; radius: 1
                                color: frame.xyz ? "#818aa4" : "#af0c1930"
                            }
                            Rectangle {
                                x: 2; y: 12; width: 9; height: 4; radius: 1
                                color: frame.modelData[1] === 0x1000000 ? "#1db785" : "#88ffffff"
                            }
                        }
                        Text {
                            text: frame.text
                            color: frame.selected ? Theme.primaryInk : frame.accent
                            font.pixelSize: 14; font.weight: Font.DemiBold
                        }
                    }
                }
                onClicked: filters.chooseSubtype(modelData[1])
            }
        }
    }
    RowLayout {
        visible: filters.category === 1
        Layout.fillWidth: true
        spacing: 4
        Repeater {
            model: filters.traits
            delegate: Option {
                required property var modelData
                objectName: "deckSubtype-1-" + modelData[1]
                text: modelData[0]
                accent: filters.currentType.accent
                selected: !!(filters.requiredTraits & modelData[1])
                ToolTip.visible: hovered
                ToolTip.delay: 500
                ToolTip.text: "已选特性需同时满足"
                onClicked: { filters.requiredTraits ^= modelData[1]; filters.search() }
            }
        }
    }
    Rectangle { visible: filters.category === 1; Layout.fillWidth: true; implicitHeight: 1; color: Theme.borderSoft }
    RowLayout {
        visible: filters.category === 1 && filters.attributes.length > 0
        Layout.fillWidth: true
        spacing: 3
        Caption { text: "属性"; Layout.rightMargin: 6 }
        Repeater {
            model: filters.attributes
            delegate: Option {
                id: orb
                required property var modelData
                objectName: "deckAttribute-" + modelData.value
                Layout.preferredHeight: 36
                text: modelData.name
                accent: filters.attributeColors[modelData.value] || Theme.own
                selected: !!(filters.attribute & modelData.value)
                background: Item {
                    Rectangle {
                        anchors.centerIn: parent
                        width: 34; height: 34; radius: 17
                        color: orb.selected ? orb.accent : Qt.tint("#102239", Qt.alpha(orb.accent, orb.hovered ? 0.32 : 0.11))
                        border.color: orb.hovered || orb.visualFocus ? Theme.text : Qt.alpha(orb.accent, 0.62)
                        Rectangle {
                            anchors.fill: parent; anchors.margins: 3; radius: 14; color: "transparent"
                            border.color: orb.selected ? Qt.alpha(Theme.primaryInk, 0.55) : Qt.alpha(orb.accent, 0.18)
                        }
                    }
                }
                contentItem: Text {
                    text: orb.text; font.pixelSize: 16; font.weight: Font.DemiBold
                    color: orb.selected ? Theme.primaryInk : orb.accent
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                }
                onClicked: { filters.attribute ^= modelData.value; filters.search() }
            }
        }
    }
    DeckLevelRange {
        visible: filters.category === 1
        Layout.fillWidth: true
        caption: filters.subtypes.length === 1 && filters.subtypes[0] === 0x4000000 ? "LINK"
               : filters.subtypes.length === 1 && filters.subtypes[0] === 0x800000 ? "阶级" : "等级"
        lower: minLevel
        upper: maxLevel
        onChosen: (first, last) => filters.selectLevels(first, last)
    }
    RowLayout {
        id: raceRow
        Layout.fillWidth: true
        visible: filters.category === 1 && filters.races.length > 0
        spacing: 8
        Caption { text: "种族" }
        Option {
            id: raceButton
            objectName: "deckRacePicker"
            Layout.preferredHeight: 32
            readonly property var names: filters.races.filter(r => filters.race & r.value).map(r => r.name)
            text: names.length > 3 ? names.slice(0, 2).join("、") + " 等 " + names.length + " 种" : names.join("、") || "全部种族"
            selected: filters.race !== 0
            contentItem: Text {
                text: raceButton.text
                leftPadding: 11; rightPadding: 26; elide: Text.ElideRight; verticalAlignment: Text.AlignVCenter
                color: raceButton.selected ? Theme.primaryInk : Theme.secondary
                font.pixelSize: 13
                Text {
                    anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
                    color: parent.color; text: racePopup.opened ? "▴" : "▾"
                }
            }
            onClicked: racePopup.open()
        }
        Option {
            objectName: "clearDeckRace"
            visible: filters.race !== 0
            Layout.fillWidth: false
            Layout.preferredWidth: 32
            Layout.preferredHeight: 32
            text: "×"
            Accessible.name: "清除种族"
            onClicked: { filters.race = 0; filters.search() }
        }
    }
    Popup {
        id: racePopup
        objectName: "deckRacePopup"
        y: raceRow.y + raceRow.height + 5
        width: filters.width
        padding: 8
        focus: true
        modal: true
        dim: false
        background: Rectangle { radius: 10; color: "#101e39"; border.color: "#506584" }
        contentItem: GridLayout {
            columns: 4
            uniformCellWidths: true
            columnSpacing: 4
            rowSpacing: 4
            Option {
                objectName: "deckRace-0"
                Layout.columnSpan: 2
                text: "全部种族"
                selected: filters.race === 0
                onClicked: { filters.race = 0; filters.search() }
            }
            Repeater {
                model: filters.races
                delegate: Option {
                    required property var modelData
                    objectName: "deckRace-" + modelData.value
                    text: modelData.name
                    selected: !!(filters.race & modelData.value)
                    onClicked: { filters.race ^= modelData.value; filters.search() }
                }
            }
            UiButton {
                objectName: "finishDeckRaces"
                Layout.columnSpan: 4
                Layout.fillWidth: true
                text: raceButton.names.length ? "完成  ·  已选 " + raceButton.names.length + " 种" : "完成"
                onClicked: racePopup.close()
            }
        }
    }
    RowLayout {
        visible: advanced.checked
        Layout.fillWidth: true
        Label { text: "灵摆刻度"; color: Theme.secondary }
        NumberFilter { id: scaleFilter; to: 255; onValueModified: filters.search() }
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
