import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

ColumnLayout {
    id: progress
    objectName: "clientUpdateProgress"
    required property var updater
    readonly property int step: updater?.phase === "ready" ? 3 : (updater?.updateStep ?? 0)
    readonly property real received: updater?.receivedBytes ?? 0
    readonly property real total: updater?.totalBytes ?? 0
    readonly property bool measured: step === 0 && total > 0
    property real speed: 0
    property real sampledAt: 0
    property real sampledBytes: 0
    readonly property bool sampling: measured && updater?.phase === "installing" && received < total
    onSamplingChanged: {
        sampledAt = Date.now()
        sampledBytes = received
        speed = 0
    }
    Timer {
        interval: 1000
        repeat: true
        running: progress.sampling
        onTriggered: {
            const now = Date.now()
            const delta = now - progress.sampledAt
            const rate = delta > 0 ? Math.max(0, progress.received - progress.sampledBytes) * 1000 / delta : 0
            progress.speed = !rate || !progress.speed ? rate : 0.65 * progress.speed + 0.35 * rate
            progress.sampledAt = now
            progress.sampledBytes = progress.received
        }
    }
    readonly property color accent: Theme.accent(Window.window)
    Layout.leftMargin: 7
    Layout.rightMargin: 7
    Layout.bottomMargin: 6
    spacing: 12
    RowLayout {
        spacing: 5
        Layout.fillWidth: true
        Repeater {
            model: ["下载", "校验", "自检", "应用"]
            ColumnLayout {
                id: segment
                required property int index
                required property string modelData
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                spacing: 12
                Label {
                    Layout.alignment: Qt.AlignHCenter
                    text: segment.modelData
                    color: segment.index === progress.step ? progress.accent : segment.index < progress.step ? Theme.text : Theme.muted
                    font.pixelSize: 14
                }
                Rectangle {
                    id: track
                    Layout.fillWidth: true
                    implicitHeight: 5
                    radius: 3
                    color: "#334665"
                    clip: true
                    Rectangle {
                        color: progress.accent
                        height: parent.height
                        radius: 3
                        width: parent.width * (segment.index < progress.step ? 1
                            : segment.index === progress.step && progress.measured ? progress.received / progress.total : 0)
                    }
                    Rectangle {
                        id: light
                        visible: progress.step === segment.index && !progress.measured
                        width: track.width * 0.55
                        height: track.height
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: "transparent" }
                            GradientStop { position: 0.5; color: progress.accent }
                            GradientStop { position: 1; color: "transparent" }
                        }
                        NumberAnimation on x {
                            running: light.visible
                            from: -light.width
                            to: track.width
                            loops: Animation.Infinite
                            duration: 1050
                        }
                    }
                }
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        Label {
            objectName: "clientUpdateStatus"
            Layout.fillWidth: true
            font.pixelSize: 14
            color: Theme.secondary
            text: progress.measured
                ? (progress.received / 1000000).toFixed(1) + " / " + (progress.total / 1000000).toFixed(1) + " MB"
                : ["正在准备下载…", "正在校验程序文件…", "正在检查启动状态…", "正在应用新版本…"][progress.step]
        }
        Label {
            objectName: "clientUpdateSpeed"
            visible: progress.sampling
            color: Theme.muted
            font.pixelSize: 13
            text: {
                const rate = progress.speed
                if (rate <= 0) return "正在连接…"
                const sec = Math.ceil((progress.total - progress.received) / rate)
                const estimate = sec < 60 ? sec + " 秒" : Math.ceil(sec / 60) + " 分钟"
                return (rate < 1000000 ? Math.max(1,Math.round(rate/1000)) + " KB/s" : (rate/1000000).toFixed(1) + " MB/s") + "  ·  约 " + estimate
            }
        }
        Label {
            objectName: "clientUpdatePercent"
            visible: progress.measured
            text: progress.measured ? Math.floor(100 * progress.received / progress.total) + "%" : ""
            font.pixelSize: 15
            font.bold: true
            color: progress.accent
        }
    }
}
