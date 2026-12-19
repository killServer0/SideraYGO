import QtQuick
import QtQuick.Controls
import "Theme.js" as Theme

Rectangle {
    id: field
    property bool invalid: false
    readonly property color accent: Theme.accent(Window.window)
    color: "transparent"
    Rectangle {
        anchors.bottom: parent.bottom
        width: parent.width
        height: field.parent?.activeFocus || field.invalid ? 1.5 : 1
        color: field.invalid ? Theme.opponent : field.parent?.activeFocus ? field.accent
            : Qt.alpha(field.accent, field.parent?.hovered ? 0.66 : 0.36)
        Behavior on color { ColorAnimation { duration: 90 } }
    }

    component ChoiceRow: ItemDelegate {
        required property ComboBox owner
        required property int index
        id: option
        width: owner.width
        text: owner.textAt(index)
        highlighted: owner.highlightedIndex === index
        contentItem: Label {
            text: option.text
            color: option.owner.currentIndex === option.index ? Theme.accent(Window.window) : Theme.text
            elide: Text.ElideRight
            verticalAlignment: Text.AlignVCenter
        }
        background: Rectangle {
            color: option.highlighted ? Theme.buttonHover : "transparent"
            Rectangle {
                visible: option.owner.currentIndex === option.index
                width: 2; height: parent.height; color: Theme.accent(Window.window)
            }
        }
    }
}
