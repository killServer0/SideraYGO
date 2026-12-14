import QtQuick
import "Theme.js" as Theme

Rectangle {
    id: badge
    property string text: ""
    property color ink: Theme.number
    property real textSize: 18
    property real horizontalPadding: 7
    property real verticalPadding: 3
    property bool animateChanges:false
    property bool onSleeve: false
    property int faceUpCount: -1
    readonly property bool stacked: onSleeve && faceUpCount >= 0
    onTextChanged:if(animateChanges)digitShift.restart()
    property alias textObjectName: caption.objectName
    readonly property string numberFamily: digits.name
    default property alias content: inner.data
    implicitWidth: Math.max(caption.implicitWidth, inner.childrenRect.width) + horizontalPadding * 2
    implicitHeight: Math.max(caption.implicitHeight + (stacked ? 16 : 0), inner.childrenRect.height) + verticalPadding * 2
    width: implicitWidth
    height: implicitHeight
    radius: 5
    color: onSleeve ? "transparent" : Theme.badge
    border.color: Theme.badgeBorder
    border.width: onSleeve ? 0 : 0.8
    data: [
        FontLoader { id: digits; source: "art/Oxanium.ttf" },
        Text {
            id: caption
            anchors.centerIn: parent
            anchors.verticalCenterOffset: badge.stacked ? -7 : 0
            text: badge.stacked ? badge.text.split(" ")[0] : badge.text
            visible: text.length > 0
            color: badge.onSleeve ? "#eff5ff" : badge.ink
            font.family: digits.name
            font.pixelSize: badge.textSize
            font.weight: badge.onSleeve ? Font.DemiBold : Font.Medium
            style: badge.onSleeve ? Text.Raised : Text.Normal
            styleColor: "#b8000310"
            transform:Translate {id:digitOffset}
        },
        Text {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: 11
            visible: badge.stacked
            text: badge.stacked ? "(" + badge.faceUpCount + ")" : ""
            color: "#c3d4ed"
            font.family: digits.name
            font.pixelSize: 14
            font.weight: Font.DemiBold
        },
        NumberAnimation {id:digitShift;target:digitOffset;property:"y";from:2;to:0;duration:100;easing.type:Easing.OutCubic},
        Item { id: inner; width: childrenRect.width; height: childrenRect.height; anchors.centerIn: parent }
    ]
}
