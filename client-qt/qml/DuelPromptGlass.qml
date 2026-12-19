import QtQuick
import "Theme.js" as Theme

// 渐隐部分延伸到正文外。列表和卡片菜单的两侧保留更深的底色。
Item {
    id: pane
    property bool dense: false
    property bool openSides: false
    // 按布局后的设计高度切换，独立于请求类型、卡名和窗口缩放倍率。
    readonly property bool framed: !openSides && height >= 120
    readonly property bool glass: Window.window?.appearance?.glass ?? true
    readonly property real reach: openSides ? Math.min(60, width * 0.2) : Math.min(dense ? 14 : 44, width * 0.085)
    AstralGlass {
        id: panel
        anchors.fill: parent
        visible: pane.framed
        radius: Theme.glassRadius
        border.color: Qt.alpha(panel.accent, 0.16)
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.alpha("#254562", panel.glass ? 0.95 : 1) }
            GradientStop { position: 0.55; color: Qt.alpha("#152e49", panel.glass ? 0.96 : 1) }
            GradientStop { position: 1; color: Qt.alpha("#0b2038", panel.glass ? 0.97 : 1) }
        }
    }
    Canvas {
        id: surface
        visible: !pane.framed
        onVisibleChanged: if (visible) requestPaint()
        anchors.fill: parent
        anchors.leftMargin: -pane.reach
        anchors.rightMargin: -pane.reach
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        Connections {
            target: pane
            function onGlassChanged() { surface.requestPaint() }
        }
        onPaint: {
            if (width < 1 || height < 1) return
            const c = getContext("2d")
            c.reset()
            const base = c.createLinearGradient(0, 0, 0, height)
            base.addColorStop(0, "#1a3650")
            base.addColorStop(0.29, "#102741")
            base.addColorStop(0.8, "#081931")
            base.addColorStop(1, "#18314b")
            c.globalAlpha = pane.glass ? (pane.dense ? 0.98 : 0.99) : 1
            c.fillStyle = base
            c.fillRect(0, 0, width, height)
            c.globalAlpha = 1
            // 仅在正文外的延伸区域渐隐，避免底层的阶段名透进问题与回答。
            const edge = pane.reach / width
            const mask = c.createLinearGradient(0, 0, width, 0)
            mask.addColorStop(0, "transparent")
            mask.addColorStop(edge, "white")
            mask.addColorStop(1-edge, "white")
            mask.addColorStop(1, "transparent")
            c.globalCompositeOperation = "destination-in"
            c.fillStyle = mask
            c.fillRect(0, 0, width, height)
            c.globalCompositeOperation = "source-over"
            const rim = c.createLinearGradient(0, 0, width, 0)
            rim.addColorStop(0, "transparent")
            rim.addColorStop(0.21, "#a5c0e2f9")
            rim.addColorStop(0.52, "#567aaaca")
            rim.addColorStop(0.8, "#8489bede")
            rim.addColorStop(1, "transparent")
            c.fillStyle = rim
            c.fillRect(0, 0, width, 1)
            c.globalAlpha = 0.65
            c.fillRect(0, height-1, width, 1)
        }
    }
}
