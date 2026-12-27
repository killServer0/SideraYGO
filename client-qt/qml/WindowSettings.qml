import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

ColumnLayout {
    id: page
    objectName: "windowSettings"
    required property var host
    readonly property var display: host?.windowDisplay ?? null
    readonly property real ratio: display?.ratio ?? 1
    readonly property bool full: host?.visibility === Window.FullScreen
    readonly property color accent: Theme.accent(host)
    readonly property int pixelWidth: Math.round((host?.width ?? 0) * ratio)
    readonly property int pixelHeight: Math.round((host?.height ?? 0) * ratio)
    property bool custom: false
    spacing: 16
    function fits(w,h) {
        if (!display || !(w > 0 && h > 0)) return false
        const x = Math.round(w / ratio), y = Math.round(h / ratio)
        return x >= display.minimum.width && x <= display.usable.width
            && y >= display.minimum.height && y <= display.usable.height
    }
    function choices() {
        if (!display || !host.screen) return []
        const w = display.usable.width * ratio, h = display.usable.height * ratio
        const list = []
        function add(x,y) {
            if (!fits(x,y) || list.some(v => v.w === x && v.h === y)) return
            list.push({w:x,h:y})
        }
        const aspect = host.screen.width / host.screen.height
        const common = [[1280,720],[1366,768],[1440,900],[1600,900],[1920,1080],[1920,1200],
                        [2048,1152],[2560,1080],[2560,1440],[2560,1600],[2880,1620],[3200,1800],[3440,1440]]
        // 先保留接近屏幕比例的常用尺寸，再按实际空间补齐小屏、竖屏和超宽屏选项。
        for (const [x,y] of common)
            if (Math.abs(x/y/aspect - 1) < 0.08) add(x,y)
        for (const scale of [0.96,0.88,0.8,0.72,0.64]) {
            if (list.length >= 5) break
            const height = Math.min(w/aspect,h) * scale
            add(Math.floor(height * aspect / 2)*2, Math.floor(height / 2)*2)
        }
        for (const [x,y] of common) {
            if (list.length >= 5) break
            add(x,y)
        }
        if (!list.length) add(Math.floor(w*0.96),Math.floor(h*0.96))
        list.sort((a,b) => a.w-b.w || a.h-b.h)
        if (list.length <= 5) return list
        return [0,1,2,3,4].map(i => list[Math.round(i*(list.length-1)/4)])
    }
    readonly property var presets: choices()
    onFullChanged: custom = false
    onVisibleChanged: if (!visible) custom = false
    RowLayout {
        Layout.fillWidth: true
        Layout.rightMargin: 34
        Label { text: "显示模式"; font.pixelSize: 16; font.bold: true }
        Item { Layout.fillWidth: true }
        Label { text: "F11   切换全屏"; font.pixelSize: 13; color: Theme.muted }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 14
        Repeater {
            model: ["窗口化","无边框全屏"]
            AbstractButton {
                id: mode
                required property int index
                required property string modelData
                objectName: index ? "displayFullScreen" : "displayWindowed"
                text: modelData
                checked: page.full === (index === 1)
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                implicitHeight: 150
                onClicked: page.display.setFullScreen(index === 1)
                background: Item {}
                contentItem: ColumnLayout {
                    spacing: 9
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        color: Theme.input
                        border.color: mode.checked || mode.hovered ? page.accent : Theme.border
                        radius: 5
                        Item {
                            anchors.centerIn: parent
                            width: mode.index ? parent.width-10 : parent.width*0.68
                            height: mode.index ? parent.height-10 : parent.height*0.72
                            Image { anchors.fill: parent; source:"art/astral.jpg"; fillMode:Image.PreserveAspectCrop; clip:true }
                            Rectangle {
                                visible: !mode.index
                                width: parent.width
                                height: 10
                                color:"#44567a"
                                Row {
                                    anchors.right: parent.right; anchors.rightMargin: 5
                                    y: 3; spacing: 4
                                    Repeater { model: 3; Rectangle { width: 4; height: 4; radius: 2; color:Theme.secondary } }
                                }
                            }
                        }
                    }
                    Label {
                        Layout.alignment: Qt.AlignHCenter
                        text: mode.text; font.pixelSize: 15
                        color: mode.checked ? page.accent : Theme.text
                    }
                }
            }
        }
    }
    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.border; Layout.topMargin: 5; Layout.bottomMargin: 5 }
    RowLayout {
        Layout.fillWidth: true
        Label { text: page.full ? "屏幕分辨率" : "窗口分辨率"; font.pixelSize: 16; font.bold: true }
        Item { Layout.fillWidth: true }
        Label {
            objectName: "displayResolution"
            text: page.pixelWidth + " × " + page.pixelHeight
            color: page.accent
            font.pixelSize: 16
        }
    }
    GridLayout {
        visible: !page.full
        Layout.fillWidth: true
        columns: Math.min(3,page.presets.length + 1)
        columnSpacing: 14
        rowSpacing: 10
        Repeater {
            model: page.presets.concat([null])
            AbstractButton {
                id: option
                required property var modelData
                required property int index
                objectName: modelData ? "displaySize-" + index : "displayCustom"
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                implicitHeight: 43
                text: modelData ? modelData.w + " × " + modelData.h : "自定义"
                checked: modelData ? !page.custom && Math.round(modelData.w/page.ratio) === page.host.width
                    && Math.round(modelData.h/page.ratio) === page.host.height : page.custom
                onClicked: {
                    if (modelData) {
                        page.custom = false
                        page.display.resizePixels(modelData.w,modelData.h)
                    } else {
                        wide.text = String(page.pixelWidth)
                        high.text = String(page.pixelHeight)
                        page.custom = !page.custom
                        if (page.custom) wide.forceActiveFocus()
                    }
                }
                background: Rectangle {
                    radius: 5
                    color: option.checked ? Qt.alpha(page.accent,0.16) : option.hovered ? Theme.buttonHover : Theme.input
                }
                contentItem: Item {
                    Label {
                        anchors.centerIn: parent
                        text: option.text
                        color: option.checked ? page.accent : Theme.text
                        font.pixelSize: 15
                    }
                    ControlIcon {
                        visible: option.checked
                        kind:"confirm"; ink: page.accent
                        anchors.right: parent.right; anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        width: 16; height: 16
                    }
                }
            }
        }
    }
    component Dimension: TextField {
        Layout.preferredWidth: 92
        font.pixelSize: 15
        horizontalAlignment: TextInput.AlignHCenter
        validator: IntValidator { bottom: 1; top: 99999 }
        selectByMouse: true
        background: GlassInput {}
        onAccepted: if (apply.enabled) apply.clicked()
    }
    RowLayout {
        visible: page.custom && !page.full
        Layout.fillWidth: true
        Dimension { id: wide; objectName:"displayWidth"; Accessible.name:"宽度" }
        Label { text:"×"; color: Theme.secondary }
        Dimension { id: high; objectName:"displayHeight"; Accessible.name:"高度" }
        Label {
            Layout.fillWidth: true
            visible: !apply.enabled
            text: "尺寸超出可用范围"
            color: Theme.error
        }
        Item { Layout.fillWidth: true }
        UiButton {
            id: apply
            objectName: "applyDisplaySize"
            text: "应用"; primary: true
            enabled: page.fits(Number(wide.text), Number(high.text))
            onClicked: if (page.display.resizePixels(Number(wide.text), Number(high.text))) page.custom = false
        }
    }
    Item { Layout.fillHeight: true }
}
