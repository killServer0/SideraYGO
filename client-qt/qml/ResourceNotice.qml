import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

AnimatedDialog {
    id: notice
    objectName: "resourceNotice"
    required property var host
    readonly property bool running: host.resourcePhase === "installing"
    readonly property bool failed: host.resourcePhase === "failed"
    readonly property bool engineOnly: host.offerEngine && !host.resourcePhase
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
                color: "transparent"
                Canvas {
                    anchors.centerIn: parent; width: 26; height: 26
                    property color ink: notice.accent
                    property bool error: notice.failed
                    onInkChanged: requestPaint()
                    onErrorChanged: requestPaint()
                    onPaint: {
                        const c = getContext("2d")
                        c.reset()
                        c.lineWidth = 2.2; c.strokeStyle = ink; c.lineCap = "round"; c.lineJoin = "round"
                        c.beginPath()
                        if (error) {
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
                    text: notice.engineOnly ? "决斗引擎已就绪" : notice.failed ? "更新未完成"
                        : notice.running ? "正在更新资源" : "发现资源更新"
                    color: Theme.text; font.pixelSize: 20; font.bold: true
                }
                Text {
                    text: notice.engineOnly ? "无需重启，下次对局和回放将使用新版引擎。"
                        : notice.failed ? "当前资源仍可使用，请稍后重试。"
                        : notice.running ? "下载期间可以继续游戏。" : "安装后自动生效，进行中的对局不受影响。"
                    color: "#b4c8e5"; font.pixelSize: 14
                }
            }
        }
        Rectangle {
            visible: !notice.engineOnly
            Layout.fillWidth: true
            implicitHeight: details.implicitHeight + 26
            color: "transparent"
            ColumnLayout {
                id: details
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 15 }
                spacing: 10
                Repeater {
                    model: notice.running || notice.engineOnly ? [] : notice.host.offerEngine
                        ? Array.from(notice.host.resourceItems).concat(["决斗引擎  已就绪"]) : notice.host.resourceItems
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
                text: notice.running ? "后台下载" : "稍后再说"
                primary: notice.running
                implicitHeight: 36; font.pixelSize: 14
                onClicked: {
                    if (notice.host.offerEngine) notice.host.engineDeferred=true
                    if (!notice.host.resourcePhase) return
                    notice.host.deferredResourcePhase=notice.host.resourcePhase
                    notice.host.resourcePhase=""
                }
            }
            UiButton {
                objectName: "installResourceUpdate"
                visible: !notice.running
                text: notice.engineOnly ? "立即生效" : notice.failed ? "重试" : "下载并安装"
                primary: true; implicitHeight: 36; font.pixelSize: 14
                onClicked: notice.host.beginResourceInstall()
            }
        }
    }
}
