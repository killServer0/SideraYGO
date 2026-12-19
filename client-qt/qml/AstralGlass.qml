import QtQuick
import "Theme.js" as Theme

// 透明度只作用于底板，关闭透明时保留边界与文字对比度。
Rectangle {
    id: pane
    property bool floating: false
    property real tintOpacity: floating ? 0.92 : Theme.glassRailOpacity
    readonly property bool glass: Window.window?.appearance?.glass ?? true
    readonly property color surface: Theme.surface(Window.window)
    readonly property color accent: Theme.accent(Window.window)
    radius: floating ? Theme.glassRadius : 6
    color: Qt.alpha(Qt.tint(Qt.alpha(surface, 1), Qt.alpha(accent, 0.036)), glass ? tintOpacity : 1)
    border.color: Qt.alpha(accent, floating ? 0.12 : 0.075)
}
