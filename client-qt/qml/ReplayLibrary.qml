import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import "Theme.js" as Theme

AnimatedDialog {
    id: library
    objectName: "replayLibrary"
    width: Math.min(1100, parent.width - 40)
    height: Math.min(816, parent.height - 44)
    title: "录像库"
    inlineHeading: true
    modal: true
    rightClickEnabled: true
    onRightClicked: close()
    signal saveRequested()

    readonly property var catalog: client.replayIndex
    readonly property color accent: Theme.accent(Window.window)
    readonly property int timeWidth: 148
    readonly property int playerWidth: Math.floor((list.width - timeWidth - 146) / 2)
    readonly property int handWidth: Math.floor(playerWidth * 0.54)
    onAboutToShow: {
        search.clear()
        client.refreshReplays()
        list.positionViewAtBeginning()
    }
    onClosed: catalog.clear()
    Connections {
        target: client.session
        function onReplaySaved(file) {
            if (library.visible) client.refreshReplays()
        }
    }
    function tip(value) {
        return "<span>" + value.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/\n/g, "<br>") + "</span>"
    }
    function play(file) {
        if (client.session.practiceMode) client.engine.stopPractice()
        if (client.engine.openReplay(file)) close()
    }
    FileDialog {
        id: external
        title: "打开录像并保存本地副本"
        nameFilters: ["YGOPro 录像 (*.yrp)"]
        onAccepted: library.play(selectedFile)
    }

    component Line: Label {
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font.pixelSize: 13
        color: Theme.secondary
        HoverHandler { id: lineHover }
        ToolTip.visible: truncated && lineHover.hovered
        ToolTip.text: library.tip(text)
    }

    component Player: Item {
        id: player
        required property var info
        required property color ink
        width: library.playerWidth
        height: 82
        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - library.handWidth - 9
            spacing: 2
            Line {
                width: parent.width
                text: player.info.name || "未命名玩家"
                font.pixelSize: 17; font.bold: true
                color: Theme.text
            }
            Line {
                width: parent.width
                text: player.info.series || "—"
                color: player.ink; font.pixelSize: 14
            }
            Line {
                width: parent.width
                text: "主卡 " + player.info.mainCount + "    额外 " + player.info.extraCount
                color: Theme.muted
            }
        }
        Item {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: library.handWidth
            height: 58
            readonly property int shown: Math.min(5, player.info.opening.length)
            readonly property int cardWidth: Math.floor((width - 12) / 5)
            Repeater {
                model: parent.shown
                delegate: Rectangle {
                    id: thumb
                    required property int index
                    readonly property var card: client.cardInfo(player.info.opening[index])
                    x: index * (width + 3)
                    width: parent.cardWidth
                    height: width * 254 / 177
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.button
                    border.color: Theme.border
                    radius: 2
                    Image {
                        id: face
                        anchors.fill: parent
                        source: thumb.card.image
                        sourceSize.width: 128
                        asynchronous: true
                    }
                    Label {
                        anchors.fill: parent
                        anchors.margins: 2
                        visible: face.status !== Image.Ready
                        text: thumb.card.name
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        wrapMode: Text.WrapAnywhere
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        font.pixelSize: 11; color: Theme.secondary
                    }
                    HoverHandler { id: handHover }
                    ToolTip.visible: handHover.hovered
                    ToolTip.text: library.tip(thumb.card.name)
                }
            }
            Line { visible: !parent.shown; anchors.centerIn: parent; text: "无起手牌"; color: Theme.muted }
            Rectangle {
                visible: player.info.opening.length > 5
                anchors.right: parent.right; anchors.bottom: parent.bottom
                width: 36; height: 22; radius: 6; color: Theme.badge; border.color: player.ink
                Label { anchors.centerIn: parent; text: "+" + (player.info.opening.length - 5); color: Theme.text }
                HoverHandler { id: moreHover }
                ToolTip.visible: moreHover.hovered
                ToolTip.text: moreHover.hovered ? library.tip(player.info.opening.slice(5).map(code => client.cardInfo(code).name).join("\n")) : ""
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 10
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            ControlIcon { kind: "film"; width: 29; height: 29; ink: library.accent }
            Label { text: library.title; color: Theme.text; font.pixelSize: 22; font.bold: true }
            TextField {
                id: search
                objectName: "replayFilter"
                Layout.leftMargin: 18
                Layout.fillWidth: true
                Layout.preferredHeight: 39
                leftPadding: 40; rightPadding: 36
                font.pixelSize: 14
                placeholderText: "搜索玩家、系列、卡名、录像名或日期，空格组合"
                background: Rectangle {
                    color: Theme.input; radius: 10
                    border.color: search.activeFocus ? library.accent : Theme.borderSoft
                }
                HomeIcon { glyph: 7; x: 11; anchors.verticalCenter: parent.verticalCenter; width: 20; ink: Theme.muted }
                ToolButton {
                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    width: 34; height: 32; text: "×"; font.pixelSize: 19
                    visible: search.text.length > 0; Accessible.name: "清空搜索"
                    onClicked: { search.clear(); search.forceActiveFocus() }
                }
                onTextChanged: {
                    library.catalog.filter(text)
                    list.positionViewAtBeginning()
                }
                onAccepted: if (!library.catalog.busy && list.count === 1) library.play(list.model.get(0).file)
            }
            UiButton {
                objectName: "savePendingReplays"
                visible: client.session.unsavedReplayCount > 0
                text: "待保存录像（" + client.session.unsavedReplayCount + "）"
                onClicked: library.saveRequested()
            }
            UiButton {
                text: "打开外部录像…"; primary: true
                implicitHeight: 38; font.pixelSize: 14
                onClicked: external.open()
            }
        }

        Row {
            Layout.fillWidth: true
            Layout.leftMargin: 16
            Layout.topMargin: 5
            spacing: 0
            Line { width: library.timeWidth + 14; text: "开局时间 / 录像名"; color: Theme.muted }
            Repeater {
                model: ["先攻", "后攻"]
                Row {
                    required property string modelData
                    required property int index
                    Line {
                        width: library.playerWidth - library.handWidth
                        text: modelData + "  /  主要系列"
                        font.bold: true
                        color: index ? Theme.gold : Theme.own
                    }
                    Line { width: library.handWidth + 48; text: "起手牌"; color: Theme.muted }
                }
            }
        }

        ListView {
            id: list
            objectName: "localReplayList"
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 6
            readonly property int rows: Math.max(1, Math.floor((height + spacing) / 88))
            snapMode: ListView.SnapToItem
            reuseItems: true
            boundsBehavior: Flickable.StopAtBounds
            model: library.catalog
            ScrollBar.vertical: ScrollBar {}
            delegate: ItemDelegate {
                id: row
                required property var record
                readonly property string time: record.started || record.modified
                width: list.width - 12
                height: (list.height + list.spacing) / list.rows - list.spacing
                padding: 0
                hoverEnabled: true
                Accessible.name: "播放 " + record.name
                background: Rectangle {
                    color: row.down ? Theme.buttonDown : row.hovered ? Theme.buttonHover : Theme.input
                    border.color: row.hovered || row.visualFocus ? library.accent : Theme.borderSoft
                    radius: 12
                }
                contentItem: Item {
                    Column {
                        x: 16; width: library.timeWidth - 10
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        readonly property bool automaticName: /^\d{4}-\d\d-\d\d \d\d-\d\d-\d\d$/.test(row.record.name)
                        HoverHandler { id: timeHover }
                        ToolTip.visible: automaticName && timeHover.hovered
                        ToolTip.text: library.tip(row.record.name + ".yrp")
                        Line { text: row.time.slice(0,10) + (row.record.started ? "" : "  修改"); color: Theme.muted }
                        Line { text: row.time.slice(11); font.pixelSize: 18; font.bold: true; color: Theme.text }
                        Line {
                            visible: !parent.automaticName && !row.record.problem
                            text: row.record.name; width: parent.width; font.pixelSize: 13; elide: Text.ElideMiddle
                        }
                    }
                    Rectangle {
                        x: library.timeWidth; y: 14
                        height: parent.height - 28; width: 1; color: Theme.borderSoft
                    }
                    Row {
                        x: library.timeWidth + 30
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !row.record.problem
                        Player { info: row.record.first || ({"opening":[]}); ink: Theme.own }
                        Line {
                            width: 48; height: 82; text: "VS"; color: Theme.muted
                            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                            font.pixelSize: 14; font.italic: true; font.bold: true
                        }
                        Player { info: row.record.second || ({"opening":[]}); ink: Theme.gold }
                    }
                    Column {
                        x: library.timeWidth + 30
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !!row.record.problem
                        spacing: 4
                        Line { text: row.record.name; width: row.width - library.timeWidth - 110; font.pixelSize: 16; color: Theme.text }
                        Line { text: "无法预览  ·  " + (row.record.problem || ""); color: Theme.muted }
                    }
                    HomeIcon {
                        anchors.right: parent.right; anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        glyph: 5; width: 31; ink: row.hovered ? Theme.text : library.accent
                    }
                }
                onClicked: library.play(record.file)
            }
            Column {
                anchors.centerIn: parent
                visible: !list.count
                spacing: 12
                ControlIcon { anchors.horizontalCenter: parent.horizontalCenter; kind: "film"; width: 48; height: 48; ink: Theme.muted }
                Label {
                    color: Theme.secondary; font.pixelSize: 16
                    text: library.catalog.busy ? "正在读取录像…" : search.text.trim() ? "没有匹配的录像" : "保存或成功打开的录像会显示在这里"
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 12
            Label {
                text: search.text.trim() ? list.count + " / " + library.catalog.scanned + " 份录像" : list.count + " 份录像"
                color: library.accent; font.bold: true; font.pixelSize: 14
            }
            Label {
                text: library.catalog.busy ? "正在读取…" : "最近修改优先"
                color: Theme.muted
            }
            Item { Layout.fillWidth: true }
            UiButton { text: "打开录像目录"; onClicked: Qt.openUrlExternally(client.replayDirectory) }
            UiButton { text: "关闭"; onClicked: library.close() }
        }
    }
}
