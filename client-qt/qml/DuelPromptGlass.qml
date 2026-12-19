import QtQuick

AstralGlass {
    id: pane
    radius: 14
    border.color: "#68b6dcfa"
    gradient: Gradient {
        GradientStop { position: 0; color: Qt.alpha("#254562", pane.glass ? 0.95 : 1) }
        GradientStop { position: 0.55; color: Qt.alpha("#152e49", pane.glass ? 0.96 : 1) }
        GradientStop { position: 1; color: Qt.alpha("#0b2038", pane.glass ? 0.97 : 1) }
    }
}
