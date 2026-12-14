import QtQuick

Item {
    id: badge
    required property int attribute
    required property string label
    required property bool selected
    required property bool hovered
    // 按卡片的属性位取色，宣言时即使只给出部分属性也沿用同一套卡面配色。
    readonly property color tone: ({
        1: "#995629", 2: "#1665c4", 4: "#d12c24", 8: "#138346",
        16: "#f5d532", 32: "#642a93", 64: "#bd770e"
    })[attribute] || "#445575"
    readonly property int diameter: Math.min(width, height)
    readonly property bool light: attribute === 16

    Rectangle {
        anchors.centerIn: parent
        width: badge.diameter; height: width; radius: width / 2
        color: badge.selected ? "#ffffff" : badge.hovered ? "#d3eaff" : "transparent"
        Rectangle {
            anchors.fill: parent; anchors.margins: 2
            radius: width / 2
            border.color: badge.selected ? "#0a1630" : Qt.lighter(badge.tone, 1.55)
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.lighter(badge.tone, 1.50) }
                GradientStop { position: 0.45; color: badge.tone }
                GradientStop { position: 1; color: Qt.darker(badge.tone, 1.5) }
            }
            Text {
                anchors.centerIn: parent
                text: badge.label
                font.pixelSize: Math.round(badge.diameter * 0.45)
                font.bold: true
                color: badge.light ? "#493000" : "#ffffff"
                style: Text.Raised
                styleColor: badge.light ? "#80fff0ab" : "#90000000"
            }
        }
        Rectangle {
            objectName: "attributeCheck"
            visible: badge.selected
            anchors.right: parent.right; anchors.bottom: parent.bottom
            anchors.margins: -1
            width: Math.round(badge.diameter * 0.43); height: width; radius: width / 2
            color: "#ffffff"; border.color: "#091730"
            // 用两笔绘制，避免勾号缺字或受系统字体基线影响。
            Item {
                anchors.centerIn: parent
                width: parent.width * 0.32; height: parent.height * 0.54
                rotation: 45
                Rectangle { anchors.right: parent.right; height: parent.height; width: 2; color: "#091730" }
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 2; color: "#091730" }
            }
        }
    }
}
