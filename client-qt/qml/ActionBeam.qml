import QtQuick

// 光带贴近文字下方，焦点变化只改变亮度，不改变按钮的命中范围。
Item {
    id: beam
    property real unit: 1
    property color tone: "#83ddff"
    property real inset: 3
    readonly property real lineY: height - inset * unit
    Canvas {
        width: parent.width
        height: Math.min(width * 0.87, 48 * beam.unit)
        y: beam.lineY - height * 0.72
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        Connections {
            target: beam
            function onToneChanged() { haze.requestPaint() }
        }
        id: haze
        onPaint: {
            const c = getContext("2d")
            c.reset()
            c.scale(width, height)
            const g = c.createRadialGradient(0.5, 0.69, 0.008, 0.5, 0.69, 0.5)
            g.addColorStop(0, Qt.alpha(beam.tone, 0.24))
            g.addColorStop(0.48, Qt.alpha(beam.tone, 0.085))
            g.addColorStop(1, Qt.alpha(beam.tone, 0))
            c.fillStyle = g
            c.fillRect(0, 0, 1, 1)
        }
    }
    Rectangle {
        width: parent.width * 0.78
        height: Math.max(1.45 * beam.unit, 1)
        anchors.horizontalCenter: parent.horizontalCenter
        y: beam.lineY - height/2
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Qt.alpha(beam.tone, 0) }
            GradientStop { position: 0.34; color: beam.tone }
            GradientStop { position: 0.5; color: "#d3f6ff" }
            GradientStop { position: 0.66; color: beam.tone }
            GradientStop { position: 1; color: Qt.alpha(beam.tone, 0) }
        }
    }
    Behavior on opacity { NumberAnimation { duration: 90 } }
}