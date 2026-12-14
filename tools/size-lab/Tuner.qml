import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: tools
    required property var host
    required property int sceneIndex
    property string slot:"A"
    readonly property color ink:"#ebf3ff"
    readonly property color muted:"#a9bad6"
    readonly property color accent:"#92e5e2"
    width:354
    implicitHeight:stack.implicitHeight+32
    color:"#fc101a2c"
    border.color:"#4b617e"
    radius:16
    component Caption: Text {
        color:tools.muted
        font.pixelSize:13
        verticalAlignment:Text.AlignVCenter
    }
    component Key: Button {
        id:key
        property bool chosen:false
        Layout.fillWidth:true
        Layout.preferredWidth:1
        implicitHeight:32
        leftPadding:3;rightPadding:3
        contentItem: Text {
            text:key.text;color:key.chosen?"#0d2835":tools.ink
            font.pixelSize:13;font.bold:key.chosen
            verticalAlignment:Text.AlignVCenter;horizontalAlignment:Text.AlignHCenter
        }
        background: Rectangle {
            radius:7
            color:key.pressed?"#5da8bc":key.chosen?tools.accent:key.hovered?"#384c66":"#22324b"
            border.color:key.activeFocus?"white":"transparent"
        }
    }
    MouseArea {anchors.fill:parent;acceptedButtons:Qt.AllButtons}
    ColumnLayout {
        id:stack
        anchors.fill:parent;anchors.margins:16
        spacing:10
        RowLayout {
            Layout.fillWidth:true
            Caption {text:"界面尺寸";color:tools.ink;font.pixelSize:20;font.bold:true;Layout.fillWidth:true}
            Key {Layout.preferredWidth:72;Layout.fillWidth:false;text:"换边 F4";onClicked:host.onLeft=!host.onLeft}
            Key {Layout.preferredWidth:72;Layout.fillWidth:false;text:"收起 F2";onClicked:host.controls=false}
        }
        RowLayout {
            Layout.fillWidth:true
            Repeater {
                model:["对局","首页","录像","组卡"]
                Key {required property int index; required property string modelData
                    objectName:"scene"+index;text:modelData;chosen:sceneIndex===index;onClicked:host.switchScene(index)}
            }
        }
        Rectangle {Layout.fillWidth:true; implicitHeight:1;color:"#31405a"}
        RowLayout {
            Caption {text:host.vw+" × "+host.availableHeight+"  逻辑像素";color:tools.ink;Layout.fillWidth:true}
            Caption {text:host.zoom<1?"缩略 "+Math.round(host.zoom*100)+"%":"原尺寸 1∶1";color:host.zoom<1?"#ffca89":tools.accent}
        }
        GridLayout {
            Layout.fillWidth:true;columns:3
            Repeater {
                model:host.frames.length
                Key {required property int index;text:host.frames[index][2];chosen:host.frame===index;onClicked:host.frame=index}
            }
        }
        RowLayout {
            Key {text:"看全局";chosen:host.fit;onClicked:host.fit=true}
            Key {text:"原尺寸 · 可拖动";chosen:!host.fit;onClicked:host.fit=false}
        }
        Rectangle {Layout.fillWidth:true;implicitHeight:1;color:"#31405a"}
        RowLayout {
            Repeater {
                model:["旧尺寸参考","当前版","自调"]
                Key {required property int index;required property string modelData
                    text:modelData;chosen:host.mode===index;onClicked:host.mode=index}
            }
        }
        Caption {
            Layout.fillWidth:true
            color:tools.accent
            text:host.notice || (host.mode===2?"点百分比复位该项    ·    F3 循环对比":"下方保留自调值，调整即返回自调")
        }
        RowLayout {
            Key {objectName:"largeStart";text:"大窗起点 · 70%";onClicked:{host.adjust(host.groups[0],70);host.setFloor(true)}}
            Key {text:"小窗下限 85%";chosen:!!host.custom.floor;onClicked:host.setFloor(!host.custom.floor)}
        }
        Flickable {
            Layout.fillWidth:true
            Layout.fillHeight:true
            implicitHeight:knobs.height
            contentHeight:knobs.height;clip:true
            boundsBehavior:Flickable.StopAtBounds
            ScrollBar.vertical:ScrollBar {policy:parent.height<parent.contentHeight ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff}
            Column {
                id:knobs
                width:parent.width-8
                Repeater {
                    model:host.groups
                    delegate: RowLayout {
                        id:row
                        required property var modelData
                        readonly property string key:modelData[0]
                        readonly property int v:host.value(key)
                        visible:host.relevant(key)
                        width:knobs.width;height:35;spacing:3
                        Caption {text:row.modelData[1];color:tools.ink;Layout.preferredWidth:88}
                        Key {Layout.preferredWidth:21;Layout.fillWidth:false;text:"−";implicitHeight:24;autoRepeat:true;onClicked:host.adjust(row.modelData,row.v-1)}
                        Slider {
                            id:bar
                            Layout.fillWidth:true;Layout.minimumWidth:0
                            from:row.modelData[2];to:row.modelData[3];stepSize:1
                            value:row.v
                            onMoved:host.adjust(row.modelData,value)
                            background:Rectangle {
                                x:bar.leftPadding;y:(bar.height-height)/2
                                width:bar.availableWidth;height:4;radius:2;color:"#334763"
                                Rectangle {width:bar.visualPosition*parent.width;height:parent.height;radius:2;color:tools.accent}
                            }
                            handle: Rectangle {
                                x:bar.leftPadding+bar.visualPosition*(bar.availableWidth-width)
                                y:(bar.height-height)/2
                                width:14;height:14;radius:7;color:bar.pressed?tools.accent:tools.ink
                            }
                        }
                        Key {Layout.preferredWidth:21;Layout.fillWidth:false;text:"+";implicitHeight:24;autoRepeat:true;onClicked:host.adjust(row.modelData,row.v+1)}
                        Key {Layout.preferredWidth:50;Layout.fillWidth:false;implicitHeight:26;text:row.v+"%";chosen:row.v!==100;onClicked:host.adjust(row.modelData,100)}
                    }
                }
            }
        }
        Caption {
            Layout.fillWidth:true
            readonly property int chatPx:Math.round(16*host.relative("chat")*host.factor)
            readonly property int cardPx:Math.round(Math.round(18*host.relative("effect"))*host.factor)
            readonly property bool duel:sceneIndex===0 || sceneIndex===2
            color:duel && Math.min(chatPx,cardPx)<13 ? "#ffca89" : tools.muted
            text:(duel?"聊天 "+chatPx+" px    ·    卡文 "+cardPx+" px    ·    ":"")+"全局 "+host.factor.toFixed(2)+"×"
                +(host.mode===2 && host.factor>host.proportional+0.001?"  下限生效":"")
        }
        RowLayout {
            Repeater {model:["A","B","C"]
                Key {required property string modelData;Layout.preferredWidth:35;text:modelData;chosen:tools.slot===modelData;onClicked:tools.slot=modelData}}
            Key {text:"保存自调";Layout.preferredWidth:82;onClicked:host.save(tools.slot)}
            Key {text:"读取";Layout.preferredWidth:60;onClicked:host.load(tools.slot)}
        }
        RowLayout {
            Key {text:"复位全部";onClicked:{host.custom={};host.mode=2}}
            Key {text:"复制自调参数";chosen:true;onClicked:host.copyPlan()}
        }
    }
}
