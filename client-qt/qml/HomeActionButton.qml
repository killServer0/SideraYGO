import QtQuick
import "Theme.js" as Theme

UiButton {
    id: control
    property int symbol: 0
    readonly property color accent: ["#80ebff", "#c4b3ff", "#89bbff", "#ffd08a"][symbol]
    // 开合卡盒时由父容器统一淡入淡出，临时禁止输入不改变按钮材质。
    property bool available: true
    enabled: available
    implicitHeight: 89
    padding: 0; leftPadding: 0; rightPadding: 0
    font.family: "Microsoft YaHei UI"
    font.pixelSize: 20
    font.bold: true
    background: Rectangle {
        radius: 15
        opacity: control.available ? 1 : 0.5
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop {
                position: 0
                color: control.down ? "#0a162b" : control.hovered ? "#203955" : "#fb102039"
                Behavior on color { ColorAnimation { duration: 120 } }
            }
            GradientStop {
                position: 1
                color: Qt.tint("#112139", Qt.alpha(control.accent, control.hovered ? 0.42 : 0.29))
                Behavior on color { ColorAnimation { duration: 120 } }
            }
        }
        border.color: Qt.alpha(control.accent, control.visualFocus || control.hovered ? 1 : 0.52)
        Canvas {
            anchors.fill: parent
            visible: control.Window.window?.appearance?.light ?? true
            onPaint: {
                const c = getContext("2d")
                c.reset()
                // 星轨限制在图标一侧，避免穿过标题。
                const w = width * 0.81, h = height * 0.81
                c.scale(1 / 0.81, 1 / 0.81)
                c.beginPath()
                c.roundedRect(1, 1, w - 2, h - 2, 11, 11)
                c.clip()
                const glow = c.createRadialGradient(w - 38, h / 2, 1, w - 38, h / 2, 68)
                glow.addColorStop(0, Qt.alpha(control.accent, 0.27))
                glow.addColorStop(1, Qt.alpha(control.accent, 0))
                c.fillStyle = glow
                c.fillRect(0, 0, w, h)
                for (let i = 1; i < 59; ++i) {
                    c.fillStyle = Qt.alpha(control.accent, 0.2 + 0.5 * (i % 9) / 9)
                    c.beginPath()
                    c.arc(w - 5 - i * 79 % 72, 6 + i * 29 % 57, i % 5 === 1 ? 0.85 : 0.45, 0, 2 * Math.PI)
                    c.fill()
                }
                c.translate(w - 32, h / 2)
                c.rotate(-0.78)
                for (let i = 0; i < 2; ++i) {
                    c.beginPath()
                    c.ellipse(-54 + i * 4, -18 + i * 4, 108 - i * 8, 36 - i * 6)
                    c.lineWidth = i ? 0.5 : 1
                    c.strokeStyle = Qt.alpha(control.accent, i ? 0.24 : 0.46)
                    c.stroke()
                }
            }
        }
    }
    contentItem: Item {
        Column {
            x: 18; spacing: 5
            anchors.verticalCenter: parent.verticalCenter
            opacity: control.available ? 1 : 0.5
            FontLoader { id: brand; source: "art/Oxanium.ttf" }
            Text {
                text: ["PRACTICE", "CUSTOM HAND", "ROOM", "MYCARD"][control.symbol]
                font.family: brand.name; font.pixelSize: 12; font.letterSpacing: 1.85; font.bold: true
                color: control.accent
            }
            Text { text: control.text; font: control.font; color: Theme.text }
        }
        HomeIcon {
            anchors.right: parent.right; anchors.rightMargin: 17
            anchors.verticalCenter: parent.verticalCenter
            glyph: control.symbol; width: 53; ink: control.accent
            opacity: control.available ? 1 : 0.5
        }
    }
}
