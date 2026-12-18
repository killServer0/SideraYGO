import QtQuick
import QtQuick.Controls
import "Theme.js" as Theme

Button {
    id: control
    property bool primary: false
    property bool integrated: false
    property bool dangerous: false
    readonly property bool emphasized: primary || highlighted || checked
    implicitHeight: 32
    leftPadding: 12
    rightPadding: 12
    hoverEnabled: true
    background: Rectangle {
        radius: Math.min(height/2,10)
        Behavior on color { ColorAnimation { duration: 100 } }
        color: control.integrated ? "transparent" : !control.enabled ? Theme.buttonDisabled
            : control.dangerous ? (control.down ? Theme.dangerDown : control.hovered ? Theme.dangerHover : Theme.danger)
            : control.emphasized ? (control.down ? Theme.primaryDown : Theme.accent(control.Window.window))
            : control.down ? Theme.buttonDown : control.hovered ? Theme.buttonHover : control.flat ? "transparent" : Theme.button
        border.width: 1
        border.color: control.integrated ? "transparent" : control.dangerous && control.enabled ? (control.activeFocus ? Theme.error : Theme.dangerBorder)
            : control.activeFocus ? Theme.own : control.emphasized || control.flat ? "transparent" : Theme.borderSoft
        Loader {
            active: control.integrated && control.enabled
            anchors.fill: parent; anchors.margins: 1
            sourceComponent: Rectangle {
                id: inset
                radius: height * 0.14
                readonly property color accent: Theme.accent(control.Window.window)
                color: Qt.alpha(accent, control.down ? 0.20 : control.hovered ? 0.09 : 0)
                Rectangle {
                    visible: control.highlighted
                    anchors.fill: parent
                    gradient: Gradient {
                        GradientStop { position: 0; color: "transparent" }
                        GradientStop { position: 1; color: Qt.alpha(inset.accent, 0.16) }
                    }
                    Rectangle {
                        anchors.bottom: parent.bottom; width: parent.width; height: 2
                        color: inset.accent
                    }
                }
            }
        }
    }
    contentItem: Text {
        text: control.text
        font: control.font
        color: !control.enabled ? Theme.disabledText : control.dangerous ? Theme.text : control.emphasized ? Theme.primaryInk : Theme.text
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }
}
