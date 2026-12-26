import QtQuick
import "Theme.js" as Theme

Rectangle {
    id: rule
    property color tone: Theme.own
    property real strength: 0.4
    property real mid: 0.5
    height: 1
    gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0; color: Qt.alpha(rule.tone, rule.strength * 0.14) }
        GradientStop { position: rule.mid; color: Qt.alpha(rule.tone, rule.strength) }
        GradientStop { position: 1; color: Qt.alpha(rule.tone, rule.strength * 0.08) }
    }
}
