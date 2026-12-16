import QtQuick
import "Theme.js" as Theme

// 右键图案只说明操作，鼠标事件由牌桌或弹窗统一处理。
Text {
    id: label
    property bool showMouse: true
    property color mouseColor: "#ffd47b"
    property real mouseOpacity: 0.82
    leftPadding: showMouse ? 19 : 0
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
    elide: Text.ElideRight
    color: Theme.secondary
    font.pixelSize: 14
    font.weight: Font.DemiBold
    style: Text.Raised
    styleColor: "#040d1c"
    Canvas {
        opacity:label.mouseOpacity
        objectName:"rightClickHint"
        visible:label.showMouse
        onVisibleChanged:if(visible)requestPaint()
        width:14;height:18
        anchors.verticalCenter:parent.verticalCenter
        x:Math.round((parent.width-parent.contentWidth-19)/2)
        onPaint:{
            const c=getContext("2d")
            c.reset()
            c.strokeStyle="#eaf4ff";c.lineWidth=1.25
            c.beginPath()
            c.roundedRect(1,1,12,16,5.5,5.5)
            c.stroke()
            c.fillStyle=label.mouseColor;c.beginPath()
            c.moveTo(7.5,1);c.quadraticCurveTo(13,1,13,7)
            c.lineTo(7.5,7);c.closePath();c.fill()
            c.beginPath();c.moveTo(1,7.5);c.lineTo(13,7.5)
            c.moveTo(7,1);c.lineTo(7,7.5);c.stroke()
        }
    }
}
