import QtQuick
import QtQuick.Controls
import "Theme.js" as Theme

Button {
    id: controlButton
    property bool primary: false
    property bool dangerous: false
    property bool outlined: false
    readonly property bool emphasized: primary || highlighted || checked
    implicitHeight: 32
    leftPadding: 12
    rightPadding: 12
    hoverEnabled: true
    readonly property color labelInk: background instanceof GlassAction ? background.ink
        : !enabled ? Theme.disabledText : emphasized ? Theme.primaryInk : Theme.text
    background: GlassAction {
        control: controlButton
        primary: controlButton.emphasized
        dangerous: controlButton.dangerous
        outlined: controlButton.outlined
    }
    contentItem: Text {
        text: controlButton.text
        font: controlButton.font
        color: controlButton.labelInk
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }
}
