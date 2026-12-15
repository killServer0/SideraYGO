import QtQuick

Item {
    id: badge
    required property int attribute
    required property string label
    required property bool selected
    required property bool hovered
    // 由属性位决定色相，局部宣言列表和详情都不依赖选项顺序。
    readonly property color tone: ({
        1: "#aa5929", 2: "#126ad4", 4: "#e02a25", 8: "#109657",
        16: "#eac235", 32: "#822dba", 64: "#d47a0d"
    })[attribute] || "#445575"
    readonly property int diameter: Math.min(width, height)

    Rectangle {
        anchors.centerIn: parent
        width: badge.diameter; height: width; radius: width / 2
        color: badge.selected ? "#ffffff" : badge.hovered ? "#acdfff" : "transparent"
        Canvas {
            id: seal
            anchors.centerIn: parent
            // 以两倍尺寸绘制细弧和星芒，外侧留给选中白圈。
            width: Math.max(0, badge.diameter - 4) * 2
            height: width
            scale: 0.5
            antialiasing: true
            readonly property color tone: badge.tone
            onToneChanged: requestPaint()
            onPaint: {
                const c = getContext("2d")
                c.reset()
                c.scale(width / 100, height / 100)
                const disc = (r, fill) => {
                    c.beginPath()
                    c.arc(50, 50, r, 0, 2 * Math.PI)
                    c.fillStyle = fill
                    c.fill()
                }
                const ring = c.createLinearGradient(24, 4, 76, 96)
                ring.addColorStop(0, "#fff2c7")
                ring.addColorStop(0.29, "#b5956b")
                ring.addColorStop(0.5, "#30436b")
                ring.addColorStop(0.84, "#e5f5ff")
                ring.addColorStop(1, "#7796c2")
                disc(50, ring)
                disc(46.5, "#07142b")
                const gem = c.createRadialGradient(43, 33, 0, 48, 40, 56)
                gem.addColorStop(0, Qt.darker(tone, 2.4))
                gem.addColorStop(0.48, Qt.darker(tone, 1.5))
                gem.addColorStop(0.85, tone)
                gem.addColorStop(1, Qt.lighter(tone, 1.75))
                disc(44, gem)

                // 上缘星轨与单星，给中央的属性字留出完整空间。
                c.beginPath()
                c.moveTo(19, 29)
                c.quadraticCurveTo(50, 5, 81, 29)
                c.strokeStyle = "#c5ffeab8"
                c.lineWidth = 1.8
                c.stroke()
                c.beginPath()
                c.moveTo(50, 3)
                c.lineTo(53, 13)
                c.lineTo(62, 16)
                c.lineTo(53, 19)
                c.lineTo(50, 27)
                c.lineTo(47, 19)
                c.lineTo(38, 16)
                c.lineTo(47, 13)
                c.closePath()
                c.fillStyle = "#fff5d2"
                c.fill()
            }
        }
        Text {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: badge.diameter * 0.055
            text: badge.label
            font.family: "KaiTi"
            font.pixelSize: Math.max(1, Math.round((badge.diameter - 4) * 0.64))
            font.bold: true
            color: "#fffaf0"
            style: Text.Raised
            styleColor: "#b0000920"
        }
        Rectangle {
            objectName: "attributeCheck"
            visible: badge.selected
            anchors.right: parent.right; anchors.bottom: parent.bottom
            anchors.margins: -1
            width: Math.round(badge.diameter * 0.43); height: width; radius: width / 2
            color: "#ffffff"; border.color: "#091730"
            // 用两笔绘制，避免勾号缺字或受系统字体基线影响。
            Item {
                anchors.centerIn: parent
                width: parent.width * 0.32; height: parent.height * 0.54
                rotation: 45
                Rectangle { anchors.right: parent.right; height: parent.height; width: 2; color: "#091730" }
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 2; color: "#091730" }
            }
        }
    }
}
