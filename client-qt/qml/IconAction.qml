import QtQuick
import QtQuick.Controls
import "Theme.js" as Theme

AbstractButton {
    id: action
    required property string symbol
    property bool compactCaption: false
    property bool caption: false
    property bool iconAfter: false
    property bool primary: false
    property bool dangerous: false
    property color idleInk: Theme.text
    property string hint: text
    property int iconSize: 19
    readonly property color accent: Theme.accent(Window.window)
    readonly property color ink: !enabled ? Theme.disabledText : primary ? (hovered || visualFocus ? "white" : dangerous ? Theme.opponent : accent)
        : dangerous && hovered ? Theme.flagHover : checked || hovered ? accent : idleInk
    implicitWidth: caption ? label.implicitWidth + iconSize + (compactCaption ? 12 : 30) : 34
    implicitHeight: 34
    hoverEnabled: true
    font.pixelSize: 14
    Accessible.name: text
    ToolTip.visible: hovered && hint.length > 0 && (!caption || hint !== text)
    ToolTip.delay: 320
    ToolTip.text: hint
    background: Rectangle {
        radius: 8
        color: !action.enabled || action.primary ? "transparent"
            : action.down ? Theme.buttonDown : action.checked ? Qt.alpha(action.accent,0.15)
            : action.hovered ? Theme.buttonHover : "transparent"
        border.color: action.visualFocus ? action.accent : "transparent"
        Loader {
            anchors.fill: parent
            active: action.primary
            sourceComponent: GlassAction { control: action; primary: true; dangerous: action.dangerous }
        }
        Behavior on color { ColorAnimation { duration: 90 } }
    }
    contentItem: Item {
        Row {
            anchors.centerIn: parent
            spacing: 7
            layoutDirection: action.iconAfter ? Qt.RightToLeft : Qt.LeftToRight
            Item {
                anchors.verticalCenter: parent.verticalCenter
                width: action.iconSize; height: width
                ControlIcon {
                    anchors.centerIn: parent
                    width: parent.width * 2; height: width; scale: 0.5
                    kind: action.symbol; ink: action.ink
                }
            }
            Text {
                id: label
                visible: action.caption
                anchors.verticalCenter: parent.verticalCenter
                text: action.text; color: action.ink; font: action.font
            }
        }
    }
}
