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
    readonly property string leftName: info.ownName || (session.observer ? "玩家一" : "我方")
    readonly property string rightName: info.opponentName || (session.observer ? "玩家二" : "对方")
    readonly property color accent: !info.finished || info.winner === 2 ? Theme.own
        : session.observer || info.winner === 0 ? Theme.gold : Theme.opponent
    title: !info.finished ? "对局结束" : info.winner === 2 ? "平局" : session.observer
        ? (info.winner === 0 ? leftName : rightName) + " 获胜"
        : info.winner === 0 ? "我方胜利" : "对方胜利"
    onPendingChanged: { if (pending) open(); else close() }
    onAccepted: session.confirmResult()
    modal: !session.practiceMode
    closePolicy: modal ? Popup.NoAutoClose : Popup.CloseOnPressOutside
    focus: true
    header: null
    width: Math.min(showScore ? 468 : 410, parent.width - 32)
    padding: 24
    topPadding: 18
    bottomPadding: 0

    background: DuelPromptFrame { accent: dialog.accent }
    contentItem: ColumnLayout {
        spacing: 12
        Item { Layout.preferredHeight: 8 }
        Text {
            Layout.fillWidth: true
            text: dialog.title
            textFormat: Text.PlainText
            horizontalAlignment: Text.AlignHCenter
            color: dialog.accent
            font.pixelSize: 34
            font.letterSpacing: dialog.session.observer ? 0 : 3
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
            font.pixelSize: 16
            color: Theme.secondary
            wrapMode: Text.Wrap
        }
        RowLayout {
            visible: dialog.showScore
            Layout.fillWidth: true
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
                font.pixelSize: 24
                font.bold: true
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
        Row {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredHeight: 30
            visible: dialog.matchRating.loading !== undefined || dialog.matchRating.delta !== undefined
            spacing: 10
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
                font.pixelSize: 24
                font.bold: true
            }
        }
    }
    footer: Item {
        implicitHeight: 90
        UiButton {
            objectName: "confirmDuelResult"
            anchors.centerIn: parent
            width: 168
            height: 42
            text: "确定"
            font.pixelSize: 17
            font.bold: true
            primary: true
            background: Rectangle {
                radius: 5
                color: parent.down ? Qt.darker(dialog.accent, 1.18)
                    : parent.hovered ? Qt.lighter(dialog.accent, 1.12) : dialog.accent
                border.color: parent.visualFocus ? Theme.text : "transparent"
            }
            onPressed: client.playUiSound("button")
            onClicked: dialog.accept()
        }
    }
}
