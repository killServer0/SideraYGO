import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtCore
import "Theme.js" as Theme

Item {
    id: sky
    required property bool home
    required property bool editing
    property int variant: 0
    property bool stars: true
    property bool glass: true
    property bool light: true
    readonly property var styles: [
        {name:"星海", title:"ASTRAL", accent:"#9deafa", panel:"#16223e", tint:"#070e22"},
        {name:"静夜", title:"NOCTURNE", accent:"#a4e6cb", panel:"#142f34", tint:"#052124"},
        {name:"脉冲", title:"PULSAR", accent:"#63ffdf", panel:"#0d2a3a", tint:"#012332"},
        {name:"鎏金", title:"AUREUS", accent:"#ffd59a", panel:"#322635", tint:"#211323"}
    ]
    readonly property var current: styles[variant] || styles[0]
    readonly property color surface: Qt.alpha(current.panel,glass ? 0.88 : 1)
    readonly property color accent: current.accent
    readonly property alias cardBacks: backs
    function configure() { settings.open() }

    // 只在常规启动时读写外观偏好，界面测试和运行包自检不接触玩家设置。
    Loader {
        id: storage
        active: Qt.application.name === "SideraYGO" && Qt.application.organization === "SRDS"
        sourceComponent: Settings {
            category: "appearance"
            property int theme: 0
            property bool stars: true
            property bool glass: true
            property bool light: true
            property string ownMain: "stardust"
            property string ownExtra: "stardust"
            property string opponentMain: "stardust"
            property string opponentExtra: "stardust"
        }
        onLoaded: {
            sky.variant=item.theme;sky.stars=item.stars;sky.glass=item.glass;sky.light=item.light
            backs.choices=[item.ownMain,item.ownExtra,item.opponentMain,item.opponentExtra]
        }
    }
    Rectangle {anchors.fill:parent;color:sky.current.tint}
    Image {
        anchors.fill:parent;source:"art/astral.jpg";fillMode:Image.PreserveAspectCrop
        opacity: !sky.stars ? 0 : sky.editing ? 0.31 : (sky.home ? 0.94 : 0.44)*(sky.variant===0?1:0.64)
        Behavior on opacity {NumberAnimation {duration:220}}
    }
    component OptionSwitch: Switch {
        id:toggle
        implicitHeight:36
        Layout.fillWidth:true
        leftPadding:0;rightPadding:56
        indicator:Rectangle {
            width:42;height:22;radius:11;x:toggle.width-width;y:(toggle.height-height)/2
            color:toggle.checked?sky.accent:Theme.input
            border.color:toggle.checked?sky.accent:Theme.border
            Rectangle {
                width:16;height:16;radius:8;y:3
                x:toggle.checked?23:3;color:toggle.checked?Theme.primaryInk:Theme.muted
                Behavior on x {NumberAnimation {duration:100}}
            }
        }
        contentItem:Text {text:toggle.text;color:Theme.text;font.pixelSize:14;verticalAlignment:Text.AlignVCenter}
    }
    AnimatedDialog {
        id: settings
        objectName:"appearanceDialog"
        title:"外观设置"
        parent:Overlay.overlay;modal:true;width:660
        function save() {
            if(!storage.item)return
            storage.item.theme=sky.variant;storage.item.stars=sky.stars
            storage.item.glass=sky.glass;storage.item.light=sky.light
            storage.item.ownMain=backs.choices[0];storage.item.ownExtra=backs.choices[1]
            storage.item.opponentMain=backs.choices[2];storage.item.opponentExtra=backs.choices[3]
        }
        onClosed:save()
        ColumnLayout {
            width:parent.width;spacing:12
            Label {text:"界面主题";font.bold:true}
            RowLayout {
                Layout.fillWidth:true;spacing:10
                Repeater {
                    model:sky.styles
                    delegate:AbstractButton {
                        id:choice
                        required property var modelData
                        required property int index
                        objectName:"themeChoice-"+index
                        Layout.fillWidth:true;implicitHeight:104;hoverEnabled:true
                        Accessible.name:modelData.name
                        onClicked:sky.variant=index
                        background:Rectangle {
                            radius:12;color:choice.modelData.panel
                            border.color:choice.hovered || choice.index===sky.variant?choice.modelData.accent:Theme.border
                            Text {anchors.horizontalCenter:parent.horizontalCenter;y:4;font.pixelSize:46;color:choice.modelData.accent;text:"✧"}
                            Text {anchors.horizontalCenter:parent.horizontalCenter;y:72;color:Theme.text;text:choice.modelData.name+"  "+choice.modelData.title;font.pixelSize:12}
                        }
                    }
                }
            }
            CardBackPicker { id: backs; Layout.fillWidth: true }
            OptionSwitch {text:"星空背景";checked:sky.stars;onToggled:sky.stars=checked}
            OptionSwitch {text:"半透明面板";checked:sky.glass;onToggled:sky.glass=checked}
            OptionSwitch {text:"星光装饰";checked:sky.light;onToggled:sky.light=checked}
            RowLayout {
                Layout.fillWidth:true
                UiButton {objectName:"appearanceReset";text:"恢复默认";onClicked:{sky.variant=0;sky.stars=true;sky.glass=true;sky.light=true;backs.choices=backs.defaults}}
                Item {Layout.fillWidth:true}
                UiButton {text:"完成";primary:true;onClicked:settings.close()}
            }
        }
    }
}
