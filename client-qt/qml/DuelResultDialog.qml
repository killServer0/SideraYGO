import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

AnimatedDialog {
    id: dialog
    objectName: "duelResultDialog"
    required property var session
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

    background: Rectangle {
        radius: 20
        border.color: Qt.alpha(dialog.accent, 0.46)
        gradient: Gradient {
            GradientStop { position: 0; color: "#203456" }
            GradientStop { position: 1; color: "#0b162e" }
        }
        Canvas {
            anchors.fill: parent
            property color ink: dialog.accent
            onInkChanged: requestPaint()
            onPaint: {
                const c = getContext("2d")
                c.reset()
                c.translate(width / 2, 42)
                const light = c.createRadialGradient(0, 0, 0, 0, 0, 136)
                light.addColorStop(0, Qt.alpha(ink, 0.23))
                light.addColorStop(1, Qt.alpha(ink, 0))
                c.fillStyle = light
                c.fillRect(-136, -41, 272, 177)
                // 星轨两端渐隐，留出中央的结果文字。
                for (const sign of [-1, 1]) {
                    c.save()
                    c.scale(sign, 1)
                    const line = c.createLinearGradient(44, 0, width / 2 - 18, 0)
                    line.addColorStop(0, Qt.alpha(ink, 0.8))
                    line.addColorStop(1, Qt.alpha(ink, 0))
                    c.fillStyle = line
                    c.fillRect(44, 0, width / 2 - 62, 1)
                    c.fillStyle = ink
                    c.beginPath()
                    c.arc(44, 0, 2, 0, Math.PI * 2)
                    c.fill()
                    c.restore()
                }
                c.save()
                c.rotate(-0.34)
                c.strokeStyle = Qt.alpha(ink, 0.85)
                c.beginPath()
                c.ellipse(-31, -8, 62, 16)
                c.stroke()
                c.restore()
                c.fillStyle = ink
                c.beginPath()
                c.moveTo(0, -21)
                for (let i = 0; i < 4; ++i) {
                    c.quadraticCurveTo(2, -2, 21, 0)
                    c.rotate(Math.PI / 2)
                }
                c.fill()
            }
        }
    }
    contentItem: ColumnLayout {
        spacing: 12
        Item { Layout.preferredHeight: 40 }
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
                radius: 12
                color: parent.down ? Qt.darker(dialog.accent, 1.18)
                    : parent.hovered ? Qt.lighter(dialog.accent, 1.12) : dialog.accent
                border.color: parent.visualFocus ? Theme.text : "transparent"
            }
            onPressed: client.playUiSound("button")
            onClicked: dialog.accept()
        }
    }
}
