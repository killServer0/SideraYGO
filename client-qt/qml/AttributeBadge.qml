import QtQuick
import "AttributeArt.js" as Art

Item {
    id: badge
    required property int attribute
    required property string label
    required property bool selected
    required property bool hovered
    readonly property real diameter: Math.min(width, height)
    Accessible.name: label
    onAttributeChanged: seal.requestPaint()

    Canvas {
        id: seal
        anchors.centerIn: parent
        width: Math.ceil(badge.diameter * Screen.devicePixelRatio)
        height: width
        scale: width > 0 ? badge.diameter / width : 1
        antialiasing: true
        smooth: true
        onVisibleChanged: if (visible) requestPaint()
        onWidthChanged: requestPaint()
        onPaint: Art.paint(getContext("2d"), badge.attribute, width)
    }

    Rectangle {
        anchors.centerIn: parent
        width: badge.diameter; height: width; radius: width / 2
        visible: badge.selected || badge.hovered
        color: "transparent"
        border.width: badge.selected ? 2 : 1
        border.color: badge.selected ? "#ffffff" : "#acdfff"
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
