import QtQuick

UiButton {
    id: control
    property int symbol: 0
    property bool available: true
    enabled: available
    implicitHeight: 75
    padding: 0; leftPadding: 0; rightPadding: 0
    font.family: "Microsoft YaHei UI"
    font.pixelSize: Math.round(Math.min(19, Math.max(15, width * 0.065)))
    font.weight: Font.DemiBold

    // 上端固定在铜杆，按压或悬停只改变书签垂下的长度。
    transform: Scale {
        yScale: control.down ? 0.96 : control.hovered || control.visualFocus ? 1.055 : 1
        Behavior on yScale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
    }
    background: Image {
        source: "art/observatory/bookmark" + control.symbol + ".webp"
        opacity: control.available ? 1 : 0.55
        mipmap: true
    }
    contentItem: Item {
        opacity: control.available ? 1 : 0.55
        Text {
            x: parent.width * 0.10
            width: parent.width * 0.635; height: parent.height * 0.765
            text: control.text.replace("MyCard竞技", "MyCard 竞技")
            font: control.font
            verticalAlignment: Text.AlignVCenter
            color: control.hovered || control.visualFocus ? "#ffffff"
                 : control.symbol === 3 ? "#ffedb8" : "#fff3d9"
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: 12
            elide: Text.ElideRight
        }
    }
}
