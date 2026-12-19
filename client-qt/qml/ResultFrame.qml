import QtQuick

// 结算与录像共用一块深色玻璃。只有整场结算在上沿展开徽记。
Item {
    id: frame
    required property color accent
    property bool finale: false
    readonly property bool glass: Window.window?.appearance?.glass ?? true
    Rectangle {
        anchors.fill: parent
        radius: 15
        color: frame.glass ? "#f20a152a" : "#0a152a"
        border.color: Qt.alpha(frame.accent, 0.42)
        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: 14
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.alpha(frame.accent, 0.12) }
                GradientStop { position: 0.50; color: "#142e517f" }
                GradientStop { position: 1; color: "#45050917" }
            }
        }
    }
    Canvas {
        id: light
        anchors.fill: parent
        anchors.topMargin: frame.finale ? -38 : -12
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onVisibleChanged: if (visible) requestPaint()
        Connections {
            target: frame
            function onAccentChanged() { light.requestPaint() }
            function onFinaleChanged() { light.requestPaint() }
        }
        onPaint: {
            if (width < 2 || height < 2) return
            const c = getContext("2d"), ink = frame.accent, w = width / 2
            c.reset()
            c.translate(w, -anchors.topMargin)
            function glow(rx, ry, strength) {
                c.save()
                c.scale(rx, ry)
                const g = c.createRadialGradient(0,0,0,0,0,1)
                g.addColorStop(0, Qt.alpha(ink, strength))
                g.addColorStop(1, Qt.alpha(ink, 0))
                c.fillStyle = g
                c.fillRect(-1,-1,2,2)
                c.restore()
            }
            // 上沿高光延伸至面板外，面内只留一束柔和的顶光。
            c.save()
            c.beginPath()
            c.rect(-w,0,2*w,height)
            c.clip()
            glow(w*0.94,Math.min(156,height),frame.finale ? 0.23 : 0.12)
            c.restore()
            glow(w*0.76,10,0.38)
            const edge = c.createLinearGradient(-w,0,w,0)
            edge.addColorStop(0,Qt.alpha(ink,0))
            edge.addColorStop(0.36,ink)
            edge.addColorStop(0.5,"#ffffff")
            edge.addColorStop(0.64,ink)
            edge.addColorStop(1,Qt.alpha(ink,0))
            c.fillStyle = edge
            c.fillRect(-w+12,-0.5,2*w-24,1.5)
            if (!frame.finale) return

            // 两翼由三片渐短的折面组成，中央晶体上下有不同的反光。
            function facet(points, fill) {
                c.beginPath()
                c.moveTo(points[0],points[1])
                for (let i=2; i<points.length; i+=2) c.lineTo(points[i],points[i+1])
                c.closePath()
                c.fillStyle=fill
                c.fill()
            }
            glow(84,37,0.64)
            for (let side=0; side<2; ++side) {
                c.save()
                if (side) c.scale(-1,1)
                const metal = c.createLinearGradient(12,0,115,0)
                metal.addColorStop(0,Qt.lighter(ink,1.18))
                metal.addColorStop(0.46,ink)
                metal.addColorStop(1,Qt.alpha(ink,0.2))
                facet([16,-9, 119,-18, 94,-6, 83,-4, 27,9],"#a308162c")
                for (let i=0; i<3; ++i) {
                    const x=22-i*6, y=-7+i*10, reach=116-i*29
                    facet([x,y, reach,y-9, reach-18,y-1, x+5,y+5],metal)
                    facet([x+5,y+5, reach-18,y-1, x+12,y+7],Qt.alpha(ink,0.31))
                }
                facet([0,-25, 21,0, 0,28],"#101e32")
                facet([0,-22, 18,0, 0,24],ink)
                facet([0,-19, 14,0, 0,19],"#273349")
                facet([0,-16, 10,0, 0,3],side ? ink : "#fffaf1")
                facet([0,3, 10,0, 0,16],side ? Qt.darker(ink,1.75) : ink)
                c.restore()
            }
        }
    }
    // 只在出现时沿上沿扫过一次，不持续重绘画布。
    Rectangle {
        id: glint
        width: parent.width*0.34
        height: 2
        y: -0.5
        opacity: 0
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 0.5; color: "#ffffff" }
            GradientStop { position: 1; color: "transparent" }
        }
        ParallelAnimation {
            running: frame.finale && frame.visible
            NumberAnimation { target: glint; property: "x"; from: 0; to: frame.width*0.66; duration: 760; easing.type: Easing.InOutSine }
            SequentialAnimation {
                NumberAnimation { target: glint; property: "opacity"; from: 0; to: 1; duration: 300 }
                NumberAnimation { target: glint; property: "opacity"; to: 0; duration: 460 }
            }
        }
    }
}
