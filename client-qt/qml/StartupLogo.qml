import QtQuick

Rectangle {
    id: intro
    color: "#070d25"
    signal finished()

    Image {
        anchors.fill: parent
        source: "art/astral.jpg"
        fillMode: Image.PreserveAspectCrop
        opacity: 0.65
    }
    // 压低字标后方的星云亮度，两侧仍能看到与首页对齐的星座。
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "#12070d25" }
            GradientStop { position: 0.5; color: "#95070d25" }
            GradientStop { position: 1; color: "#12070d25" }
        }
    }
    AnimatedImage {
        id: movie
        objectName: "startupLogo"
        anchors.centerIn: parent
        width: Math.min(parent.width * 0.40, parent.height * 0.72)
        height: width * 456 / 1728
        source: "art/sidera-startup.webp"
        // 只播一次，无需缓存整段高清帧。
        cache: false
        onStatusChanged: if (status === Image.Error) Qt.callLater(intro.finished)
        onCurrentFrameChanged: {
            if (frameCount > 1 && currentFrame === frameCount - 1 && !outro.running)
                outro.start()
        }
    }

    // 静止在完整字标后整层淡出，避免背景与动画边缘分开显现。
    layer.enabled: outro.running
    SequentialAnimation {
        id: outro
        PauseAnimation { duration: 280 }
        NumberAnimation {
            target: intro; property: "opacity"
            to: 0; duration: 240; easing.type: Easing.InOutSine
        }
        onFinished: intro.finished()
    }
    // 解码器不支持动画或异常停帧时也必须能进入首页。
    Timer { interval: 4000; running: true; onTriggered: intro.finished() }
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onClicked: intro.finished()
        onWheel: event => event.accepted = true
    }
    Shortcut {
        context: Qt.ApplicationShortcut
        sequence: "Esc"
        onActivated: intro.finished()
    }
}
