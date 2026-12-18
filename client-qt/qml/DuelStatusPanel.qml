import "Theme.js" as Theme
import QtQuick
import QtQuick.Controls

Item {
    id: status
    property var info: ({})
    property bool live: false
    property bool homeProfile: false
    property real homeScale: 1
    property bool practiceMode: false
    readonly property string uiFontFamily: "Microsoft YaHei UI"
    property var account: null
    property bool accountLoggedIn: account?.loggedIn ?? false
    property string accountUsername: account?.username ?? ""
    signal accountClicked()
    property int ownHandCount: 0
    property int opponentHandCount: 0
    property bool avatarLookupEnabled: true
    readonly property bool match: live && !homeProfile && !practiceMode && info.match === true
    readonly property bool timed: live && !homeProfile && info.timeLimit > 0
    readonly property real designHeight: timed ? 230 : 183
    property real maximumHeight: Infinity
    readonly property real hudScale: Math.min(width / 280, maximumHeight / designHeight)
    implicitHeight: homeProfile ? (accountLoggedIn ? 68 : 48) * homeScale : designHeight * hudScale
    height: implicitHeight
    FontLoader { id: numberFont; source: "art/Oxanium.ttf" }
    readonly property bool lifeBusy: own.counting || other.counting
    function playLife(event) {
        if (live && !homeProfile)
            (event.player === 0 ? own : other).playLife(event)
    }
    function resetLife() {
        own.resetLife()
        other.resetLife()
    }

    // 共用一块玻璃底，比分、LP 和分隔线沿中轴排布。
    Rectangle {
        id: board
        objectName: "matchBoard"
        visible: !status.homeProfile
        anchors.fill: parent
        radius: 17 * status.hudScale
        readonly property color surface: Theme.surface(status.Window.window)
        readonly property bool glass: status.Window.window?.appearance?.glass ?? true
        readonly property color base: Qt.alpha(surface, glass ? 0.38 : 1)
        border.color: "#7288a7cb"
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Qt.tint(board.base, Qt.alpha(Theme.own, 0.18)) }
            GradientStop { position: 0.48; color: board.base }
            GradientStop { position: 0.52; color: board.base }
            GradientStop { position: 1; color: Qt.tint(board.base, Qt.alpha(Theme.opponent, 0.17)) }
        }
        Rectangle {
            anchors.fill: parent; anchors.margins: 1
            radius: parent.radius
            gradient: Gradient {
                GradientStop {position: 0; color: "#1cdef4ff"}
                GradientStop {position: 0.46; color: "transparent"}
                GradientStop {position: 1; color: "#78030b1d"}
            }
        }
        Text {
            objectName: "gameIndex"
            anchors.horizontalCenter: parent.horizontalCenter
            y: (status.match ? 11 : 27) * status.hudScale
            text: status.match ? "G" + (status.info.gameNumber || 1) : "VS"
            color: status.match ? Theme.gold : Theme.secondary
            font.family: numberFont.name; font.weight: Font.Bold
            font.pixelSize: (status.match ? 16 : 24) * status.hudScale
            font.italic: !status.match
        }
        Text {
            id: separator
            visible: status.match
            anchors.horizontalCenter: parent.horizontalCenter
            y: 29 * status.hudScale; height: 42 * status.hudScale
            text: ":"; color: Theme.secondary
            font.family: numberFont.name; font.pixelSize: 28 * status.hudScale
            verticalAlignment: Text.AlignVCenter
        }
        Rectangle {
            y: 83 * status.hudScale; height: 39 * status.hudScale
            anchors.horizontalCenter: parent.horizontalCenter
            width: 1; color: "#508faed2"
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 126 * status.hudScale; height: 39 * status.hudScale
            text: "LP"; color: Theme.secondary
            font.family: numberFont.name; font.weight: Font.DemiBold
            font.pixelSize: 14 * status.hudScale; verticalAlignment: Text.AlignVCenter
        }
    }
    component PlayerPanel: Item {
        id: player
        property int relativePlayer: 0
        readonly property bool opponent: relativePlayer === 1
        readonly property string playerName: status.homeProfile ? (status.accountLoggedIn ? status.accountUsername : "点击登录 MyCard")
            : status.practiceMode && !opponent ? (status.accountLoggedIn ? status.accountUsername : "Player")
            : (opponent ? status.info.opponentName : status.info.ownName) || (opponent ? "对方" : "我方")
        readonly property real life: status.homeProfile ? 8000 : Number((opponent ? status.info.opponentLP : status.info.ownLP) || 0)
        readonly property int handCount: opponent ? status.opponentHandCount : status.ownHandCount
        readonly property int wins: (opponent ? status.info.opponentWins : status.info.ownWins) || 0
        readonly property bool current: status.live && status.info.started === true && status.info.turn > 0 && status.info.turnPlayer === relativePlayer
        readonly property bool first: status.live && (status.info.started === true || status.info.finished === true) && status.info.firstPlayer === relativePlayer
        readonly property color accent: opponent ? Theme.opponent : Theme.own
        readonly property real unit: status.homeProfile ? status.homeScale : status.hudScale
        readonly property string accountName: status.homeProfile || status.practiceMode && !opponent ? (status.accountLoggedIn ? status.accountUsername : "") : (opponent ? status.info.opponentName : status.info.ownName) || ""
        readonly property bool avatarLookup: (status.homeProfile ? !opponent && status.accountLoggedIn : status.practiceMode ? !opponent && status.accountLoggedIn : status.live) && status.avatarLookupEnabled
        // 只由决斗事件触发。快进定位、切换视角和首次载入直接使用当前 LP。
        property real rollingLife: 0
        property int delta: 0
        readonly property bool counting: lifeAnimation.running
        readonly property real displayedLife: counting ? rollingLife : life
        // 变化量比血条多留 1.3 秒。独立计时，不延长 lifeBusy 或录像步骤。
        Timer { id: deltaTimer }
        function resetLife() { lifeAnimation.stop();deltaTimer.stop() }
        function playLife(event) {
            resetLife()
            delta = event.delta
            rollingLife = event.previousLP
            roll.to = event.nextLP
            hold.duration = delta ? Math.round(event.duration * 0.36) : 0
            roll.duration = event.duration - hold.duration
            if(delta) {
                // 默认快速动画只滚动 383 ms，阅读时间独立按录像倍速缩放。
                deltaTimer.interval=event.duration+Math.round(1300/(event.playbackRate || 1))
                deltaTimer.start()
            }
            lifeAnimation.start()
        }
        SequentialAnimation {
            id: lifeAnimation
            PauseAnimation { id: hold }
            NumberAnimation {
                id: roll
                target: player; property: "rollingLife"
                easing.type: Easing.InOutQuad
            }
        }
        objectName: "playerFrame-" + relativePlayer
        width: status.homeProfile ? (status.accountLoggedIn ? 232 : 184) * unit : status.width / 2
        height: status.height
        AccountRating {
            id: rating
            objectName: "playerRating-" + player.relativePlayer
            accountName: player.accountName
            lookupEnabled: player.avatarLookup
        }
        Connections {
            target: player.opponent ? null : status.account
            function onMatchFinished() {
                if(status.accountLoggedIn && rating.accountName === status.accountUsername)
                    rating.refreshAfterMatch()
            }
        }
        Rectangle {
            visible: status.homeProfile
            anchors.fill: parent; radius: 13 * player.unit
            color: playerHover.hovered ? Theme.buttonHover : "#b40f223e"
            border.color: "#465c98bf"
        }
        Item {
            id: portrait
            objectName: "playerPortrait-" + player.relativePlayer
            readonly property real imageRadius: status.homeProfile ? 0 : 12 * player.unit
            width: status.homeProfile ? (status.accountLoggedIn ? 48 : 36) * player.unit : 58 * player.unit
            height: width
            x: status.homeProfile ? 7 * player.unit : (parent.width-width)/2 + (player.opponent ? 5 : -5) * player.unit
            y: status.homeProfile ? (parent.height-height)/2 : 15 * player.unit
            Rectangle {
                visible: !status.homeProfile
                anchors.fill: parent; anchors.margins: -3 * player.unit
                radius: 15 * player.unit
                color: Qt.alpha(player.accent, player.current ? 0.22 : 0.06)
                border.width: player.current ? 2 * player.unit : 1
                border.color: Qt.alpha(player.accent, player.current ? 1 : 0.50)
            }
            AccountAvatar {
                objectName: "playerAvatar-" + player.relativePlayer
                anchors.fill: parent
                cornerRadius: portrait.imageRadius
                accountName: player.accountName
                lookupEnabled: player.avatarLookup
            }
            Rectangle {
                visible: !status.homeProfile && player.first
                width: 21 * player.unit; height: width; radius: width / 2
                x: player.opponent ? parent.width-width/2 : -width/2
                y: parent.height-height*0.80
                color: player.accent; border.color: Theme.canvas; border.width: player.unit
                Text {
                    objectName: "firstBadge-" + player.relativePlayer
                    anchors.centerIn: parent
                    text: "先"; color: Theme.primaryInk
                    font.family: status.uiFontFamily; font.pixelSize: 13 * player.unit; font.bold: true
                }
            }
        }
        Text {
            objectName: "playerWins-" + player.relativePlayer
            visible: status.match
            width: 29 * player.unit; height: separator.height; y: separator.y
            x: player.opponent ? 4 * player.unit : parent.width-width-4 * player.unit
            text: String(player.wins); color: player.accent
            font.family: numberFont.name; font.weight: Font.Bold; font.pixelSize: 35 * player.unit
            fontSizeMode: Text.Fit; minimumPixelSize: 1
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
        }
        Item {
            id: score
            objectName: "playerScore-" + player.relativePlayer
            visible: !status.homeProfile
            anchors.fill: parent
            readonly property real center: portrait.x + portrait.width/2
            Text {
                id: nameLabel
                objectName: "playerName-" + player.relativePlayer
                y: 79 * player.unit; height: 24 * player.unit
                width: parent.width - 20 * player.unit; x: score.center-width/2
                text: player.playerName; textFormat: Text.PlainText
                color: Theme.text; elide: Text.ElideRight
                font.family: status.uiFontFamily; font.pixelSize: 16 * player.unit; font.weight: Font.Bold
                horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            }
            Text {
                visible: player.current
                objectName: "turnMarker-" + player.relativePlayer
                x: player.opponent ? portrait.x+portrait.width+7*player.unit : portrait.x-width-7*player.unit
                y: portrait.y + (portrait.height-height)/2
                text: player.opponent ? "◀" : "▶"; color: player.accent
                font.pixelSize: 13 * player.unit
            }
            Row {
                id: stats
                y: 103 * player.unit; height: 21 * player.unit
                x: score.center - width/2; spacing: 8 * player.unit
                Text {
                    objectName: "playerRatingLabel-" + player.relativePlayer
                    visible: rating.available
                    height: parent.height; width: Math.min(implicitWidth, 70 * player.unit)
                    text: rating.available ? "D.P " + Math.round(rating.points) : ""
                    color: player.accent; font.family: numberFont.name; font.weight: Font.DemiBold
                    font.pixelSize: 14 * player.unit; fontSizeMode: Text.Fit; minimumPixelSize: 1
                    verticalAlignment: Text.AlignVCenter
                }
                Row {
                    objectName: "playerHandCount-" + player.relativePlayer
                    readonly property string value: String(player.handCount)
                    height: parent.height; spacing: 2 * player.unit
                    Item {
                        width: 17 * player.unit; height: parent.height
                        ControlIcon {
                            anchors.centerIn: parent
                            width: parent.width * 2; height: width; scale: 0.5
                            kind: "history-hand"; ink: Theme.secondary
                        }
                    }
                    Text {
                        height: parent.height; width: Math.min(implicitWidth, 22 * player.unit)
                        text: parent.value; color: Theme.text
                        font.family: numberFont.name; font.pixelSize: 15 * player.unit; font.weight: Font.DemiBold
                        fontSizeMode: Text.Fit; minimumPixelSize: 1
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }
            Item {
                objectName: "playerLifeArea-" + player.relativePlayer
                y: 126 * player.unit; height: 39 * player.unit
                width: parent.width - 32 * player.unit; x: score.center-width/2
                Text {
                    id: lifeValue
                    objectName: "playerLife-" + player.relativePlayer
                    width: parent.width - (change.visible ? change.width + 4 * player.unit : 0)
                    height: parent.height
                    text: status.live ? String(Math.round(player.displayedLife)) : "—"
                    color: Theme.number; font.family: numberFont.name; font.weight: Font.Bold
                    font.pixelSize: 34 * player.unit
                    fontSizeMode: Text.Fit; minimumPixelSize: 1
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                }
                Text {
                    id: change
                    objectName: "playerLifeDelta-" + player.relativePlayer
                    visible: deltaTimer.running && status.live
                    anchors.right: parent.right
                    width: Math.min(implicitWidth, parent.width * 0.42)
                    height: parent.height
                    text: (player.delta > 0 ? "+" : "−") + Math.abs(player.delta)
                    color: player.delta > 0 ? "#70ec91" : "#ff747e"
                    font.family: numberFont.name; font.weight: Font.Bold; font.pixelSize: 17 * player.unit
                    fontSizeMode: Text.Fit; minimumPixelSize: 1
                    verticalAlignment: Text.AlignVCenter
                }
            }
            Rectangle {
                id: lifeTrack
                x: player.opponent ? 4 * player.unit : 12 * player.unit
                y: 165 * player.unit; width: parent.width - 16 * player.unit
                height: 5 * player.unit; color: Qt.alpha(player.accent, 0.16); radius: height/2
                Rectangle {
                    objectName: "playerLifeBar-" + player.relativePlayer
                    x: player.opponent ? 0 : parent.width-width
                    width: parent.width * Math.max(0, Math.min(1, player.displayedLife / 8000))
                    height: parent.height; color: player.accent; radius: parent.radius
                }
            }
            DuelClock {
                id: timeMetric
                objectName: "playerTime-" + player.relativePlayer
                info: status.info; side: player.relativePlayer
                timed: status.timed
                x: lifeTrack.x; width: lifeTrack.width; height: 33 * player.unit; y: 180 * player.unit
            }
            Rectangle {
                visible: status.timed
                x: lifeTrack.x; y: 216 * player.unit
                width: lifeTrack.width; height: 3 * player.unit
                color: Qt.alpha(timeMetric.ink, 0.18); radius: height/2
                Rectangle {
                    objectName: "playerTimeBar-" + player.relativePlayer
                    x: player.opponent ? 0 : parent.width-width
                    width: status.timed ? parent.width * Math.min(1, timeMetric.seconds / status.info.timeLimit) : 0
                    height: parent.height; color: timeMetric.ink; radius: parent.radius
                }
            }
        }
        Column {
            visible: status.homeProfile
            anchors.left: portrait.right; anchors.leftMargin: 10 * player.unit
            anchors.right: parent.right; anchors.rightMargin: 8 * player.unit
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3 * player.unit
            Text {
                objectName: "homeAccountName"
                width: parent.width; elide: Text.ElideRight
                text: player.playerName; textFormat: Text.PlainText
                font.family: status.uiFontFamily; font.bold: true
                font.pixelSize: (status.accountLoggedIn ? 15 : 14) * player.unit
                color: Theme.text
            }
            Row {
                id: profileMetrics
                visible: status.accountLoggedIn
                width: parent.width
                spacing: 4 * player.unit
                Repeater {
                    model: ["D.P " + (rating.available ? Math.round(rating.points) : "—"),
                            "排名 " + (rating.rank > 0 ? rating.rank : "—"),
                            "胜率 " + (rating.winRate >= 0 ? rating.winRate.toFixed(1) + "%" : "—")]
                    delegate: Text {
                        required property string modelData
                        required property int index
                        objectName: index === 0 ? "homePoints" : "homeAccountMetric-" + (index - 1)
                        width: (profileMetrics.width - 2 * profileMetrics.spacing) * (index === 2 ? 0.36 : 0.32)
                        text: modelData; color: Theme.own
                        font.family: status.uiFontFamily; font.pixelSize: 11 * player.unit
                        fontSizeMode: Text.HorizontalFit; minimumPixelSize: 7
                    }
                }
            }
        }
        HoverHandler { id: playerHover }
        MouseArea {
            objectName:"homeAccountLogin"
            anchors.fill:parent;enabled:status.homeProfile && !player.opponent
            cursorShape:enabled?Qt.PointingHandCursor:Qt.ArrowCursor
            onClicked:status.accountClicked()
        }
        ToolTip.visible: playerHover.hovered
        ToolTip.text: status.homeProfile ? (status.accountLoggedIn ? "MyCard 账号 · "+playerName : "登录 MyCard") : (opponent ? "对方 · " : "我方 · ") + playerName
            + (first ? " · 先攻" : "")
            + (current ? " · 当前回合" : "") + " · 手牌 " + handCount + " 张"
            + (status.match ? " · 小局 " + wins + " 胜" : "")
        Accessible.name: status.homeProfile ? playerName : playerName + (first ? "，先攻" : "") + "，LP " + Math.round(displayedLife)
            + "，手牌 " + handCount + " 张" + (status.timed ? "，剩余 " + timeMetric.seconds + " 秒" : "")
            + (status.match ? "，小局 " + wins + " 胜" : "")
    }
    PlayerPanel { id: own; relativePlayer: 0; anchors.left: parent.left }
    PlayerPanel { id: other; relativePlayer: 1; anchors.right: parent.right; visible: !status.homeProfile }
}
