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
    background: Rectangle {
        visible: button.showFace
        radius: 8
        border.color: button.hovered ? "#b5eaff" : button.primary ? "#8cd8efff" : "#5596c2e0"
        gradient: Gradient {
            GradientStop { position: 0; color: button.primary ? (button.hovered ? "#dcf7ff" : "#beecff")
                : button.hovered || button.highlighted ? "#415f80" : "#342d5375" }
            GradientStop { position: 1; color: button.primary ? "#89cfe9" : "#550a1f36" }
        }
        opacity: button.down ? 0.78 : 1
    }
    contentItem: Text {
        text: button.text
        textFormat: Text.PlainText
        font: button.font
        color: button.primary ? "#102d43" : Theme.text
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        wrapMode: Text.Wrap
    }
}
