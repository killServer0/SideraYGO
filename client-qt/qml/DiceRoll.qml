import QtQuick

Item {
    id: roll
    objectName: "diceRoll"
    required property var event
    readonly property string motion: "dice"
    readonly property bool opponent: event.player === 1
    readonly property real edge: event.values.length > 3 ? 58 : 68
    readonly property real spacing: edge * 1.55
    property real progress: 0
    signal finished()
    width: spacing * event.values.length
    height: edge * 2.8
    opacity: Math.min(1, progress * 14, (1 - progress) * 9)

    NumberAnimation on progress {
        objectName: "diceTimeline"
        from: 0; to: 1; duration: roll.event.duration
        onFinished: roll.finished()
    }
    Repeater {
        model: roll.event.values
        delegate: Item {
            id: die
            required property int index
            required property int modelData
            objectName: "die-" + index
            width: roll.edge; height: width
            // 各骰略微错开落地。三段抛物线的滞空时间随回弹高度递减。
            readonly property real t: Math.min(1, Math.max(0, (roll.progress - index * 0.019) / 0.46))
            function arc(u) { return 4 * u * (1 - u) }
            readonly property real lift: t < 0.6 ? arc(t / 0.6)
                : t < 0.87 ? 0.20 * arc((t - 0.6) / 0.27) : 0.047 * arc((t - 0.87) / 0.13)
            readonly property real spin: (1 - t) * (1 - 0.62 * t)
            x: (index + 0.5) * roll.spacing - width / 2 - spin * width * 0.9
            y: (roll.height - height) / 2

            Canvas {
                anchors.centerIn: parent
                width: die.width * 4; height: die.height * 6
                scale: 0.5
                readonly property real spin: die.spin
                onSpinChanged: requestPaint()
                onPaint: {
                    const ctx = getContext("2d")
                    ctx.reset()
                    ctx.clearRect(0, 0, canvasSize.width, canvasSize.height)
                    const size = canvasSize.width / 2
                    ctx.translate(size, canvasSize.height / 2)
                    ctx.scale(size / 2, size / 2)
                    ctx.save()
                    ctx.translate(0, 1.04)
                    ctx.scale(1.75, 0.44)
                    const shadow = ctx.createRadialGradient(0,0,0,0,0,1)
                    shadow.addColorStop(0, "#010617")
                    shadow.addColorStop(1, "transparent")
                    ctx.fillStyle = shadow
                    ctx.globalAlpha = 0.9 - die.lift * 0.48
                    ctx.fillRect(-1,-1,2,2)
                    ctx.restore()
                    const centerY = canvasSize.height / 2 - die.lift * size * 0.61

                    // 正交投影三个局部轴。相对两面点数之和为 7，始终只画朝向镜头的面。
                    const ax = 0.19 + spin * (7.7 + die.index * 0.63)
                    const ay = -0.22 + spin * (die.index % 2 ? 5.1 : -4.4)
                    const cx = Math.cos(ax), sx = Math.sin(ax), cy = Math.cos(ay), sy = Math.sin(ay)
                    const right = [cy, 0, -sy], down = [sx*sy, cx, sx*cy], front = [cx*sy, -sx, cx*cy]
                    const face = die.modelData
                    const side = [0,3,3,6,1,3,4][face], base = [0,5,1,5,5,6,5][face]
                    function draw(normal, u, v, value) {
                        if (Math.abs(normal[2]) < 0.001) return
                        const sign = normal[2] > 0 ? 1 : -1
                        if (sign < 0) value = 7 - value
                        ctx.save()
                        const half = size / 2
                        ctx.setTransform(half*u[0], half*u[1], half*v[0], half*v[1],
                                         size + half*sign*normal[0], centerY + half*sign*normal[1])
                        const light = Math.abs(normal[2])
                        const glass = ctx.createLinearGradient(-0.75,-1,0.65,1)
                        glass.addColorStop(0, "#ffffff")
                        glass.addColorStop(0.44, roll.opponent ? "#ffe6ef" : "#e3fbff")
                        glass.addColorStop(1, roll.opponent ? "#ff7ba5" : "#60bbff")
                        ctx.beginPath()
                        ctx.roundedRect(-1,-1,2,2,0.19,0.19)
                        ctx.fillStyle = glass
                        ctx.fill()
                        ctx.fillStyle = roll.opponent ? "#680d3e" : "#0e316d"
                        ctx.globalAlpha = (1-light)*0.8
                        ctx.fill()
                        ctx.globalAlpha = 1
                        ctx.lineWidth = 0.046
                        ctx.strokeStyle = roll.opponent ? "#ffc8da" : "#b6eeff"
                        ctx.stroke()
                        ctx.beginPath()
                        ctx.roundedRect(-0.92,-0.92,1.84,1.84,0.16,0.16)
                        ctx.strokeStyle = "#aaffffff"
                        ctx.lineWidth = 0.024
                        ctx.stroke()
                        function pip(x,y) {
                            ctx.beginPath()
                            ctx.arc(x,y,value === 1 ? 0.235 : 0.158,0,Math.PI*2)
                            ctx.fillStyle = roll.opponent ? "#560e35" : "#0b2757"
                            ctx.fill()
                            ctx.strokeStyle = "#bfffffff"
                            ctx.lineWidth = 0.026
                            ctx.stroke()
                        }
                        if (value % 2) pip(0,0)
                        if (value >= 2) { pip(-0.52,-0.52); pip(0.52,0.52) }
                        if (value >= 4) { pip(-0.52,0.52); pip(0.52,-0.52) }
                        if (value === 6) { pip(-0.52,0); pip(0.52,0) }
                        ctx.restore()
                    }
                    draw(right,front,down,side)
                    draw(down,right,front,base)
                    draw(front,right,down,face)
                }
            }
        }
    }
}
