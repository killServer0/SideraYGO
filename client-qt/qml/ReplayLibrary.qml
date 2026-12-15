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
    readonly property int playerWidth: Math.floor((list.width - timeWidth - 204) / 2)
    readonly property int handWidth: Math.floor(playerWidth * 0.54)
    property bool deleted: false
    property bool loading: false
    property string playbackName: ""
    function showFiles(inTrash) {
        deleted = inTrash
        search.clear()
        client.refreshReplays(inTrash)
        list.positionViewAtBeginning()
    }
    onAboutToShow: showFiles(false)
    onAboutToHide: {
        if (loading) {
            loading = false
            client.engine.cancel()
        }
        failure.close()
        edit.close()
    }
    onClosed: {
        catalog.clear()
    }
    Connections {
        target: client.session
        function onReplaySaved(file) {
            if (library.visible && !library.deleted) client.refreshReplays(false)
        }
    }
    function tip(value) {
        return "<span>" + value.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/\n/g, "<br>") + "</span>"
    }
    function play(file) {
        if (loading) return
        if (client.session.practiceMode) client.engine.stopPractice()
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
                    radius: 12; color: "#24ffae84"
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
                background: Rectangle { color: Theme.input; radius: 8; border.color: Theme.borderSoft }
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
                UiButton {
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
        nameFilters: ["YGOPro 录像 (*.yrp)"]
        onAccepted: library.play(selectedFile)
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
        property string action: ""
        readonly property bool renaming: action === "rename"
        readonly property bool removing: action === "delete"
        title: renaming ? "重命名录像" : removing ? "删除录像？" : "还原录像？"

        function show(record, operation) {
            targetRecord = record
            action = operation
            errorLabel.text = ""
            titleInput.text = record.name.slice(record.name.lastIndexOf("/") + 1)
            open()
        }
        onOpened: {
            if (renaming) {
                titleInput.forceActiveFocus()
                titleInput.selectAll()
            } else cancel.forceActiveFocus()
        }
        function applyChange() {
            if (!opened || !confirm.enabled) return
            const problem = renaming ? library.catalog.renameReplay(targetRecord.file, titleInput.text)
                                     : library.catalog.moveReplay(targetRecord.file, removing)
            if (problem) {
                errorLabel.text = problem
                if (renaming) titleInput.forceActiveFocus()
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
                    text: (edit.targetRecord.name || "") + ".yrp"
                    font.pixelSize: 16; font.bold: true; color: Theme.text
                    elide: Text.ElideMiddle
                }
                Line {
                    Layout.fillWidth: true
                    text: (edit.targetRecord.started || edit.targetRecord.modified || "")
                        + (edit.targetRecord.first ? "    " + edit.targetRecord.first.name + "  VS  " + edit.targetRecord.second.name : "")
                }
            }
            TextField {
                id: titleInput
                objectName: "replayNameInput"
                visible: edit.renaming
                Layout.fillWidth: true
                Layout.preferredHeight: 40
                font.pixelSize: 15
                placeholderText: "输入录像名或备注"
                selectByMouse: true
                onTextEdited: errorLabel.text = ""
                onAccepted: edit.applyChange()
            }
            Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                color: Theme.secondary
                text: edit.renaming ? "用录像名作备注，保存后可搜索。无需填写 .yrp 后缀。"
                    : edit.removing ? "这份录像会移到「已删除」，之后可以还原。"
                    : "录像会还原到原目录。如果已有同名录像，将自动加上序号。"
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
                    id: cancel
                    objectName: "replayEditCancel"
                    text: "取消"; onClicked: edit.close()
                }
                UiButton {
                    id: confirm
                    objectName: "replayEditConfirm"
                    text: edit.renaming ? "保存" : edit.removing ? "删除" : "还原"
                    enabled: !edit.renaming || !!titleInput.text.trim()
                    primary: !edit.removing
                    dangerous: edit.removing
                    onClicked: edit.applyChange()
                }
            }
        }
    }

    component RowAction: UiButton {
        id: control
        width: 60; height: 30
        leftPadding: 2; rightPadding: 2
        font.pixelSize: 13
        background: Rectangle {
            radius: 7
            color: !control.hovered && !control.visualFocus ? "transparent"
                : control.dangerous ? Theme.danger : Theme.button
        }
        contentItem: Text {
            text: control.text
            font: control.font
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            color: control.hovered ? Theme.text : control.dangerous ? Theme.error : Theme.secondary
        }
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
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            enabled: !library.loading
            ControlIcon { kind: "film"; width: 29; height: 29; ink: library.accent }
            Label { text: library.deleted ? "已删除" : library.title; color: Theme.text; font.pixelSize: 22; font.bold: true }
            TextField {
                id: search
                objectName: "replayFilter"
                Layout.leftMargin: 18
                Layout.fillWidth: true
                Layout.preferredHeight: 39
                leftPadding: 40; rightPadding: 36
                font.pixelSize: 14
                placeholderText: "搜索玩家、系列、卡名、日期或录像备注"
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
                onAccepted: if (!library.deleted && !library.catalog.busy && list.count === 1) library.play(list.model.get(0).file)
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
                        text: modelData + "  /  卡组"
                        font.bold: true
                        color: index ? Theme.gold : Theme.own
                    }
                    Line { width: library.handWidth + 48; text: "起手"; color: Theme.muted }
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
                Accessible.name: (library.deleted ? "还原 " : "播放 ") + record.name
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
                        Line { text: row.record.name; width: row.width - library.timeWidth - 160; font.pixelSize: 16; color: Theme.text }
                        Line { text: "无法预览  ·  " + (row.record.problem || ""); color: Theme.muted }
                    }
                    HomeIcon {
                        visible: !library.deleted
                        anchors.right: actions.left; anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        glyph: 5; width: 31; ink: row.hovered ? Theme.text : library.accent
                    }
                    Column {
                        id: actions
                        anchors.right: parent.right; anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        RowAction {
                            objectName: "replayRename"
                            visible: !library.deleted
                            text: "重命名"
                            onClicked: edit.show(row.record, "rename")
                        }
                        RowAction {
                            objectName: "replayDelete"
                            visible: !library.deleted
                            text: "删除"; dangerous: true
                            onClicked: edit.show(row.record, "delete")
                        }
                        UiButton {
                            objectName: "replayRestore"
                            visible: library.deleted
                            text: "还原"
                            onClicked: edit.show(row.record, "restore")
                        }
                    }
                }
                onClicked: library.deleted ? edit.show(record, "restore") : library.play(record.file)
            }
            Column {
                anchors.centerIn: parent
                visible: !list.count
                spacing: 12
                ControlIcon { anchors.horizontalCenter: parent.horizontalCenter; kind: "film"; width: 48; height: 48; ink: Theme.muted }
                Label {
                    color: Theme.secondary; font.pixelSize: 16
                    text: library.catalog.busy ? "正在读取录像…" : search.text.trim() ? "没有匹配的录像"
                        : library.deleted ? "没有已删除的录像" : "保存或成功打开的录像会显示在这里"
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
                text: library.loading ? "正在还原录像…" : library.catalog.busy ? "正在读取…" : "最近修改优先"
                color: Theme.muted
            }
            Item { Layout.fillWidth: true }
            UiButton {
                objectName: "replayTrashToggle"
                enabled: !library.loading
                text: library.deleted ? "返回录像库" : "已删除"
                primary: library.deleted
                onClicked: library.showFiles(!library.deleted)
            }
            UiButton { visible: !library.deleted; text: "打开录像目录"; onClicked: Qt.openUrlExternally(client.replayDirectory) }
            UiButton {
                text: library.loading ? "取消加载" : "关闭"
                onClicked: {
                    if (!library.loading) { library.close(); return }
                    library.loading = false
                    client.engine.cancel()
                }
            }
        }
    }
}
