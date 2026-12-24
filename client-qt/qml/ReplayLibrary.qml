import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import "Theme.js" as Theme

AnimatedDialog {
    id: library
    property var clientUpdater: null
    objectName: "replayLibrary"
    width: Math.min(1100, parent.width - 40)
    height: Math.min(816, parent.height - 44)
    title: "录像库"
    inlineHeading: true
    modal: true
    rightClickEnabled: true
    onRightClicked: close()
    signal saveRequested()
    signal deckRequested()
    property var deckDocument: null
    property string deckTitle: ""
    function showDeck(row,seat,info) {
        if (loading || deckDocument) return
        deckDocument = client.openReplayDeck(row,seat)
        if (!deckDocument) return
        deckTitle = (info.name || (seat ? "后攻" : "先攻")) + " · " + (seriesName(info) || "录像卡组")
        close()
    }
    function seriesName(info) {
        return info.series || ""
    }

    readonly property var catalog: client.replayIndex
    readonly property color accent: Theme.accent(Window.window)
    property string sourceFilter: ""
    function filterRows() {
        catalog.filter(search.text,sourceFilter)
        list.positionViewAtBeginning()
    }
    readonly property int timeWidth: 158
    readonly property int playerWidth: Math.floor((list.width - timeWidth - 204) / 2)
    readonly property int handWidth: Math.floor(playerWidth * 0.54)
    property string deleteError: ""
    property bool loading: false
    property bool acceptingInput: false
    signal resourcesRequested()
    property bool restorePlayback: false
    property bool fromLibrary: false
    property real savedScroll: 0
    property bool restoring: false
    function restorePosition() {
        if (!restoring || catalog.busy || !visible) return
        list.forceLayout()
        list.contentY=list.originY+Math.max(0,Math.min(savedScroll,list.contentHeight-list.height))
        restoring=false
    }
    Connections {
        target:library.catalog
        function onProgressChanged(){ if(library.restoring)Qt.callLater(library.restorePosition) }
    }
    property string playbackName: ""
    property var exporter: null
    onOpened: search.forceActiveFocus()
    onAboutToShow: {
        acceptingInput = true
        if (deckDocument) {
            deckDocument = null
            return
        }
        deleteError = ""
        if (restorePlayback) {
            restorePlayback=false
            restoring=true
            client.refreshReplays()
            catalog.filter(search.text,sourceFilter)
            Qt.callLater(restorePosition)
            return
        }
        search.clear()
        client.refreshReplays()
        filterRows()
        list.positionViewAtBeginning()
    }
    onAboutToHide: {
        // 回放已开始时，录像库还会短暂淡出，期间不能再次打开录像。
        acceptingInput = false
        if(exporter)exporter.clearError()
        restoring=false
        if (loading) {
            loading = false
            client.engine.cancel()
        }
        failure.close()
        edit.close()
    }
    onClosed: {
        if (deckDocument) deckRequested()
        else catalog.clear()
    }
    Connections {
        target: client.session
        function onReplaySaved(file) {
            if (library.visible) client.refreshReplays()
        }
    }
    function tip(value) {
        return "<span>" + value.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/\n/g, "<br>") + "</span>"
    }
    function play(file,externalFile=false) {
        if (!acceptingInput || loading) return
        if (client.session.practiceMode) client.engine.stopPractice()
        fromLibrary=!externalFile
        savedScroll=list.contentY-list.originY
        playbackName = decodeURIComponent(file.toString().split("/").pop())
        loading = true
        if (!client.engine.openReplay(file))
            failure.show("", "当前无法开始回放，请稍后再试。")
    }
    Connections {
        target: client.engine
        function onReplayAvailable(file) {
            if (!library.loading) return
            library.loading = false
            library.restorePlayback=library.fromLibrary
            library.close()
        }
        function onReplayFailed(detail) {
            if (library.loading) failure.show(detail, "")
        }
    }
    AnimatedDialog {
        id: failure
        objectName: "replayFailure"
        parent: library.parent
        presentationCenter: library.presentationCenter
        title: "无法播放录像"
        width: Math.min(492, parent.width - 32)
        modal: true
        focus: true
        rightClickEnabled: true
        onRightClicked: close()
        property string detail: ""
        property string reason: ""
        property bool expanded: false
        function explain(message) {
            if (/卡库缺少卡片/.test(message)) return "当前卡库缺少录像中使用的卡片，请更新卡库后再试。"
            if (/超时/.test(message)) return "还原录像超时，请稍后再试。"
            if (/无法启动本机引擎/.test(message)) return "回放引擎未能启动，请检查客户端是否完整。"
            if (/attempt to call a nil value \(method '[^']+'\)/.test(message))
                return "回放引擎可能不支持这版卡片脚本，请检查 Sidera 程序更新。"
            if (/不支持此录像格式|扩展头不受支持/.test(message)) return "暂不支持这种录像格式。"
            if (/解压|读取录像|读取不完整|数据不足|数据截断|数据越界|数据不完整/.test(message))
                return "无法读取录像，请检查文件是否完整。"
            return "录像可能与当前卡库或脚本版本不兼容，请检查资源更新。"
        }
        function show(message, hint) {
            library.loading = false
            expanded = false
            detail = message
            reason = hint || explain(message)
            open()
        }
        ColumnLayout {
            width: parent.width
            spacing: 14
            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                Rectangle {
                    implicitWidth: 44; implicitHeight: 44
                    color: "transparent"
                    ControlIcon { anchors.centerIn: parent; width: 28; height: 28; kind: "film"; ink: Theme.error }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Line {
                        Layout.fillWidth: true; Layout.minimumWidth: 0
                        text: library.playbackName; font.pixelSize: 16; font.bold: true
                        color: Theme.text; elide: Text.ElideMiddle
                    }
                    Label {
                        objectName: "replayFailureReason"
                        Layout.fillWidth: true; Layout.minimumWidth: 0
                        text: failure.reason; textFormat: Text.PlainText
                        color: Theme.secondary; font.pixelSize: 14; wrapMode: Text.Wrap
                    }
                }
            }
            ScrollView {
                id: diagnostic
                visible: failure.expanded
                Layout.fillWidth: true; Layout.minimumWidth: 0
                Layout.preferredHeight: 138
                clip: true
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                ScrollBar.vertical: SideraScrollBar {
                    anchors { top: parent.top; bottom: parent.bottom; right: parent.right }
                }
                background: Rectangle { color: Qt.alpha(Theme.canvas, 0.38); radius: 2 }
                TextArea {
                    objectName: "replayFailureDetail"
                    text: failure.detail
                    readOnly: true; selectByMouse: true; textFormat: TextEdit.PlainText
                    wrapMode: TextEdit.Wrap
                    color: Theme.secondary; font.pixelSize: 13
                    padding: 12; background: null
                }
            }
            RowLayout {
                Layout.fillWidth: true
                UiButton {
                    objectName: "replayFailureToggle"
                    visible: !!failure.detail
                    text: failure.expanded ? "收起详情" : "查看详情"
                    onClicked: failure.expanded = !failure.expanded
                }
                Item { Layout.fillWidth: true }
                ClientUpdateCheck {
                    objectName: "replayCheckUpdate"
                    updater: library.clientUpdater
                    showAutomatic: true
                    visible: !!updater?.enabled && !/卡库缺少卡片|不支持此录像格式|扩展头|解压|读取录像|数据截断|数据不完整/.test(failure.detail)
                    onReview: { failure.close(); library.close() }
                }
                IconAction {
                    objectName:"replayFailureResources"
                    visible:/卡库缺少卡片/.test(failure.detail)
                    symbol:"folder";text:"游戏资源";caption:true
                    onClicked:{ failure.close(); library.resourcesRequested() }
                }
                IconAction {
                    symbol: "back"; caption: true
                    objectName: "replayFailureBack"
                    text: "返回录像库"; primary: true
                    onClicked: failure.close()
                }
            }
        }
    }
    FileDialog {
        id: external
        title: "打开录像并保存本地副本"
        nameFilters: ["对局与练习录像 (*.yrp *.syrp)"]
        onAccepted: library.play(selectedFile,true)
    }

    AnimatedDialog {
        id: edit
        objectName: "replayEditDialog"
        parent: library.parent
        presentationCenter: library.presentationCenter
        width: 448
        modal: true
        focus: true
        rightClickEnabled: true
        onRightClicked: close()
        property var targetRecord: ({})
        title: "重命名录像"

        function show(record) {
            targetRecord = record
            library.deleteError = ""
            errorLabel.text = ""
            titleInput.text = record.name.slice(record.name.lastIndexOf("/") + 1)
            open()
        }
        onOpened: {
            titleInput.forceActiveFocus()
            titleInput.selectAll()
        }
        function applyChange() {
            if (!opened || !confirm.enabled) return
            const problem = library.catalog.renameReplay(targetRecord.file, titleInput.text)
            if (problem) {
                errorLabel.text = problem
                titleInput.forceActiveFocus()
            } else close()
        }
        ColumnLayout {
            width: parent.width
            spacing: 12
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                Line {
                    Layout.fillWidth: true
                    text: (edit.targetRecord.started || edit.targetRecord.modified || "")
                        + (edit.targetRecord.first ? "    " + edit.targetRecord.first.name + "  VS  " + edit.targetRecord.second.name : "")
                }
            }
            TextField {
                id: titleInput
                objectName: "replayNameInput"
                Layout.fillWidth: true
                Layout.preferredHeight: 44
                leftPadding: 12; rightPadding: 12
                color: Theme.text; font.pixelSize: 16
                background: GlassInput { invalid: errorLabel.visible }
                placeholderText: "输入录像名或备注"
                selectByMouse: true
                onTextEdited: errorLabel.text = ""
                onAccepted: edit.applyChange()
            }
            Label {
                id: errorLabel
                objectName: "replayEditError"
                visible: text.length > 0
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                textFormat: Text.PlainText
                color: Theme.error
            }
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 4
                Item { Layout.fillWidth: true }
                UiButton {
                    objectName: "replayEditCancel"
                    text: "取消"; onClicked: edit.close()
                }
                UiButton {
                    id: confirm
                    objectName: "replayEditConfirm"
                    text: "保存"
                    enabled: !!titleInput.text.trim()
                    primary: true
                    onClicked: edit.applyChange()
                }
            }
        }
    }

    component RowAction: IconAction {
        width: 34; height: 32
        iconSize: 17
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
        required property int seat
        required property int rowIndex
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
            AbstractButton {
                id: deckButton
                objectName: "replayDeck-" + player.seat
                width: parent.width
                height: 22
                enabled: player.info.mainCount > 0 || player.info.extraCount > 0
                hoverEnabled: true
                Accessible.name: "打开" + (player.info.name || (player.seat ? "后攻" : "先攻")) + "的卡组"
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                background: Rectangle {
                    radius: 5; color: player.ink
                    opacity: deckButton.down ? 0.25 : deckButton.hovered || deckButton.visualFocus ? 0.13 : 0
                }
                contentItem: Item {
                    HomeIcon {
                        glyph: 0; ink: player.ink; width: 17
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Line {
                        x: 21; width: parent.width - x
                        anchors.verticalCenter: parent.verticalCenter
                        text: library.seriesName(player.info) || (deckButton.enabled ? "查看卡组" : "—")
                        color: player.ink; font.pixelSize: 14; elide: Text.ElideMiddle
                        font.underline: deckButton.hovered || deckButton.visualFocus
                    }
                }
                onClicked: library.showDeck(player.rowIndex,player.seat,player.info)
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
                    CardImage {
                        id: face
                        anchors.fill: parent
                        record: thumb.card
                        thumbnail: true
                        sourceSize.width: 128
                        asynchronous: true
                    }
                    Label {
                        anchors.fill: parent
                        anchors.margins: 2
                        visible: !face.imageAvailable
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
            Line { visible: !parent.shown; anchors.centerIn: parent; text: "无起手"; color: Theme.muted }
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
        enabled: library.acceptingInput
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            enabled: !library.loading
            ControlIcon { kind: "film"; width: 29; height: 29; ink: library.accent }
            Label { text: library.title; color: Theme.text; font.pixelSize: 22; font.bold: true }
            SearchInput {
                id: search
                objectName: "replayFilter"
                clearName: "clearReplayFilter"
                Layout.leftMargin: 18
                Layout.fillWidth: true
                Layout.preferredHeight: 39
                placeholderText: "搜索玩家、系列、卡名、日期或录像备注"
                onTextChanged: {
                    library.deleteError = ""
                    library.filterRows()
                }
                onAccepted: if (!library.catalog.busy && list.count === 1) library.play(list.model.get(0).file)
            }
            UiButton {
                objectName: "savePendingReplays"
                visible: client.session.unsavedReplayCount > 0
                text: "待保存录像（" + client.session.unsavedReplayCount + "）"
                onClicked: library.saveRequested()
            }
            IconAction { symbol: "import"; text: "打开录像"; caption: true; hint: "打开外部录像"; onClicked: external.open() }
            IconAction { symbol: "folder"; text: "录像目录"; caption: true; hint: "打开录像目录"; onClicked: Qt.openUrlExternally(client.replayDirectory) }
            IconAction { symbol: "close"; text: "关闭"; enabled: !library.loading; onClicked: library.close() }
        }

        Row {
            spacing: 8
            Repeater {
                model: ["全部","练习","普通对局","MyCard 竞技","其他对局"]
                UiButton {
                    required property int index
                    required property string modelData
                    readonly property string origin: ["","练习","普通","竞技","对局"][index]
                    objectName: "replayOrigin-"+index
                    text: modelData
                    font.pixelSize: 16
                    checked: library.sourceFilter===origin
                    enabled: !library.loading
                    onClicked: {library.sourceFilter=origin; library.filterRows()}
                }
            }
        }
        Row {
            Layout.fillWidth: true
            Layout.leftMargin: 16
            Layout.topMargin: 5
            spacing: 0
            Line { width: library.timeWidth + 14; text: "开局时间 / 局次"; color: Theme.muted }
            Repeater {
                model: ["先攻", "后攻"]
                Row {
                    required property string modelData
                    required property int index
                    Line {
                        width: library.playerWidth - library.handWidth
                        text: modelData + "  /  卡组"
                        font.bold: true
                        color: index ? Theme.gold : Theme.own
                    }
                    Line { width: library.handWidth + (index ? 0 : 48); text: "起手"; color: Theme.muted }
                }
            }
        }

        ListView {
            id: list
            objectName: "localReplayList"
            enabled: !library.loading
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 6
            snapMode: ListView.NoSnap
            reuseItems: true
            boundsBehavior: Flickable.StopAtBounds
            model: library.catalog
            ScrollBar.vertical: SideraScrollBar {}
            delegate: ItemDelegate {
                id: row
                required property int index
                required property var record
                readonly property string time: record.started || record.modified
                readonly property bool grouped: !!record.game
                width: list.width - 12
                height: 86
                padding: 0
                hoverEnabled: true
                Accessible.name: "播放 " + (grouped ? "G" + record.game + " " : "") + record.name
                background: Rectangle {
                    color: row.down ? Theme.buttonDown : row.hovered ? Theme.buttonHover : "transparent"
                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.borderSoft }
                    Rectangle { visible: row.hovered || row.visualFocus; width: 2; height: parent.height; color: library.accent }
                }
                contentItem: Item {
                    Column {
                        x: 16; width: library.timeWidth - 10
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        readonly property bool automaticName: /^\d{4}-\d\d-\d\d \d\d-\d\d-\d\d( G\d+)?$/.test(row.record.name)
                        HoverHandler { id: timeHover }
                        ToolTip.visible: automaticName && timeHover.hovered
                        ToolTip.text: library.tip(row.record.name + (String(row.record.file).toLowerCase().endsWith(".syrp") ? ".syrp" : ".yrp"))
                        Line {
                            visible: !row.grouped
                            text: (row.record.origin ? row.record.origin+"   " : "") + row.time.slice(0,10) + (row.record.started ? "" : "  修改"); color: Theme.muted
                        }
                        Line {
                            text: (row.grouped ? (row.record.origin || "")+"  "+row.time.slice(5,10) + "  " : "") + row.time.slice(11)
                            font.pixelSize: row.grouped ? 15 : 18; font.bold: true; color: Theme.text
                        }
                        Flickable {
                            visible: row.grouped
                            width: parent.width - 6; height: 29
                            contentWidth: gameTabs.width; contentHeight: height
                            boundsBehavior: Flickable.StopAtBounds
                            clip: true
                            onContentWidthChanged: contentX = 0
                            Row {
                                id: gameTabs
                                spacing: 5
                                Repeater {
                                    model: row.record.games || []
                                    delegate: AbstractButton {
                                        id: game
                                        required property int modelData
                                        readonly property bool chosen: row.record.game === modelData
                                        objectName: "replayGame-" + modelData
                                        width: modelData < 10 ? 32 : 49; height: 29
                                        hoverEnabled: true
                                        Accessible.name: "切换到第 " + modelData + " 局"
                                        Accessible.checked: chosen
                                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                                        onClicked: library.catalog.selectGame(row.index, modelData)
                                        contentItem: Line {
                                            text: "G" + game.modelData
                                            horizontalAlignment: Text.AlignHCenter
                                            verticalAlignment: Text.AlignVCenter
                                            font.pixelSize: 16; font.bold: game.chosen
                                            color: game.chosen ? library.accent : game.hovered ? Theme.text : Theme.secondary
                                        }
                                        background: Item {
                                            Rectangle {
                                                anchors.bottom: parent.bottom; anchors.horizontalCenter: parent.horizontalCenter
                                                width: 22; height: 2; color: library.accent; visible: game.chosen
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        Line {
                            visible: !parent.automaticName && !row.record.problem
                            text: row.record.name; width: parent.width - 14
                            font.pixelSize: 14; font.weight: Font.DemiBold; color: library.accent
                            elide: Text.ElideMiddle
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
                        Player { info: row.record.first || ({"opening":[]}); ink: Theme.own; rowIndex: row.index; seat: 0 }
                        Line {
                            width: 48; height: 82; text: "VS"; color: Theme.muted
                            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                            font.pixelSize: 14; font.italic: true; font.bold: true
                        }
                        Player { info: row.record.second || ({"opening":[]}); ink: Theme.gold; rowIndex: row.index; seat: 1 }
                    }
                    Column {
                        x: library.timeWidth + 30
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !!row.record.problem
                        spacing: 4
                        Line { text: row.record.name; width: row.width - library.timeWidth - 160; font.pixelSize: 16; color: Theme.text }
                        Line { text: "无法预览  ·  " + (row.record.problem || ""); color: Theme.muted }
                    }
                    HomeIcon {
                        anchors.right: actions.left; anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        glyph: 5; width: 31; ink: row.hovered ? Theme.text : library.accent
                    }
                    HoverHandler { id: rowHover }
                    Column {
                        id: actions
                        readonly property bool revealed: rowHover.hovered || row.hovered || row.activeFocus
                        opacity: revealed ? 1 : 0
                        enabled: revealed
                        Behavior on opacity { NumberAnimation { duration: 90 } }
                        anchors.right: parent.right; anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        RowAction {
                            objectName: "replayRename"
                            text: "重命名"; symbol: "edit"
                            onClicked: edit.show(row.record)
                        }
                        RowAction {
                            objectName: "replayDelete"
                            text: "删除"; symbol: "delete"; dangerous: true
                            onClicked: library.deleteError = library.catalog.deleteReplay(row.record.file)
                        }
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
                    anchors.horizontalCenter: parent.horizontalCenter
                    color: Theme.secondary; font.pixelSize: 16
                    text: library.catalog.busy ? "正在读取录像…" : search.text.trim() || library.sourceFilter ? "没有匹配的录像"
                        : "暂无录像"
                }
                IconAction {
                    objectName: "replayShowAll"
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: !library.catalog.busy && (!!search.text.trim() || !!library.sourceFilter) && library.catalog.scanned > 0
                    text: "显示全部录像"; symbol: "reset"; caption: true
                    onClicked: { library.sourceFilter=""; search.clear(); library.filterRows(); search.forceActiveFocus() }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 12
            Label {
                text: search.text.trim() || library.sourceFilter ? library.catalog.matched + " / " + library.catalog.scanned + " 份录像" : library.catalog.scanned + " 份录像"
                color: library.accent; font.bold: true; font.pixelSize: 14
            }
            Label {
                text: library.loading ? "正在还原录像…" : library.deleteError || library.exporter?.error || ""
                visible: text.length > 0
                color: library.loading ? Theme.muted : Theme.error
            }
            Item { Layout.fillWidth: true }
            IconAction {
                visible: !!library.exporter && (!!library.exporter.busy || !!String(library.exporter.folder))
                symbol: library.exporter?.busy ? "close" : "folder"
                caption: true
                text: library.exporter?.busy ? "取消导出 " + library.exporter.progress + "%" : "视频目录"
                onClicked: library.exporter.busy ? library.exporter.cancel() : Qt.openUrlExternally(library.exporter.folder)
            }
            UiButton {
                text: "取消加载"; visible: library.loading
                onClicked: {
                    library.loading = false
                    client.engine.cancel()
                }
            }
        }
    }
}
