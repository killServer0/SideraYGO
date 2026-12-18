import "Theme.js" as Theme
import QtQuick
import QtQuick.Controls

Item {
    id: status
    property var info: ({})
    property bool live: false
    property bool homeProfile: false
    property real homeScale: hudScale
    property bool practiceMode: false
    readonly property string uiFontFamily: "Microsoft YaHei UI"
    property var account: null
    property bool accountLoggedIn: account?.loggedIn ?? false
    property string accountUsername: account?.username ?? ""
    signal accountClicked()
    property int ownHandCount: 0
    property int opponentHandCount: 0
    property bool avatarLookupEnabled: true
    property real maximumPlayerWidth: Infinity
    property real targetPlayerHeight: 0
    // 信息栏始终占场地区域同一比例，避免大窗口被固定像素上限压小。
    readonly property real playerWidth: 280 * hudScale
    property bool stacked: false
    readonly property real hudScale: stacked ? width / 280 : targetPlayerHeight > 0 ? targetPlayerHeight / 87
        : Math.min(width * 0.28, maximumPlayerWidth) / 280
    implicitHeight: (stacked ? 172 : 80) * hudScale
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

    component Metric: Item {
        id: metric
        property bool timer: false
        property string value: ""
        property color ink: Theme.secondary
        implicitWidth: (timer ? 71 : 43) * status.hudScale
        implicitHeight: 18 * status.hudScale
        Canvas {
            id: metricIcon
            width: 14 * status.hudScale; height: 16 * status.hudScale
            anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
            onPaint: {
                const ctx = getContext("2d")
                ctx.reset(); ctx.scale(width / 14, height / 16)
                ctx.strokeStyle = metric.ink; ctx.lineWidth = 1.2; ctx.lineJoin = "round"
                if(metric.timer) {
                    ctx.beginPath(); ctx.arc(7, 9, 5, 0, Math.PI * 2); ctx.stroke()
                    ctx.beginPath(); ctx.moveTo(5, 1); ctx.lineTo(9, 1)
                    ctx.moveTo(7, 1); ctx.lineTo(7, 4); ctx.moveTo(7, 6); ctx.lineTo(7, 9); ctx.lineTo(9, 10); ctx.stroke()
                } else {
                    ctx.strokeRect(5, 3, 7, 10)
                    ctx.beginPath(); ctx.moveTo(3, 4); ctx.lineTo(2, 13); ctx.lineTo(9, 14); ctx.stroke()
                }
            }
            Connections { target: metric; function onInkChanged() { metricIcon.requestPaint() } }
        }
        Text {
            anchors.left: parent.left; anchors.leftMargin: 19 * status.hudScale
            anchors.verticalCenter: parent.verticalCenter
            text: metric.value; color: metric.ink
            font.family: status.uiFontFamily; font.pixelSize: 12 * status.hudScale; font.weight: Font.Medium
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
        readonly property int timeLeft: Math.max(0, (opponent ? status.info.opponentTime : status.info.ownTime) || 0)
        readonly property bool timed: status.live && !status.homeProfile && status.info.timeLimit > 0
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
        // 对局栏宽包含玩家卡外框，内侧为头像和血条保留等距留白。
        readonly property real frameInset: status.stacked ? -frame.anchors.margins : 0
        width: status.homeProfile ? (status.accountLoggedIn ? 232 : 184) * unit : status.playerWidth - 2 * frameInset
        height: status.homeProfile ? (status.accountLoggedIn ? 68 : 48) * unit : 80 * unit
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
            id: frame
            objectName: "playerBorder-" + player.relativePlayer
            anchors.fill:parent;anchors.margins:status.homeProfile ? 0 : -3*player.unit
            radius:13*player.unit
            // 内侧圆弧与外框同心，横条止于右侧圆弧的切点。
            // 首页头像与外框之间有留白，只有贴边的对局头像和分数条需要随外框裁切。
            readonly property real innerRadius: status.homeProfile ? 0 : radius + anchors.margins
            color: status.homeProfile ? (playerHover.hovered ? Theme.buttonHover : "#b40f223e") : Theme.surface(player.Window.window)
            border.color: status.homeProfile ? "#465c98bf" : Qt.alpha(player.accent,player.current?0.78:0.35)
        }
        Item {
            id: portrait
            objectName: "playerPortrait-" + player.relativePlayer
            x: status.homeProfile ? 7 * player.unit : 0
            anchors.verticalCenter: parent.verticalCenter
            width: status.homeProfile ? (status.accountLoggedIn ? 48 : 36) * player.unit : player.height - ratingStrip.height
            height: status.homeProfile ? width : parent.height
            AccountAvatar {
                id: remoteAvatar
                objectName: "playerAvatar-" + player.relativePlayer
                width: parent.width; height: width
                topLeftRadius: frame.innerRadius
                accountName: player.accountName
                lookupEnabled: player.avatarLookup
            }
            Rectangle {
                id: ratingStrip
                objectName: "playerRatingStrip-" + player.relativePlayer
                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                height: 19 * player.unit; color: player.accent
                visible: !status.homeProfile
                // 软件渲染仅设置 bottomLeftRadius 会按不透明矩形剔除下方的外框。
                radius: frame.innerRadius
                topLeftRadius: 0; topRightRadius: 0; bottomRightRadius: 0
                Text {
                    objectName: "playerRatingLabel-" + player.relativePlayer
                    visible: rating.available
                    anchors.fill: parent; anchors.margins: 1 * player.unit
                    text: rating.available ? "D.P " + Math.round(rating.points) : ""
                    color: Theme.primaryInk; font.family: status.uiFontFamily; font.weight: Font.DemiBold
                    font.pixelSize: 12 * player.unit
                    fontSizeMode: Text.Fit; minimumPixelSize: 1
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                }
            }
        }
        Rectangle {
            id: score
            visible: !status.homeProfile
            objectName: "playerScore-" + player.relativePlayer
            x: 66 * player.unit
            width: player.width - 66 * player.unit; height: parent.height; color: "transparent"
            Rectangle {
                id: lifeTrack
                width: parent.width - frame.innerRadius; height: 3 * player.unit; color: Theme.input
                Rectangle {
                    objectName: "playerLifeBar-" + player.relativePlayer
                    width: parent.width * Math.max(0, Math.min(1, player.displayedLife / 8000))
                    height: parent.height; color: player.accent
                }
            }
            Rectangle {
                y: 3 * player.unit; width: parent.width; height: 24 * player.unit; color: "transparent"
                Text {
                    objectName: "playerName-" + player.relativePlayer
                    anchors.fill: parent
                    anchors.leftMargin: (status.homeProfile ? 12 : 34) * player.unit
                    anchors.rightMargin: 22 * player.unit
                    anchors.topMargin:3*player.unit;anchors.bottomMargin:3*player.unit
                    text: player.playerName; color: Theme.number; elide: Text.ElideRight
                    font.family: status.uiFontFamily; font.pixelSize: 14 * player.unit; font.weight: Font.Bold
                    horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
                }
                Rectangle {
                    x: 10 * player.unit
                    anchors.verticalCenter: parent.verticalCenter
                    width: 19 * player.unit; height: width; radius: width / 2
                    color: player.accent; antialiasing: true
                    visible: !status.homeProfile && player.first
                    Text {
                        objectName: "firstBadge-" + player.relativePlayer
                        anchors.centerIn: parent
                        text: "先"; color: Theme.hud
                        font.family: status.uiFontFamily; font.pixelSize: 13 * player.unit; font.bold: true
                    }
                }
                Text {
                    x: parent.width-width-8 * player.unit
                    anchors.verticalCenter: parent.verticalCenter
                    text: "▶"; color: player.accent
                    font.pixelSize: 9 * player.unit; visible: player.current
                }
            }
            Item {
                objectName: "playerLifeArea-" + player.relativePlayer
                x: 12 * player.unit; y: 27 * player.unit
                width: parent.width - 24 * player.unit; height: 31 * player.unit
                Text {
                    id: lifeLabel
                    text: "LP"; color: Theme.secondary; font.family: numberFont.name
                    font.pixelSize: 12 * player.unit; font.weight: Font.Medium
                    anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    id: lifeValue
                    objectName: "playerLife-" + player.relativePlayer
                    anchors.left: lifeLabel.right; anchors.leftMargin: 8 * player.unit
                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    anchors.rightMargin: change.visible ? change.width + 7 * player.unit : 0
                    height:parent.height-4*player.unit
                    text: status.homeProfile ? "8000" : status.live ? String(Math.round(player.displayedLife)) : "—"
                    color: Theme.number; font.family: numberFont.name; font.weight: Font.DemiBold
                    font.pixelSize: (text.length >= 6 ? 25 : 28) * player.unit
                    // 高 LP 仍完整显示；极长数值缩字号，不截断或简写。
                    fontSizeMode: Text.Fit; minimumPixelSize: 1
                    horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
                }
                Text {
                    id: change
                    objectName: "playerLifeDelta-" + player.relativePlayer
                    visible: deltaTimer.running && !status.homeProfile && status.live
                    x: lifeValue.x + lifeValue.contentWidth + 7 * player.unit
                    width: Math.min(implicitWidth, parent.width * 0.4)
                    height: lifeValue.height; anchors.verticalCenter: parent.verticalCenter
                    text: (player.delta > 0 ? "+" : "−") + Math.abs(player.delta)
                    color: player.delta > 0 ? "#70ec91" : "#ff747e"
                    font.family: numberFont.name; font.weight: Font.Bold; font.pixelSize: 21 * player.unit
                    fontSizeMode: Text.Fit; minimumPixelSize: 1
                    verticalAlignment: Text.AlignVCenter
                }
            }
            Rectangle {
                y: 58 * player.unit; width: parent.width; color: "transparent"
                height: parent.height - y - (player.timed ? lifeTrack.height : 0)
                Row {
                    visible: !status.homeProfile
                    anchors.verticalCenter: parent.verticalCenter
                    width: implicitWidth
                    x: 12 * player.unit
                    spacing: 9 * player.unit
                    Metric {
                        id: handMetric
                        objectName: "playerHandCount-" + player.relativePlayer; value: String(player.handCount)
                        width: 43 * player.unit
                    }
                    Metric {
                        id: timeMetric
                        objectName: "playerTime-" + player.relativePlayer
                        width: 71 * player.unit
                        timer: true; value: player.timed ? player.timeLeft + "s" : "—"
                        ink: player.timed && player.timeLeft <= 30 ? "#ffb67c"
                            : status.info.timePlayer === player.relativePlayer ? player.accent : Theme.secondary
                    }
                }
            }
            Rectangle {
                visible: player.timed
                anchors.bottom: parent.bottom
                width: lifeTrack.width; height: lifeTrack.height; color: lifeTrack.color
                Rectangle {
                    objectName: "playerTimeBar-" + player.relativePlayer
                    width: player.timed ? parent.width * Math.min(1, player.timeLeft / status.info.timeLimit) : 0
                    height: parent.height; color: timeMetric.ink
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
        Accessible.name: status.homeProfile ? playerName : playerName + (first ? "，先攻" : "") + "，LP " + Math.round(displayedLife)
            + "，手牌 " + handCount + " 张" + (status.info.timeLimit > 0 ? "，剩余 " + timeLeft + " 秒" : "")
    }
    PlayerPanel { id: own; relativePlayer: 0; y: status.stacked ? 92 * unit : 0; anchors.left: parent.left; anchors.leftMargin: frameInset }
    PlayerPanel { id: other; relativePlayer: 1; anchors.right: parent.right; anchors.rightMargin: frameInset; visible:!status.homeProfile }
}
