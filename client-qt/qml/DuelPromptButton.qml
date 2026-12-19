import QtQuick
import QtQuick.Controls
import "Theme.js" as Theme

UiButton {
    id: button
    property bool showFace: true
    implicitHeight: 46
    font.pixelSize: 18
    font.weight: Font.DemiBold
    focusPolicy: Qt.NoFocus
    leftPadding: 6
    rightPadding: 6
    property real beamInset: 3
    background: ActionBeam {
        visible: button.showFace
        inset: button.beamInset
        tone: button.primary || button.highlighted || button.hovered ? "#83ddff" : "#bbd5ed"
        opacity: !button.enabled ? 0.18 : button.down ? 0.45
            : button.primary || button.highlighted || button.hovered ? 1 : 0.6
    }
    contentItem: Text {
        text: button.text
        textFormat: Text.PlainText
        font: button.font
        color: !button.enabled ? Theme.disabledText : button.hovered || button.down ? "#ffffff"
            : button.primary || button.highlighted ? "#9ce6ff" : "#cadcee"
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        wrapMode: Text.Wrap
    }
}
