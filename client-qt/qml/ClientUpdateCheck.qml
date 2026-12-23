import QtQuick

UiButton {
    id: action
    required property var updater
    signal review()
    property bool requested: false
    property bool showAutomatic: false
    readonly property string phase: updater?.phase ?? ""
    readonly property string result: requested || showAutomatic ? updater?.checkResult ?? "" : ""
    visible: !!updater?.enabled
    enabled: phase === "" || phase === "available" || phase === "failed"
    dangerous: phase === "" && result === "error"
    text: phase === "checking" ? "正在检查…"
        : phase === "available" || phase === "failed" ? "查看更新"
        : phase === "ready" ? "更新已就绪"
        : phase === "installing" ? "正在更新…"
        : result === "error" ? "检查失败，重试"
        : result === "current" ? "已是最新" : "检查更新"
    onVisibleChanged: if (!visible) requested = false
    onClicked: {
        if (phase === "available" || phase === "failed") review()
        else {
            requested = true
            updater.checkNow()
        }
    }
}
