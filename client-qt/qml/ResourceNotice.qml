import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

AnimatedDialog {
    id: notice
    objectName: "resourceNotice"
    required property var host
    readonly property bool running: host.resourcePhase === "installing"
    readonly property bool ready: host.resourcePhase === "ready"
    readonly property bool failed: host.resourcePhase === "failed"
    readonly property color accent: failed ? Theme.error : Theme.accent(host)
    modal: true
    focus: true
    inlineHeading: true
    closePolicy: Popup.NoAutoClose
    width: 448
    padding: 24
    topPadding: 12
    Overlay.modal: Rectangle { color: "#85041124" }

    contentItem: ColumnLayout {
        spacing: 17
        RowLayout {
            spacing: 13
            Rectangle {
                implicitWidth: 44; implicitHeight: 44; radius: 14
                color: "#243d5b"; border.color: "#456186"
                Canvas {
                    anchors.centerIn: parent; width: 26; height: 26
                    property color ink: notice.accent
                    property bool done: notice.ready
                    property bool error: notice.failed
                    onInkChanged: requestPaint()
                    onDoneChanged: requestPaint()
                    onErrorChanged: requestPaint()
                    onPaint: {
                        const c = getContext("2d")
                        c.reset()
                        c.lineWidth = 2.2; c.strokeStyle = ink; c.lineCap = "round"; c.lineJoin = "round"
                        c.beginPath()
                        if (done) {
                            c.moveTo(4,13); c.lineTo(10,19); c.lineTo(22,6)
                        } else if (error) {
                            c.moveTo(13,4); c.lineTo(13,15); c.moveTo(13,21); c.lineTo(13,22)
                        } else {
                            c.moveTo(13,3); c.lineTo(13,16)
                            c.moveTo(7,10); c.lineTo(13,16); c.lineTo(19,10)
                            c.moveTo(4,17); c.lineTo(4,22); c.lineTo(22,22); c.lineTo(22,17)
                        }
                        c.stroke()
                    }
                }
            }
            ColumnLayout {
                spacing: 3
                Text {
                    text: notice.failed ? "更新未完成" : notice.ready ? "资源已更新"
                        : notice.running ? "正在更新资源" : "发现资源更新"
                    color: Theme.text; font.pixelSize: 20; font.bold: true
                }
                Text {
                    text: notice.failed ? "当前资源仍可使用，请稍后重试。" : notice.ready ? "新资源已生效，可以继续游戏。"
                        : notice.running ? "下载期间可以继续游戏。" : "安装后自动生效，进行中的对局不受影响。"
                    color: "#b4c8e5"; font.pixelSize: 14
                }
            }
        }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: details.implicitHeight + 26
            color: "#7810223e"; radius: 11; border.color: "#385478"
            ColumnLayout {
                id: details
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 15 }
                spacing: 10
                Repeater {
                    model: notice.running ? [] : notice.host.resourceItems
                    RowLayout {
                        required property string modelData
                        spacing: 10
                        Rectangle { width: 6; height: 6; radius: 3; color: notice.accent }
                        Text { text: modelData.split("  ")[0]; Layout.fillWidth: true; color: Theme.text; font.pixelSize: 15 }
                        Text { text: modelData.split("  ")[1] || ""; color: notice.accent; font.pixelSize: 15; font.bold: true }
                    }
                }
                RowLayout {
                    visible: notice.running
                    Text { text: notice.failed ? "" : notice.host.resourceStatus; Layout.fillWidth: true
                        elide: Text.ElideRight; color: Theme.text; font.pixelSize: 14; textFormat: Text.PlainText }
                    Text { text: notice.host.resourceProgress < 0 ? "" : Math.round(notice.host.resourceProgress * 100) + "%"
                        color: notice.accent; font.pixelSize: 14; font.bold: true }
                }
                Rectangle {
                    visible: notice.running && notice.host.resourceProgress >= 0
                    Layout.fillWidth: true; implicitHeight: 6; radius: 3; color: "#345270"
                    Rectangle { width: parent.width * Math.max(0, notice.host.resourceProgress); height: parent.height; radius: 3; color: notice.accent }
                }
            }
        }
        RowLayout {
            Layout.alignment: Qt.AlignRight
            spacing: 10
            UiButton {
                objectName: "dismissResourceUpdate"
                text: notice.running ? "后台下载" : notice.ready ? "知道了" : "稍后再说"
                primary: notice.ready || notice.running
                implicitHeight: 36; font.pixelSize: 14
                onClicked: notice.host.resourcePhase = ""
            }
            UiButton {
                objectName: "installResourceUpdate"
                visible: !notice.running && !notice.ready
                text: notice.failed ? "重试" : "下载并安装"
                primary: true; implicitHeight: 36; font.pixelSize: 14
                onClicked: {
                    notice.host.resourceStatus = "正在准备下载…"
                    notice.host.resourceProgress = -1
                    notice.host.resourcePhase = "installing"
                    notice.host.installResources()
                }
            }
        }
    }
}
