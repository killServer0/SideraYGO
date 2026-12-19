import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

AnimatedDialog {
    id: dialog
    objectName: "backCropDialog"
    parent: Overlay.overlay
    modal: true
    title: "调整卡背"
    width: 388
    rightClickEnabled: true
    onRightClicked: reject()
    onClosed: path = ""
    signal changeFile()
    property string path
    property real zoom: 1
    property real panX: 0.5
    property real panY: 0.5
    readonly property color accent: Theme.accent(parent?.Window.window)
    readonly property bool ready: photo.status === Image.Ready

    // 取景参数随本地 URL 一起保存，旧版仅有路径时使用居中铺满。
    function edit(key) {
        const parts = key.split("?crop=")
        const values = (parts[1] || "").split(",").map(Number)
        path = parts[0]
        resetCrop()
        if (values.length === 3 && values[0] >= 1 && values[0] <= 4
                && values[1] >= 0 && values[1] <= 1 && values[2] >= 0 && values[2] <= 1) {
            zoom = values[0]
            panX = values[1]
            panY = values[2]
        }
        if (!visible) open()
    }
    function resultPath() {
        if (zoom === 1 && panX === 0.5 && panY === 0.5) return path
        return path + "?crop=" + [zoom, panX, panY].join(",")
    }
    function resetCrop() {
        zoom = 1
        panX = panY = 0.5
    }
    function fraction(offset, overflow) {
        return overflow > 0.001 ? Math.max(0, Math.min(1, offset / overflow)) : 0.5
    }
    function zoomAt(value, x, y) {
        const next = Math.max(1, Math.min(4, value))
        if (next === zoom) return
        // 滚轮以指针为中心，滑杆以卡背中心为准。
        const ratio = next / zoom
        const u = fraction((x - photo.x) * ratio - x, photo.width * ratio - frame.width)
        const v = fraction((y - photo.y) * ratio - y, photo.height * ratio - frame.height)
        zoom = next
        panX = u
        panY = v
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 12
        Rectangle {
            id: frame
            Layout.alignment: Qt.AlignHCenter
            implicitHeight: Math.min(406, Math.max(200, (dialog.parent?.height ?? 760) - 216))
            implicitWidth: implicitHeight * 354 / 508
            clip: true
            color: Theme.canvas
            Image {
                id: photo
                source: dialog.path ? "image://cardtone/back-edit/" + encodeURIComponent(dialog.path) : ""
                asynchronous: true
                cache: false
                mipmap: true
                readonly property real factor: dialog.ready
                    ? Math.max(frame.width / sourceSize.width, frame.height / sourceSize.height) * dialog.zoom : 1
                width: sourceSize.width * factor
                height: sourceSize.height * factor
                x: (frame.width - width) * dialog.panX
                y: (frame.height - height) * dialog.panY
            }
            Label {
                objectName: "backCropError"
                anchors.centerIn: parent
                visible: photo.status === Image.Error
                text: "无法读取图片，请换一张"
                color: Theme.secondary
            }
            MouseArea {
                objectName: "backCropArea"
                anchors.fill: parent
                enabled: dialog.ready
                cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                property point last
                onPressed: mouse => last = Qt.point(mouse.x, mouse.y)
                onPositionChanged: mouse => {
                    if (!pressed) return
                    dialog.panX = dialog.fraction(last.x - mouse.x - photo.x, photo.width - width)
                    dialog.panY = dialog.fraction(last.y - mouse.y - photo.y, photo.height - height)
                    last = Qt.point(mouse.x, mouse.y)
                }
                onWheel: wheel => dialog.zoomAt(dialog.zoom * Math.pow(1.12, wheel.angleDelta.y / 120), wheel.x, wheel.y)
            }
        }
        RowLayout {
            Layout.fillWidth: true
            enabled: dialog.ready
            spacing: 10
            Label { text: "缩放"; color: Theme.secondary }
            Slider {
                id: slider
                objectName: "backCropZoom"
                Accessible.name: "卡背缩放"
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                from: 1; to: 4; value: dialog.zoom
                onMoved: dialog.zoomAt(value, frame.width / 2, frame.height / 2)
                padding: 0
                background: Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: slider.width; height: 4; radius: 2; color: Theme.border
                    Rectangle {
                        width: slider.visualPosition * parent.width
                        height: parent.height; radius: parent.radius; color: dialog.accent
                    }
                }
                handle: Rectangle {
                    x: slider.visualPosition * (slider.width - width)
                    anchors.verticalCenter: parent.verticalCenter
                    width: 16; height: 16; radius: 8
                    color: slider.pressed ? Theme.text : dialog.accent
                    border.width: 2; border.color: Theme.primaryInk
                }
            }
            Label {
                Layout.preferredWidth: 46; horizontalAlignment: Text.AlignRight
                text: Math.round(dialog.zoom * 100) + "%"; color: dialog.accent
            }
            IconAction {
                objectName: "backCropReset"
                symbol: "reset"; text: "重置取景"
                onClicked: dialog.resetCrop()
            }
        }
        RowLayout {
            Layout.fillWidth: true
            IconAction {
                symbol: "import"; caption: true; text: "换图"
                onClicked: dialog.changeFile()
            }
            Item { Layout.fillWidth: true }
            IconAction {
                objectName: "backCropCancel"
                symbol: "close"; caption: true; text: "取消"
                onClicked: dialog.reject()
            }
            IconAction {
                objectName: "backCropApply"
                symbol: "confirm"; caption: true; text: "应用"; primary: true
                enabled: dialog.ready
                onClicked: dialog.accept()
            }
        }
    }
}
