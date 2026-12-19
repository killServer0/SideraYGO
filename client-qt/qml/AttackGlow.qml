import QtQuick

// 可攻击时只给两侧补光，保留卡面、攻守和其他高亮的可读性。
Item {
    id: glow
    property real progress: 0
    NumberAnimation on progress {
        from: 0; to: 1; duration: 1440; loops: Animation.Infinite; running: glow.visible
    }
    Repeater {
        model: 2
        delegate: Item {
            id: edge
            required property int index
            x: index ? glow.width : 0
            height: glow.height
            transform: Scale { xScale: index ? 1 : -1 }

            // 静态底光只绘一次，运动的光丝交给场景图合成。
            Canvas {
                x: -5; width: 24; height: parent.height
                opacity: 0.85 + 0.15*Math.sin(glow.progress*2*Math.PI)
                onPaint: {
                    const c=getContext("2d")
                    c.reset()
                    c.translate(6,height/2)
                    c.scale(1,height/36)
                    const g=c.createRadialGradient(0,0,0,0,0,18)
                    g.addColorStop(0,"#fff2b4")
                    g.addColorStop(0.18,"#f0ffbd45")
                    g.addColorStop(0.48,"#9fff8d24")
                    g.addColorStop(1,"#00f79023")
                    c.fillStyle=g
                    c.fillRect(-6,-18,24,36)
                }
            }
            Rectangle {
                x: 1; width: 1.6; height: parent.height
                gradient: Gradient {
                    GradientStop { position: 0; color: "#00ffba53" }
                    GradientStop { position: 0.44; color: "#fffcda" }
                    GradientStop { position: 0.72; color: "#dfffd078" }
                    GradientStop { position: 1; color: "#00ffba53" }
                }
            }
            Repeater {
                model: 4
                delegate: Rectangle {
                    required property int index
                    readonly property real phase: (glow.progress+index*0.28+edge.index*0.13)%1
                    readonly property real lift: phase*(0.58+0.42*phase)
                    width: index%2 ? 1.3 : 2.1
                    height: (index%2 ? 0.15 : 0.29)*glow.height
                    x: 2+index*1.7+4*Math.sin(Math.PI*lift)
                    y: (glow.height-height)*(1-lift)
                    rotation: 7-14*lift
                    opacity: Math.sin(Math.PI*phase)
                    gradient: Gradient {
                        GradientStop { position: 0; color: "#00ffe29b" }
                        GradientStop { position: 0.16; color: "#fffcee" }
                        GradientStop { position: 0.32; color: "#ffe399" }
                        GradientStop { position: 1; color: "#00ffad36" }
                    }
                }
            }
        }
    }
}
