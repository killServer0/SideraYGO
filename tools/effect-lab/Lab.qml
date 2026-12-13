import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtCore

ApplicationWindow {
    id: lab
    visible: true
    title: "Sidera · 流光实验室"
    width: 1000; height: 680
    minimumWidth: 960; minimumHeight: 670
    color: "#101620"
    Material.theme: Material.Dark
    Material.accent: "#72dbff"
    readonly property bool hardware: page.GraphicsInfo.api !== GraphicsInfo.Software && page.GraphicsInfo.api !== GraphicsInfo.Unknown
    readonly property var args: Qt.application.arguments.slice(Qt.application.arguments.indexOf("--") + 1)
    readonly property bool capture: args[args.length - 1].endsWith(".png")
    readonly property var names: ["A   极简", "B   柔光", "C   能量", "D   星尘"]
    readonly property var defaults: [
        {core:2, halo:0, power:95, tail:22, wave:0, dust:0, tint:"#90eaff"},
        {core:4, halo:18, power:120, tail:32, wave:0, dust:0, tint:"#42baff"},
        {core:5, halo:12, power:145, tail:42, wave:9, dust:0, tint:"#628aff"},
        {core:3, halo:9, power:120, tail:35, wave:2, dust:32, tint:"#76deff"}
    ]
    property var variants: defaults.slice()
    property int selected: 1
    readonly property var current: variants[selected]
    property real phase: .17
    property bool playing: !capture
    property url artwork
    Settings {
        id: saved
        location: Qt.resolvedUrl("file:///" + lab.args[lab.args.length - (lab.capture ? 2 : 1)].replace(/\\/g, "/"))
        property string history: "[]"
    }
    function replace(value) {
        let copy = variants.slice()
        copy[selected] = value
        variants = copy
    }
    function adjust(key, value) {
        let next = Object.assign({}, current)
        next[key] = value
        replace(next)
    }
    function saveVariant() {
        const list = capture ? [] : JSON.parse(saved.history)
        list.unshift({label: names[selected] + "  " + Qt.formatDateTime(new Date(), "MM/dd hh:mm:ss"), params:current})
        saved.history = JSON.stringify(list)
        saved.sync()
        historyBox.currentIndex = 0
    }
    function loadVariant() {
        replace(historyBox.model[historyBox.currentIndex].params)
    }
    FrameAnimation {
        running: lab.playing
        onTriggered: lab.phase = (lab.phase + frameTime * speed.currentValue / 1.9) % 1
    }
    component Caption: Text {
        color: "#b2c3d7"
        font.pixelSize: 15
        anchors.verticalCenter: parent.verticalCenter
    }
    Rectangle {
        color: lab.color
        id: page
        anchors.fill: parent
        Text {
            x: 36; y: 24
            text: "发动流光   /   并排预览"
            font.pixelSize: 24; font.bold: true; color: "white"
        }
        Text {
            anchors.right: parent.right; anchors.rightMargin: 36; y: 33
            text: (lab.hardware ? "GPU 柔光" : "软件预览") + "    ·    点击卡片调整，拖入图片替换卡面"
            color: "#96b3c9"; font.pixelSize: 14
        }
        Row {
            x: 26; y: 76; spacing: 12
            Repeater {
                model: lab.names
                delegate: Rectangle {
                    id: pane
                    required property int index
                    required property string modelData
                    width: (page.width - 88) / 4; height: 282; radius: 12
                    color: lab.selected === index ? "#1c2c40" : "#172030"
                    border.color: lab.selected === index ? "#6bdcff" : "#263448"
                    Rectangle {
                        id: card
                        width: 136; height: 195
                        anchors.horizontalCenter: parent.horizontalCenter; y: 28
                        gradient: Gradient {
                            GradientStop { position: 0; color: "#324f73" }
                            GradientStop { position: 1; color: "#101a30" }
                        }
                        border.color: "#617991"
                        Rectangle {
                            anchors.centerIn: parent
                            width: 84; height: width; radius: width / 2
                            border.color: "#788fab"; color: "transparent"
                            Rectangle {
                                anchors.centerIn: parent; rotation: 45
                                width: 59; height: width; color: "#243954"; border.color: "#a0b8d4"
                            }
                            Text { anchors.centerIn: parent; text: "★"; color: "#d9ebff"; font.pixelSize: 43 }
                        }
                        Image { anchors.fill: parent; source: lab.artwork; fillMode: Image.PreserveAspectCrop }
                        Trail {
                            anchors.fill: parent
                            phase: lab.phase
                            params: lab.variants[pane.index]
                            hardware: lab.hardware
                        }
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter; y: 244
                        text: pane.modelData; font.pixelSize: 16
                        color: lab.selected === pane.index ? "#7de2ff" : "#dae6f4"
                    }
                    TapHandler { onTapped: lab.selected = pane.index }
                }
            }
        }
        Row {
            x: 32; y: 370; spacing: 12
            Button { text: lab.playing ? "暂停" : "播放"; onClicked: lab.playing = !lab.playing }
            Button { text: "下一帧"; onClicked: { lab.playing = false; lab.phase = (lab.phase + 1/114) % 1 } }
            ComboBox {
                id: speed
                width: 112
                model: [0.25, 0.5, 1, 1.5, 2]; currentIndex: 2
                displayText: currentText + " ×"
            }
            Caption { text: "周期进度" }
            Slider {
                width: page.width - 480; value: lab.phase
                onMoved: { lab.playing = false; lab.phase = value }
            }
        }
        Grid {
            x: 36; y: 434; columns: 2; columnSpacing: 30
            Repeater {
                model: [["光芯宽度","core",1,9], ["光晕范围","halo",0,24],
                        ["发光强度","power",20,180], ["拖尾长度","tail",5,50],
                        ["波动幅度","wave",0,14], ["星尘数量","dust",0,60]]
                delegate: Row {
                    id: field
                    required property var modelData
                    width: (page.width - 102)/2; height: 46
                    Caption { width: 88; text: field.modelData[0] }
                    Slider {
                        width: field.width - 146; stepSize: 1
                        from: field.modelData[2]; to: field.modelData[3]
                        value: lab.current[field.modelData[1]]
                        onMoved: lab.adjust(field.modelData[1], Math.round(value))
                    }
                    Caption { text: lab.current[field.modelData[1]]; color: "#80ddff" }
                }
            }
        }
        Row {
            x: 36; y: 593; spacing: 12
            Caption { text: lab.names[lab.selected] + "    光色" }
            Repeater {
                model: ["#90eaff","#42baff","#628aff","#76deff","#ce93ff","#ffb958"]
                delegate: Rectangle {
                    required property string modelData
                    anchors.verticalCenter: parent.verticalCenter
                    width: 24; height: 24; radius: 12; color: modelData
                    border.width: lab.current.tint === modelData ? 3 : 0; border.color: "white"
                    TapHandler { onTapped: lab.adjust("tint", modelData) }
                }
            }
            Button { text: "恢复默认"; onClicked: lab.replace(lab.defaults[lab.selected]) }
            Button { text: "保存方案"; onClicked: lab.saveVariant() }
            ComboBox {
                id: historyBox
                width: 216; model: JSON.parse(saved.history); textRole: "label"
                displayText: count ? currentText : "暂无保存方案"
            }
            Button {
                text: "载入"; enabled: historyBox.currentIndex >= 0
                onClicked: lab.loadVariant()
            }
        }
        DropArea {
            anchors.fill: parent
            onDropped: drop => {
                if (drop.hasUrls && /^file:.*\.(png|jpe?g|webp)$/i.test(drop.urls[0]))
                    lab.artwork = drop.urls[0]
            }
        }
    }
    Timer {
        running: lab.capture; interval: 500
        onTriggered: {
            lab.adjust("dust", 13)
            lab.saveVariant()
            saved.sync()
            if (historyBox.model[0].params.dust !== 13 || lab.variants[0].dust !== 0)
                return Qt.exit(2)
            lab.replace(lab.defaults[1])
            lab.loadVariant()
            if (lab.current.dust !== 13 || lab.hardware)
                return Qt.exit(4)
            lab.replace(lab.defaults[1])
            saved.history = "[]"
            finish.start()
        }
    }
    Timer {
        id: finish; interval: 300
        onTriggered: page.grabToImage(result => Qt.exit(result.saveToFile(lab.args[lab.args.length-1]) ? 0 : 3))
    }
}
