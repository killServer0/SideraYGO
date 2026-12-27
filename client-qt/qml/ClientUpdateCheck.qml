import QtQuick

UiButton {
    id: action
    required property var updater
    required property bool sourceActive
    required property bool canReview
    signal review()
    property bool requested: false
    property bool waitingForReview: false
    property bool showAutomatic: false
    readonly property string phase: updater?.phase ?? ""
    readonly property string result: requested || showAutomatic ? updater?.checkResult ?? "" : ""
    visible: !!updater?.enabled
    readonly property bool pending: phase === "available" || phase === "failed" || phase === "paused"
    enabled: phase === "" || (pending && canReview)
    dangerous: phase === "" && result === "error"
    text: phase === "checking" ? "正在检查…"
        : pending ? "查看更新"
        : phase === "ready" ? "更新已就绪"
        : phase === "installing" ? "正在更新…"
        : result === "error" ? "检查失败，重试"
        : result === "current" ? "已是最新" : "检查更新"
    onVisibleChanged: if (!visible) requested = false
    // 只处理这次点击的结果。切页或失焦后，即使重新回来，也不再自动收起当前窗口。
    onSourceActiveChanged: if (!sourceActive) waitingForReview = false
    onPhaseChanged: if (phase !== "checking" && phase !== "available") waitingForReview = false
    readonly property bool reviewReady: waitingForReview && sourceActive && canReview && phase === "available"
    onReviewReadyChanged: if (reviewReady) Qt.callLater(function() {
        if (!reviewReady) return
        waitingForReview = false
        review()
    })
    onClicked: {
        if (pending) review()
        else {
            requested = true
            updater.checkNow()
            waitingForReview = sourceActive && phase === "checking"
        }
    }
}
