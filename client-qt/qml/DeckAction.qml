import QtQuick
import QtQuick.Controls
import "Theme.js" as Theme

AbstractButton {
    id: action
    required property string symbol
    property bool inToolbar: false
    readonly property bool caption: text.length > 0
    readonly property bool dangerous: symbol === "reset"
    readonly property bool filled: symbol === "save" || symbol === "confirm"
    readonly property bool lit: enabled && (hovered || visualFocus)
    readonly property color accent: dangerous ? Theme.danger : Theme.accent(Window.window)
    readonly property color ink: !enabled ? Theme.disabledText : dangerous ? Theme.danger
        : filled ? Theme.primaryInk : lit ? "white" : Theme.text

    implicitWidth: dangerous ? 72 : inToolbar ? (filled ? 92 : 80) : filled ? 154 : 94
    implicitHeight: dangerous ? 26 : inToolbar ? 34 : 36
    hoverEnabled: true
    Accessible.name: text
    font.pixelSize: dangerous || inToolbar ? 14 : filled ? 17 : 16
    font.weight: filled ? Font.DemiBold : Font.Medium
    font.letterSpacing: filled ? 0.6 : 0.25
    opacity: down ? 0.77 : 1

    // 重置常态只显示红色图标和文字，悬停时才亮起底色。
    function tint(idle, hover) {
        return Qt.alpha(accent, lit ? hover : dangerous ? 0 : idle)
    }

    background: Item {
        DeckGlow {
            visible: action.enabled && action.filled && !action.inToolbar
            x: -width * 0.08; y: -height * 0.18
            width: parent.width * 1.2; height: parent.height * 1.4
            tone: action.accent
            opacity: action.lit ? 0.56 : 0.24
        }
        Rectangle {
            visible: !action.enabled && action.filled
            anchors.fill: parent
            radius: height / 2
            color: "#1d344f"; border.color: "#395169"
        }
        Rectangle {
            visible: action.enabled
            anchors.fill: parent
            radius: height / 2
            border.color: action.filled ? "#e6feff" : action.tint(0.31, 0.61)
            gradient: Gradient {
                GradientStop {
                    position: 0
                    color: action.filled ? (action.lit ? "#f3ffff" : "#cbf8ff") : action.tint(0.085, 0.22)
                }
                GradientStop {
                    position: 0.55
                    color: action.filled ? (action.lit ? "#b2f6ff" : "#95e8fa") : action.tint(0.055, 0.15)
                }
                GradientStop { position: 1; color: action.filled ? "#7accec" : action.tint(0.03, 0.12) }
            }
        }
    }
    contentItem: Item {
        Row {
            anchors.centerIn: parent
            spacing: action.dangerous ? 5 : action.filled ? 9 : 7
            Rectangle {
                id: mark
                readonly property bool disc: action.filled && !action.inToolbar && action.enabled
                anchors.verticalCenter: parent.verticalCenter
                width: action.filled && !action.inToolbar ? 23 : action.dangerous ? 17 : 19
                height: width; radius: width / 2
                color: disc ? "#e8163956" : "transparent"
                ControlIcon {
                    anchors.centerIn: parent
                    width: mark.disc ? 32 : mark.width * 2
                    height: width; scale: 0.5
                    kind: action.symbol
                    ink: mark.disc ? "#c3f8ff" : (action.filled || !action.enabled) ? action.ink : action.accent
                }
            }
            Text {
                visible: action.caption
                anchors.verticalCenter: parent.verticalCenter
                text: action.text; font: action.font; color: action.ink
            }
        }
    }
}
