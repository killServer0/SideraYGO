import QtQuick

Item {
    id: frame
    clip: true
    property var view: null
    property alias source: photo.source
    property alias cache: photo.cache
    property alias mipmap: photo.mipmap
    readonly property alias status: photo.status
    readonly property alias fillMode: photo.fillMode
    readonly property alias image: photo

    Image {
        id: photo
        asynchronous: true
        autoTransform: true
        fillMode: Image.PreserveAspectCrop
        // 位置按溢出部分的比例保存。预览与全屏显示共用这套坐标，缩放窗口不重新解码。
        readonly property real factor: status === Image.Ready
            ? Math.max(frame.width / implicitWidth, frame.height / implicitHeight) * (frame.view?.zoom ?? 1) : 1
        width: implicitWidth * factor
        height: implicitHeight * factor
        x: (frame.width - width) * (frame.view?.panX ?? 0.5)
        y: (frame.height - height) * (frame.view?.panY ?? 0.5)
    }
}
