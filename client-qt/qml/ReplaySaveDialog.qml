import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

AnimatedDialog {
    id: dialog
    objectName: "saveReplayDialog"
    title: practice ? "保存练习录像" : "保存录像"
    inlineHeading: true
    width: Math.min(490, parent.width - 32)
    padding: 20
    topPadding: 10
    z: 3100
    modal: true
    focus: true
    closePolicy: Popup.CloseOnEscape
    rightClickEnabled: true
    onRightClicked: close()

    readonly property color accent: Theme.accent(Window.window)
    property bool practice: false
    property var games: []
    property var selectedId: 0
    property var drafts: ({})
    property string problem: ""
    property string savedName: ""

    function selectGame(id) {
        drafts[selectedId] = note.text
        selectedId = id
        note.text = drafts[id] || ""
        problem = ""
        if (opened) note.forceActiveFocus()
    }
    function show(isPractice) {
        saved.close()
        practice = isPractice
        games = practice ? [] : client.session.replays.slice().reverse()
        const first = games.find(game => !game.saved) || games[0]
        if (!practice && !first) return
        drafts = ({})
        selectedId = practice ? 0 : first.id
        note.clear()
        problem = ""
        savedName = ""
        open()
    }
    Connections {
        target: client.session
        enabled: dialog.opened && !dialog.practice
        function onChanged() {
            // 新录像到达时保留当前所选局和备注，不因插入行而切换对象。
            const entries = client.session.replays
            if (entries.length && entries[entries.length - 1].id !== dialog.games[0]?.id)
                dialog.games = entries.slice().reverse()
        }
    }
    onOpened: {
        if (!practice) choices.positionViewAtIndex(games.findIndex(game => game.id === selectedId), ListView.Contain)
        note.forceActiveFocus()
    }
    function save() {
        if (!opened || !saveButton.enabled) return
        const result = client.saveLocalReplay(selectedId, note.text)
        if (result.error) {
            problem = result.error
            note.forceActiveFocus()
            return
        }
        savedName = result.name
        if (!practice) {
            games = client.session.replays.slice().reverse()
            const next = games.findIndex(game => !game.saved)
            if (next >= 0) {
                selectGame(games[next].id)
                choices.positionViewAtIndex(next, ListView.Contain)
                return
            }
        }
        close()
        saved.open()
        dismiss.restart()
    }

    ColumnLayout {
        width: parent.width
        spacing: 14
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            ControlIcon { kind: "film"; ink: dialog.accent; width: 26; height: 26 }
            Label { text: dialog.title; color: Theme.text; font.pixelSize: 19; font.bold: true }
            Item { Layout.fillWidth: true }
            Label { text: "保存到录像库"; color: dialog.accent; font.pixelSize: 13 }
        }
        Label {
            visible: dialog.practice || dialog.games.length === 1
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: dialog.practice ? client.deckEditor.title : (dialog.games[0]?.title || "")
            textFormat: Text.PlainText
            elide: Text.ElideRight; color: Theme.secondary; font.pixelSize: 14
        }
        ListView {
            id: choices
            objectName: "replaySaveChoices"
            visible: dialog.games.length > 1
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(3, count) * 46 - 4
            clip: true
            spacing: 4
            model: dialog.games
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar {}
            delegate: ItemDelegate {
                id: row
                required property var modelData
                readonly property bool chosen: modelData.id === dialog.selectedId
                width: choices.width - (choices.count > 3 ? 12 : 0)
                height: 42
                leftPadding: 12; rightPadding: 12
                background: Rectangle {
                    radius: 8
                    color: row.chosen ? Theme.chatOwn : row.hovered ? Theme.buttonHover : Theme.input
                    border.color: row.chosen ? dialog.accent : Theme.borderSoft
                }
                contentItem: RowLayout {
                    spacing: 10
                    RadioIndicator {
                        selected: row.chosen
                        ink: dialog.accent
                    }
                    Label {
                        Layout.fillWidth: true; Layout.minimumWidth: 0
                        text: row.modelData.title; textFormat: Text.PlainText
                        color: Theme.text; elide: Text.ElideRight; font.pixelSize: 13
                    }
                    Label {
                        text: row.modelData.saved ? "已保存" : "待保存"
                        color: row.modelData.saved ? Theme.muted : Theme.gold
                    }
                }
                onClicked: dialog.selectGame(modelData.id)
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 7
            Label { text: "文件名或备注"; color: Theme.text; font.pixelSize: 14; font.bold: true }
            TextField {
                id: note
                objectName: "replaySaveName"
                Layout.fillWidth: true
                Layout.preferredHeight: 44
                leftPadding: 12; rightPadding: 12
                color: Theme.text; font.pixelSize: 16
                placeholderText: "留空按时间命名"
                selectByMouse: true
                background: Rectangle {
                    radius: 9; color: Theme.input
                    border.color: dialog.problem ? Theme.error : note.activeFocus ? dialog.accent : Theme.borderSoft
                }
                onTextEdited: dialog.problem = ""
                onAccepted: dialog.save()
            }
            Label {
                objectName: "replaySaveHint"
                Layout.fillWidth: true; Layout.minimumWidth: 0
                text: dialog.problem || (dialog.savedName ? "已保存「" + dialog.savedName + "」" : "自动添加 .yrp 后缀，同名录像会加上序号。")
                textFormat: Text.PlainText; elide: Text.ElideMiddle
                color: dialog.problem ? Theme.error : dialog.savedName ? Theme.increased : Theme.muted
            }
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Label {
                visible: !dialog.practice && dialog.games.length > 1
                text: client.session.unsavedReplayCount + " 份待保存"
                color: Theme.secondary
            }
            Item { Layout.fillWidth: true }
            UiButton { objectName: "cancelReplaySave"; text: "取消"; implicitWidth: 76; implicitHeight: 36; onClicked: dialog.close() }
            UiButton {
                id: saveButton
                objectName: "confirmReplaySave"
                text: "保存"; primary: true; implicitWidth: 92; implicitHeight: 36
                enabled: dialog.practice ? client.engine.canSavePractice : dialog.selectedId > 0
                onClicked: dialog.save()
            }
        }
    }

    component RadioIndicator: Rectangle {
        required property bool selected
        required property color ink
        implicitWidth: 14; implicitHeight: 14; radius: 7; color: "transparent"
        border.color: selected ? ink : Theme.muted
        Rectangle { anchors.centerIn: parent; width: 8; height: 8; radius: 4; visible: parent.selected; color: parent.ink }
    }

    Popup {
        id: saved
        objectName: "replaySavedNotice"
        parent: dialog.parent
        z: 3101
        x: (parent.width - width) / 2; y: 24
        width: Math.min(parent.width - 32, 460, receipt.implicitWidth + 36)
        padding: 12
        focus: false
        closePolicy: Popup.NoAutoClose
        background: Rectangle { radius: 12; color: Theme.panelRaised; border.color: Theme.border }
        contentItem: Label {
            id: receipt
            text: "已保存到录像库  ·  " + dialog.savedName
            color: Theme.own; textFormat: Text.PlainText; font.pixelSize: 14
            horizontalAlignment: Text.AlignHCenter; elide: Text.ElideMiddle
        }
        Timer { id: dismiss; interval: 1600; onTriggered: saved.close() }
    }
}
