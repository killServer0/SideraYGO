import QtQuick
import "Theme.js" as Theme

Rectangle {
    property bool invalid: false
    readonly property color accent: Theme.accent(Window.window)
    radius: 8
    color: Qt.alpha(Qt.darker(Theme.surface(Window.window), 1.55), Window.window?.appearance?.glass === false ? 1 : 0.68)
    border.color: invalid ? Theme.error : parent.activeFocus ? accent : Qt.alpha(accent, parent.hovered ? 0.46 : 0.21)
}
