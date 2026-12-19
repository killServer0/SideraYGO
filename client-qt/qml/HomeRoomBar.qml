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
    readonly property color warm: "#ffda95"
    implicitHeight: 80
    radius: 16
    border.color: "#88d8c3ac"
    gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0; color: "#f9483655" }
        GradientStop { position: 0.24; color: "#f518203f" }
        GradientStop { position: 0.67; color: "#f6151d38" }
        GradientStop { position: 1; color: "#f2252948" }
    }
    FontLoader { id: digits; source: "art/Oxanium.ttf" }
    component Shine: Rectangle {
        id: shine
        required property color ink
        height: 1
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 0.5; color: shine.ink }
            GradientStop { position: 1; color: "transparent" }
        }
    }
    Shine { x: 12; width: 265; ink: room.warm }
    HomeIcon {
        x: 17; width: 36; anchors.verticalCenter: parent.verticalCenter
        glyph: 2; ink: room.warm
    }
    Column {
        id: details
        x: 64; anchors.verticalCenter: parent.verticalCenter; spacing: 4
        Row {
            spacing: 10
            Text {
                text: "联机房间"; color: "#ffe2b0"
                font.pixelSize: 19; font.letterSpacing: 1.5; font.bold: true
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: room.session.observer
                text: room.session.host ? "房主 · 观战中" : "观战中"
                font.pixelSize: 12; color: room.warm
            }
        }
        Text {
            text: (room.session.info.match ? "三局两胜" : "单局") + "  ·  "
                  + (room.session.info.timeLimit ? room.session.info.timeLimit + " 秒" : "不限时")
                  + "  ·  观战 " + room.session.info.watchers
            font.pixelSize: 12; color: "#d5d8f0"
        }
    }
    component Seat: Rectangle {
        id: seat
        required property var player
        readonly property bool empty: !player.name
        readonly property bool second: player.seat === 1
        // 按座号镜像排版，按实际归属配色。观战时以一号席为蓝方。
        readonly property bool blue: room.session.observer ? !second : player.self
        readonly property color ink: empty ? "#c5cced" : blue ? "#8fe9ff" : "#ffabc5"
        Layout.fillWidth: true; Layout.preferredWidth: 1; Layout.preferredHeight: 60
        radius: 12; border.color: Qt.alpha(ink, empty ? 0.32 : 0.6)
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop {
                position: 0
                color: seat.empty ? "#ce232840" : seat.blue ? "#fb163756" : "#fa713456"
            }
            GradientStop {
                position: 1
                color: seat.empty ? "#dc202539" : seat.blue ? "#fb216690" : "#f7472444"
            }
        }
        Shine { x: 6; width: parent.width - 12; ink: seat.ink }
        Rectangle {
            id: token
            width: 36; height: width; radius: width / 2
            x: seat.second ? seat.width - width - 13 : 13
            anchors.verticalCenter: parent.verticalCenter
            color: Qt.alpha(seat.ink, 0.10); border.color: Qt.alpha(seat.ink, 0.58)
            Text {
                anchors.centerIn: parent
                text: "0" + (seat.player.seat + 1)
                font.family: digits.name; font.pixelSize: 16; font.bold: true; color: seat.ink
            }
        }
        Column {
            id: seatInfo
            width: seat.width - token.width - 32
            x: seat.second ? 10 : token.x + token.width + 9
            anchors.verticalCenter: parent.verticalCenter; spacing: 2
            Row {
                x: seat.second ? seatInfo.width - width : 0
                layoutDirection: seat.second ? Qt.RightToLeft : Qt.LeftToRight
                spacing: 6
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, Math.max(0, seatInfo.width - (hostTag.visible ? hostTag.width + 6
                            : removePlayer.visible ? removePlayer.width + 6 : 0)))
                    text: seat.player.name || "等待加入"
                    textFormat: Text.PlainText; elide: Text.ElideRight
                    color: seat.empty ? "#ced7ee" : "white"
                    font.pixelSize: seat.empty ? 16 : 18; font.weight: Font.DemiBold
                    fontSizeMode: Text.HorizontalFit; minimumPixelSize: 14
                    HoverHandler { id: nameHover }
                    ToolTip.visible: truncated && nameHover.hovered
                    ToolTip.text: text
                }
                Text {
                    id: hostTag
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !seat.empty && room.session.host && seat.player.self
                    text: "房主"; font.pixelSize: 11; color: room.warm
                }
                IconAction {
                    id: removePlayer
                    anchors.verticalCenter: parent.verticalCenter
                    symbol: "remove-player"; iconSize: 15; dangerous: true
                    implicitWidth: 22; implicitHeight: 22; idleInk: "#d5c6df"
                    visible: !seat.empty && room.session.host && !seat.player.self
                    text: "移出"
                    onClicked: {
                        kickConfirm.seat = seat.player.seat
                        kickConfirm.playerName = seat.player.name
                        kickConfirm.open()
                    }
                }
            }
            Row {
                x: seat.second ? seatInfo.width - width : 0
                visible: !seat.empty; spacing: 5
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 6; height: width; radius: 3
                    color: seat.player.ready ? "#80ffd3" : "#b5bfd9"
                }
                Text {
                    text: (seat.player.self ? "我 · " : "") + (seat.player.ready ? "已准备" : "未准备")
                    color: seat.player.ready ? "#a2ffe2" : "#e4e7f9"; font.pixelSize: 12
                }
            }
        }
    }
    Item {
        anchors.verticalCenter: parent.verticalCenter
        x: Math.max(228, details.x + details.width + 10)
        width: actions.x - x - 12; height: 60
        RowLayout {
            anchors.fill: parent; spacing: 32
            Seat { player: room.seats[0] }
            Seat { player: room.seats[1] }
        }
        Rectangle {
            anchors.centerIn: parent; width: 42; height: 42; radius: 21
            color: "#101830"; border.color: "#757a809b"
            Text {
                anchors.centerIn: parent; text: "VS"; font.family: digits.name
                font.pixelSize: 18; font.bold: true; color: room.warm
            }
        }
    }
    component RoomButton: UiButton {
        id: action
        implicitWidth: 112; implicitHeight: 44; font.pixelSize: 16; font.bold: true
        background: Rectangle {
            radius: 10
            border.color: !action.enabled ? "#2b9aaad6" : action.primary ? "#fff0c8" : "#71b6c4dc"
            gradient: Gradient {
                GradientStop { position: 0; color: !action.enabled ? "#40101934" : action.primary ? "#ffe4ae" : "#353e5b" }
                GradientStop { position: 1; color: !action.enabled ? "#40101934" : action.primary ? "#ffc071" : "#28334c" }
            }
            Rectangle {
                anchors.fill: parent; radius: parent.radius
                color: action.down ? "#30000000" : action.hovered ? "#20ffffff" : "transparent"
            }
        }
        contentItem: Text {
            text: action.text; font: action.font
            color: !action.enabled ? "#8994af" : action.primary ? "#342036" : "#eef2ff"
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
        }
    }
    Row {
        id: actions
        anchors.right: parent.right; anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter; spacing: 10
        RoomButton {
            objectName: "roomReady"
            visible: !room.session.observer
            enabled: !room.session.readyPending
            primary: !room.session.ready
            text: room.session.readyPending ? "确认中…" : room.session.ready ? "取消准备" : "准备"
            onClicked: {
                if (room.session.ready) room.session.setReady(false)
                else if (room.session.submitDeckData(client.deckEditor.data)) room.session.setReady(true)
            }
        }
        RoomButton {
            objectName: "roomStart"; text: "开始对战"; primary: true
            visible: room.session.host && !room.session.observer
            enabled: visible && room.canStart && !room.session.readyPending
            onClicked: room.session.startDuel()
        }
        IconAction {
            symbol: room.session.observer ? "swap" : "view"; caption: true
            objectName: "roomRole"
            text: !room.session.observer ? "转为观战" : room.full ? "座位已满" : "成为决斗者"
            primary: room.session.observer; implicitHeight: 44; font.pixelSize: 14
            enabled: !room.session.readyPending && !(room.session.observer && room.full)
            onClicked: room.session.setObserver(!room.session.observer)
        }
        IconAction {
            symbol: "exit-practice"
            objectName: "roomLeave"; caption: true; text: "离开"; hint: "离开房间"; implicitHeight: 44; font.pixelSize: 14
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
            anchors.fill: parent; spacing: 16
            Label {
                text: kickConfirm.playerName; textFormat: Text.PlainText; elide: Text.ElideRight
                Layout.fillWidth: true; color: Theme.secondary; font.pixelSize: 15
            }
            ConfirmationActions {
                cancelText: "取消"
                confirmText: "移出房间"; confirmIcon: "remove-player"
                onCanceled: kickConfirm.close()
                onConfirmed: { room.session.kickPlayer(kickConfirm.seat); kickConfirm.close() }
            }
        }
    }
    onVisibleChanged: if (!visible) kickConfirm.close()
    onSeatsChanged: if (kickConfirm.visible && seats[kickConfirm.seat]?.name !== kickConfirm.playerName) kickConfirm.close()
}
