import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

AnimatedDialog {
    id: dialog
    objectName: "duelResultDialog"
    required property var session
    property var matchRating: client.mycard.matchRating
    readonly property var info: session.info
    readonly property bool pending: session.resultPending || (session.practiceMode && info.finished)
    readonly property bool showScore: info.match && !session.practiceMode
    // 胜负包先到，整场结束通知可以稍后到达。确认退场时保留最后一次显示的样式。
    property bool finalMatch: false
    readonly property bool roundOnly: showScore && !finalMatch
    readonly property bool rated: finalMatch && (matchRating.loading !== undefined || matchRating.delta !== undefined)
    readonly property string leftName: info.ownName || (session.observer ? "玩家一" : "我方")
    readonly property string rightName: info.opponentName || (session.observer ? "玩家二" : "对方")
    readonly property int outcome: {
        if (!info.finished) return -1
        // 三局中有平局时，最后一局的胜者未必赢得比赛。提前结束的特殊胜利沿用胜负包。
        if (finalMatch && info.gameNumber === 3 && info.draws > 0)
            return info.ownWins === info.opponentWins ? 2 : info.ownWins > info.opponentWins ? 0 : 1
        return info.winner
    }
    readonly property color accent: outcome < 0 || outcome === 2 ? Theme.own
        : session.observer || outcome === 0 ? "#ffda91" : "#ffa6b1"
    title: {
        if (outcome < 0) return "对局结束"
        if (outcome === 2) return finalMatch ? "比赛平局" : "平局"
        if (session.observer) return (outcome === 0 ? leftName : rightName) + " 获胜"
        if (finalMatch) return outcome === 0 ? "比赛胜利" : "比赛失利"
        if (roundOnly) return outcome === 0 ? "本局胜利" : "本局失利"
        return outcome === 0 ? "我方胜利" : "对方胜利"
    }
    Binding {
        target: dialog
        property: "finalMatch"
        when: dialog.pending
        value: dialog.showScore && dialog.session.finalResultPending
        restoreMode: Binding.RestoreNone
    }
    onPendingChanged: { if (pending) open(); else close() }
    onAccepted: session.confirmResult()
    modal: !session.practiceMode
    closePolicy: modal ? Popup.NoAutoClose : Popup.CloseOnPressOutside
    focus: true
    header: null
    width: Math.min(finalMatch ? 516 : 432, parent.width - 32)
    padding: 24
    topPadding: finalMatch ? 39 : 22
    bottomPadding: 0
    background: ResultFrame { accent: dialog.accent; finale: dialog.finalMatch }

    FontLoader { id: numbers; source: "art/Oxanium.ttf" }
    contentItem: ColumnLayout {
        spacing: 7
        Row {
            visible: dialog.roundOnly
            Layout.alignment: Qt.AlignHCenter
            spacing: 12
            Rectangle { width: 34; height: 1; anchors.verticalCenter: parent.verticalCenter; color: Qt.alpha(dialog.accent,0.47) }
            Text {
                objectName: "duelResultStage"
                text: "第 " + dialog.info.gameNumber + " 局"
                font.pixelSize: 14
                color: dialog.accent
            }
            Rectangle { width: 34; height: 1; anchors.verticalCenter: parent.verticalCenter; color: Qt.alpha(dialog.accent,0.47) }
        }
        Text {
            objectName: "duelResultTitle"
            Layout.fillWidth: true
            text: dialog.title
            textFormat: Text.PlainText
            horizontalAlignment: Text.AlignHCenter
            color: dialog.accent
            font.pixelSize: dialog.finalMatch ? 42 : 33
            font.letterSpacing: dialog.session.observer ? 0 : 4
            font.bold: true
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: 17
            elide: Text.ElideMiddle
        }
        Text {
            objectName: "duelResultReason"
            Layout.fillWidth: true
            visible: !!text
            text: dialog.info.finished ? client.victoryReason(dialog.info.winReason) : ""
            textFormat: Text.PlainText
            horizontalAlignment: Text.AlignHCenter
            font.pixelSize: 15
            color: Theme.secondary
            wrapMode: Text.Wrap
        }
        Rectangle {
            visible: dialog.showScore
            Layout.fillWidth: true
            Layout.topMargin: 9
            Layout.preferredHeight: dialog.finalMatch ? 62 : 46
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 0.25; color: Qt.alpha(Theme.own,0.10) }
                GradientStop { position: 0.5; color: "#15000000" }
                GradientStop { position: 0.75; color: Qt.alpha(Theme.opponent,0.10) }
                GradientStop { position: 1; color: "transparent" }
            }
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                spacing: 16
                Text {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    horizontalAlignment: Text.AlignRight
                    text: dialog.leftName
                    textFormat: Text.PlainText
                    font.pixelSize: 16
                    color: Theme.own
                    elide: Text.ElideRight
                }
                Text {
                    objectName: "duelResultScore"
                    text: dialog.info.ownWins + "  :  " + dialog.info.opponentWins
                    font.family: numbers.name
                    font.pixelSize: dialog.finalMatch ? 38 : 27
                    font.weight: Font.Bold
                    color: Theme.text
                }
                Text {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    text: dialog.rightName
                    textFormat: Text.PlainText
                    font.pixelSize: 16
                    color: Theme.opponent
                    elide: Text.ElideRight
                }
            }
        }
        Row {
            visible: dialog.rated
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredHeight: 34
            spacing: 12
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "D.P"
                color: Theme.secondary
                font.pixelSize: 16
                font.weight: Font.DemiBold
            }
            Text {
                objectName: "duelResultDelta"
                anchors.verticalCenter: parent.verticalCenter
                readonly property var delta: dialog.matchRating.delta
                text: delta === undefined ? (dialog.matchRating.loading ? "…" : "—")
                    : Math.abs(delta) < 0.005 ? "0.00" : (delta > 0 ? "+" : "") + delta.toFixed(2)
                color: delta >= 0.005 ? Theme.increased : delta <= -0.005 ? Theme.opponent : Theme.secondary
                font.family: numbers.name
                font.pixelSize: 26
                font.bold: true
            }
        }
    }
    footer: Item {
        implicitHeight: dialog.finalMatch ? 88 : 78
        UiButton {
            id: confirm
            objectName: "confirmDuelResult"
            anchors.centerIn: parent
            width: dialog.finalMatch ? 184 : 156
            height: 40
            text: "确定"
            font.pixelSize: 16
            font.weight: Font.DemiBold
            font.letterSpacing: 2
            contentItem: Text {
                text: confirm.text
                font: confirm.font
                color: dialog.accent
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
            background: Rectangle {
                radius: 9
                border.color: Qt.alpha(dialog.accent, confirm.visualFocus || confirm.hovered ? 1 : 0.65)
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.alpha(dialog.accent, confirm.down ? 0.10 : confirm.hovered ? 0.34 : 0.22) }
                    GradientStop { position: 1; color: Qt.alpha(dialog.accent, confirm.down ? 0.23 : 0.055) }
                }
            }
            onPressed: client.playUiSound("button")
            onClicked: dialog.accept()
        }
    }
}
