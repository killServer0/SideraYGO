import QtQuick
import QtQuick.Templates as T
import "Theme.js" as Theme

// 主操作用主题色透光，危险操作用玫红。图标与标题共用同一前景色。
Rectangle {
    id: face
    required property T.AbstractButton control
    property bool primary: false
    property bool dangerous: false
    property bool flat: false
    readonly property color tone: dangerous ? Theme.opponent : Theme.accent(Window.window)
    readonly property bool lit: control.enabled && (control.hovered || control.visualFocus)
    readonly property bool strong: control.enabled && (primary || dangerous)
    readonly property color ink: !control.enabled ? Theme.disabledText
        : lit ? "white" : strong ? tone : Theme.text
    readonly property real strength: !control.enabled ? 0.025 : control.down ? 0.08
        : strong ? (lit ? 0.34 : 0.22) : lit ? 0.16 : 0.065
    radius: Math.min(height / 2, 8)
    visible: !flat || lit || control.down || strong
    border.color: Qt.alpha(tone, !control.enabled ? 0.10 : lit ? 0.94 : strong ? 0.63 : 0.24)
    color: Qt.alpha(Theme.surface(Window.window), Window.window?.appearance?.glass === false ? 1 : 0.68)
    Rectangle {
        anchors.fill: parent; anchors.margins: 1
        radius: Math.max(0, face.radius - 1)
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.alpha(face.tone, face.strength * 1.25) }
            GradientStop { position: 1; color: Qt.alpha(face.tone, face.strength * 0.45) }
        }
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width * 0.76; height: 1
            visible: (face.strong || face.lit) && face.radius < face.height / 2
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 0.5; color: Qt.alpha(face.tone, 0.82) }
                GradientStop { position: 1; color: "transparent" }
            }
        }
    }
}
