import "Theme.js" as Theme
import QtQuick
import "CardRim.js" as Rim

Item {
    id: activity
    property bool effectActive: false
    property Item waveSurface: null
    readonly property color accent: effectActive ? Theme.active : Theme.available
    // 以 80 像素宽卡图为基准；场地透视会继续等比变换整张卡及其动画。
    property real displayProgress: -1
    readonly property real unitScale: displayProgress>=0 ? 0.93 : Math.min(width/80, height/(80*254/177))
    readonly property real strokeWidth: 4.1*unitScale
    readonly property real trackOffset: 2.4*unitScale
    readonly property real wavePadding: 15*unitScale
    readonly property real waveSpread: Rim.spread(waveProgress)*unitScale
    property int trailDuration: 2250
    property real progress: 0
    property real waveProgress: 0
    NumberAnimation on progress { from: 0; to: 1; duration: activity.trailDuration; loops: Animation.Infinite; running: activity.visible && activity.effectActive && activity.displayProgress<0 }
    NumberAnimation on waveProgress {
        objectName: "waveTimeline"
        from: 0; to: 1; duration: 1800; loops: Animation.Infinite; running: activity.visible && !activity.effectActive
    }
    Canvas {
        id: trail
        parent: !activity.effectActive && activity.waveSurface ? activity.waveSurface : activity
        anchors.fill: parent; antialiasing: true
        // 给卡边外的光波留出绘制空间，不扩大卡片本身的点击范围。
        anchors.margins: -activity.wavePadding
        Connections {
            target: activity
            function onProgressChanged() { trail.requestPaint() }
            function onDisplayProgressChanged() { trail.requestPaint() }
            function onAccentChanged() { trail.requestPaint() }
            function onWaveProgressChanged() { trail.requestPaint() }
            function onEffectActiveChanged() { trail.requestPaint() }
            function onUnitScaleChanged() { trail.requestPaint() }
        }
        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            const unit = activity.unitScale
            if (unit <= 0 || activity.width <= 0 || activity.height <= 0) return
            ctx.translate(activity.wavePadding, activity.wavePadding)
            ctx.scale(unit, unit)
            ctx.lineJoin = "round"
            const w = activity.width / unit, h = activity.height / unit
            if (activity.effectActive) {
                // 飞出的手牌跟随原有展示进度，常驻卡片使用独立的绕边周期。
                const presenting = activity.displayProgress >= 0
                const phase = presenting ? activity.displayProgress * 0.58 : activity.progress
                Rim.trail(ctx, w, h, activity.trackOffset / unit, activity.strokeWidth / unit,
                          phase + 0.075, presenting ? 0.15 : 0.247, activity.accent)
            } else {
                Rim.waves(ctx, w, h, activity.waveProgress, activity.accent)
            }
        }
    }
}
