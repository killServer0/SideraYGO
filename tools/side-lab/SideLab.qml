import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import "../../client-qt/qml" as App
import "../../client-qt/qml/Theme.js" as Theme

App.Main {
    id: table
    title: "Sidera YGO  ·  换备测试    F2 场景控制"
    avatarLookupEnabled: false
    exitApproved: true
    contentItem.enabled: session.siding
    width: 1440
    height: 940
    onClosing: Qt.quit()

    Shortcut {
        sequence: "F2"
        context: Qt.ApplicationShortcut
        onActivated: {
            if (panel.active) panel.hide()
            else {
                panel.showNormal()
                panel.raise()
                panel.requestActivate()
            }
        }
    }

    Window {
        id: panel
        objectName: "scenarioPanel"
        transientParent: null
        title: "换备场景  ·  F2"
        color: Theme.canvas
        readonly property int panelHeight: Math.ceil(layout.implicitHeight) + 40
        width: 332
        height: panelHeight
        minimumWidth: 332
        maximumWidth: 332
        minimumHeight: panelHeight
        maximumHeight: panelHeight
        onClosing: event => { event.accepted=false; hide() }

        property int count: 40
        property url deck
        property int opponent: 0
        property bool third: false
        readonly property bool waiting: table.session.sideSubmitted
        readonly property int round: (table.session.info.gameNumber || 1) + 1
        function switchScene(n, file, view, g3) {
            if (!lab.start(n,file,view,g3)) return
            count=n
            deck=file
            opponent=view
            third=g3
        }
        function reset() { switchScene(count,deck,opponent,third) }
        function preset(n,g3) { switchScene(n,"",opponent,g3) }
        function opponentView(index) { switchScene(count,deck,index,third) }
        function openDeck(url) { switchScene(count,url,opponent,false) }

        Connections {
            target: lab
            function onReplayReady() { panel.opponentView(panel.opponent===3 ? 3 : 2) }
        }
        FileDialog {
            id: chooseDeck
            title: "选择测试卡组"
            currentFolder: deckFolder
            nameFilters: ["卡组 (*.ydk)"]
            onAccepted: panel.openDeck(selectedFile)
        }
        FileDialog {
            id: chooseReplay
            title: "选择公开记录来源"
            currentFolder: replayFolder
            nameFilters: ["录像 (*.yrp)"]
            onAccepted: lab.loadReplay(selectedFile)
        }
        component Action: App.UiButton {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            font.family: table.font.family
            font.pixelSize: 14
            focusPolicy: Qt.ClickFocus
        }
        component Heading: Label {
            color: Theme.muted
            font.family: table.font.family
            font.pixelSize: 13
            Layout.fillWidth: true
            elide: Text.ElideMiddle
        }
        ColumnLayout {
            id: layout
            anchors { top: parent.top; left: parent.left; right: parent.right; margins: 20 }
            spacing: 10
            enabled: !lab.busy
            RowLayout {
                Heading {
                    font.pixelSize: 19
                    font.bold: true
                    color: Theme.text
                    text: lab.busy ? "准备中…" : panel.waiting ? "等待对手" : "G" + panel.round + " 换备"
                }
                App.UiButton {
                    text: "重置场景"
                    objectName: "resetScene"
                    onClicked: panel.reset()
                }
            }
            Heading { text: "我方卡组"; Layout.topMargin: 6 }
            RowLayout {
                Action {
                    text: "40 张"
                    objectName: "preset40"
                    checked: !panel.deck.toString() && !panel.third && panel.count===40
                    onClicked: panel.preset(40,false)
                }
                Action {
                    text: "60 张"
                    objectName: "preset60"
                    checked: !panel.deck.toString() && !panel.third && panel.count===60
                    onClicked: panel.preset(60,false)
                }
                Action {
                    text: "第三局"
                    objectName: "presetThird"
                    checked: panel.third
                    onClicked: panel.preset(40,true)
                }
            }
            Action {
                text: checked ? decodeURIComponent(panel.deck.toString().split("/").pop()) : "选择 YDK…"
                checked: panel.deck.toString()!==""
                onClicked: chooseDeck.open()
            }
            Heading { text: "对方公开卡片"; Layout.topMargin: 6 }
            RowLayout {
                Action { text: "常规"; checked: panel.opponent===0; onClicked: panel.opponentView(0) }
                Action { text: "大量"; objectName: "many"; checked: panel.opponent===1; onClicked: panel.opponentView(1) }
                Action { text: "无"; objectName: "none"; checked: panel.opponent===4; onClicked: panel.opponentView(4) }
            }
            Action {
                text: lab.replayName || "选择录像…"
                checked: panel.opponent===2 || panel.opponent===3
                onClicked: chooseReplay.open()
            }
            RowLayout {
                visible: lab.replayName!==""
                Action { text: "录像先攻方"; checked: panel.opponent===2; onClicked: panel.opponentView(2) }
                Action { text: "录像后攻方"; checked: panel.opponent===3; onClicked: panel.opponentView(3) }
            }
            Rectangle { color: Theme.border; Layout.fillWidth: true; implicitHeight: 1; Layout.topMargin: 6; Layout.bottomMargin: 6 }
            RowLayout {
                Action {
                    text: "退回换备"
                    objectName: "rejectSide"
                    enabled: panel.waiting
                    onClicked: lab.respond(false)
                }
                Action {
                    text: "进入 G3 换备"
                    objectName: "acceptSide"
                    primary: enabled
                    enabled: panel.waiting && panel.round===2
                    onClicked: lab.respond(true)
                }
            }
            Heading {
                visible: text!==""
                text: lab.error
                color: Theme.error
                wrapMode: Text.Wrap
                elide: Text.ElideNone
            }
        }
    }
    Component.onCompleted: {
        if (!labCheck) showMaximized()
        Qt.callLater(function() {
            panel.x=table.x+table.width-panel.width-18
            panel.y=table.y+54
            panel.show()
        })
        panel.reset()
    }
}
