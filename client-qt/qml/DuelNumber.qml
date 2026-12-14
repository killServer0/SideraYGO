import QtQuick

// 连锁按阵营显示编号，回合计数保留独立的刻度盘。
Item {
    id: badge
    required property int number
    property bool turnCounter: false
    property color accent: "#b1f4ed"
    height: width
    FontLoader { id: digits; source: "art/Oxanium.ttf" }
    Rectangle {
        visible:badge.turnCounter
        anchors.fill: parent
        radius: width/2
        color: "#eb142030"
        border.width: Math.max(1, width*0.023)
        border.color: badge.accent
    }
    Canvas {
        visible:badge.turnCounter
        anchors.fill: parent
        antialiasing: true
        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            ctx.translate(width/2, height/2)
            ctx.scale(width/100, height/100)
            ctx.strokeStyle = badge.accent
            for (let i=0; i<24; ++i) {
                ctx.lineWidth = i%6 ? 1 : 3
                ctx.beginPath()
                ctx.moveTo(0, 46); ctx.lineTo(0, i%6 ? 43 : 39); ctx.stroke()
                ctx.rotate(Math.PI/12)
            }
        }
    }
    Text {
        objectName: "duelNumberText"
        anchors.centerIn: parent
        anchors.verticalCenterOffset: badge.width*0.04
        width: parent.width*(badge.turnCounter?0.73:1)
        horizontalAlignment: Text.AlignHCenter
        text: badge.turnCounter ? String(badge.number) : String(badge.number).padStart(2,"0")
        font.family: digits.name; font.weight: Font.ExtraBold
        font.pixelSize: badge.width*0.87
        fontSizeMode: Text.HorizontalFit; minimumPixelSize: 8
        color: badge.turnCounter ? "#f5fffd" : badge.accent
        style: Text.Outline; styleColor: "#0a111b"
    }
}
