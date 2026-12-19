import QtQuick
import "Theme.js" as Theme

// 底色、暗部和反射独立于内容，关闭透明时保留边界与文字对比度。
Rectangle {
    id: pane
    property bool floating: false
    property real tintOpacity: floating ? 0.84 : Theme.glassRailOpacity
    readonly property bool glass: Window.window?.appearance?.glass ?? true
    readonly property color surface: Theme.surface(Window.window)
    readonly property color accent: Theme.accent(Window.window)
    readonly property color tint: Qt.tint(Qt.alpha(surface, 1), Qt.alpha(accent, 0.085))
    radius: floating ? 14 : Theme.glassRadius
    border.color: floating ? Qt.alpha(accent, 0.43) : Theme.glassEdge
    gradient: Gradient {
        GradientStop { position: 0; color: Qt.alpha(pane.tint, pane.glass ? pane.tintOpacity : 1) }
        GradientStop { position: 1; color: Qt.alpha(Qt.darker(pane.tint, 1.38), pane.glass ? pane.tintOpacity + 0.09 : 1) }
    }
    Rectangle {
        anchors.fill: parent; anchors.margins: 1
        radius: Math.max(0, pane.radius - 1)
        visible: pane.glass
        gradient: Gradient {
            GradientStop { position: 0; color: pane.floating ? Qt.alpha(pane.accent, 0.16) : "#18e0f5ff" }
            GradientStop { position: Math.min(0.45, 22 / Math.max(1, pane.height)); color: "transparent" }
            GradientStop { position: 1; color: "#0a050f26" }
        }
    }
    Rectangle {
        x: pane.radius; width: Math.max(0, pane.width - 2 * x); height: 1
        visible: pane.glass
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: pane.floating ? 0.38 : 0.12; color: pane.floating ? pane.accent : Theme.glassGlint }
            GradientStop { position: 0.78; color: "transparent" }
        }
    }
}
