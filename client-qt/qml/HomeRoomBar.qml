import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

Rectangle {
    id: room
    objectName: "roomLobbyControls"
    required property var session
    readonly property var seats: session.players
    readonly property bool canStart: session.host && seats.length === 2 && seats.every(p => p.name && p.ready)
    readonly property bool full: seats.every(p => p.name)
    readonly property color accent: Theme.accent(Window.window)
    implicitHeight: 74
    radius: 16
    border.color: Qt.alpha(accent, 0.42)
    gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0; color: "#fa203858" }
        GradientStop { position: 0.38; color: "#fc101e36" }
        GradientStop { position: 1; color: "#fa192b49" }
    }
    FontLoader { id: digits; source: "art/Oxanium.ttf" }
    component Divider: Rectangle {
        implicitWidth: 1; implicitHeight: 38; color: "#476f98c7"
    }
    component Seat: RowLayout {
        id: seat
        required property var player
        readonly property color ink: !player.name ? Theme.muted : player.self ? room.accent : "#c6bbff"
        Layout.fillWidth: true
        Layout.preferredWidth: 180
        spacing: 10
        Rectangle {
            width: 36; height: 36; radius: 18
            color: Qt.alpha(seat.ink, 0.08); border.color: Qt.alpha(seat.ink, 0.48)
            Text {
                anchors.centerIn: parent
                text: "0" + (seat.player.seat + 1)
                font.family: digits.name; font.pixelSize: 16; font.bold: true; color: seat.ink
            }
        }
        ColumnLayout {
            Layout.fillWidth: true; spacing: 3
            Label {
                Layout.fillWidth: true; Layout.minimumWidth: 0
                text: seat.player.name || "等待加入"
                textFormat: Text.PlainText; elide: Text.ElideRight
                color: seat.player.name ? Theme.text : Theme.muted
                font.pixelSize: 16; font.weight: Font.DemiBold
                HoverHandler { id: nameHover }
                ToolTip.visible: truncated && nameHover.hovered
                ToolTip.text: text
            }
            Row {
                visible: !!seat.player.name
                spacing: 6
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 6; height: width; radius: 3
                    color: seat.player.ready ? Theme.selected : Theme.muted
                }
                Text {
                    text: (seat.player.self ? "我  ·  " : "") + (seat.player.ready ? "已准备" : "未准备")
                    color: seat.player.ready ? Theme.selected : Theme.secondary
                    font.pixelSize: 12
                }
                IconAction {
                    symbol: "remove-player"; iconSize: 16; dangerous: true; implicitWidth: 24
                    visible: room.session.host && !seat.player.self
                    text: "移出"; font.pixelSize: 12
                    implicitHeight: 18; leftPadding: 5; rightPadding: 5; verticalPadding: 0
                    onClicked: {
                        kickConfirm.seat = seat.player.seat
                        kickConfirm.playerName = seat.player.name
                        kickConfirm.open()
                    }
                }
            }
        }
    }
    RowLayout {
        anchors.fill: parent; anchors.leftMargin: 18; anchors.rightMargin: 14
        spacing: 14
        HomeIcon { glyph: 2; width: 32; ink: room.accent }
        Column {
            spacing: 3
            Text {
                text: (room.session.info.match ? "比赛" : "单局")
                      + (room.session.host ? "  ·  房主" : room.session.observer ? "  ·  观战中" : "")
                font.pixelSize: 15; font.bold: true; color: room.accent
            }
            Text {
                text: (room.session.info.timeLimit ? room.session.info.timeLimit + " 秒" : "不限时")
                      + "  ·  观战 " + room.session.info.watchers
                font.pixelSize: 12; color: Theme.secondary
            }
        }
        Divider {}
        Seat { player: room.seats[0] }
        Text { text: "VS"; font.family: digits.name; font.pixelSize: 17; font.bold: true; color: Theme.gold }
        Seat { player: room.seats[1] }
        Divider {}
        UiButton {
            objectName: "roomReady"
            visible: !room.session.observer
            enabled: !room.session.readyPending
            primary: !room.session.ready
            text: room.session.readyPending ? "确认中…" : room.session.ready ? "取消准备" : "准备"
            implicitWidth: 106; implicitHeight: 42; font.pixelSize: 16; font.bold: true
            onClicked: {
                if (room.session.ready) room.session.setReady(false)
                else if (room.session.submitDeckData(client.deckEditor.data)) room.session.setReady(true)
            }
        }
        // 房主确认准备后不能让开始按钮移动到刚才的点击位置。
        Item {
            visible: room.session.host && !room.session.observer
            implicitWidth: start.implicitWidth; implicitHeight: 42
            UiButton {
                id: start
                anchors.fill: parent
                objectName: "roomStart"; text: "开始对战"; primary: true
                visible: room.canStart; enabled: visible && !room.session.readyPending
                font.pixelSize: 15; font.bold: true
                onClicked: room.session.startDuel()
            }
        }
        IconAction {
            symbol: room.session.observer ? "swap" : "view"; caption: true
            objectName: "roomRole"
            text: !room.session.observer ? "转为观战" : room.full ? "座位已满" : "成为决斗者"
            primary: room.session.observer; implicitHeight: 42; font.pixelSize: 14
            enabled: !room.session.readyPending && !(room.session.observer && room.full)
            onClicked: room.session.setObserver(!room.session.observer)
        }
        IconAction {
            symbol: "exit-practice"
            objectName: "roomLeave"; caption: true; text: "离开"; hint: "离开房间"; implicitHeight: 42; font.pixelSize: 14
            onClicked: room.session.leave()
        }
    }
    Label {
        objectName: "roomError"
        anchors.bottom: parent.top; anchors.bottomMargin: 6; anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(implicitWidth, room.width)
        visible: !!text; text: room.session.inLobby ? room.session.error : ""; textFormat: Text.PlainText
        padding: 7; wrapMode: Text.Wrap; color: Theme.error
        background: Rectangle { radius: 8; color: Theme.input }
    }
    AnimatedDialog {
        id: kickConfirm
        property int seat: -1
        property string playerName
        parent: Overlay.overlay
        width: 320; modal: true; title: "移出这位玩家？"
        ColumnLayout {
            anchors.fill: parent
            Label { text: kickConfirm.playerName; textFormat: Text.PlainText; elide: Text.ElideRight; Layout.fillWidth: true }
            RowLayout {
                UiButton { text: "取消"; onClicked: kickConfirm.close() }
                UiButton {
                    text: "移出房间"; dangerous: true
                    onClicked: { room.session.kickPlayer(kickConfirm.seat); kickConfirm.close() }
                }
            }
        }
    }
    onVisibleChanged: if (!visible) kickConfirm.close()
    onSeatsChanged: if (kickConfirm.visible && seats[kickConfirm.seat]?.name !== kickConfirm.playerName) kickConfirm.close()
}
