import QtQuick

Image {
    property int limit: 3
    visible: limit >= 0 && limit < 3
    width: Math.min(21, Math.max(15, Math.round(parent.width * 0.34)))
    height: width
    source: visible ? Qt.resolvedUrl(["art/forbidden.svg", "art/limited.svg", "art/semi-limited.svg"][limit]) : ""
    sourceSize: Qt.size(width, height)
    Accessible.name: visible ? ["禁止", "限制", "准限制"][limit] : ""
}
