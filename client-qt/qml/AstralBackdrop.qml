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
    signal resourceFolderRequested()
    signal importRequested()
    readonly property bool settingsOpen: settings.visible
    function configure() { pages.currentIndex=0; settings.open() }
    function closeSettings() { settings.close() }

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
        title: sky.home ? "设置" : "外观设置"
        rightClickEnabled: true
        onRightClicked: close()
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
            RowLayout {
                visible: sky.home
                Layout.fillWidth: true
                Repeater {
                    model: ["外观", "数据与资源", "关于"]
                    UiButton {
                        required property string modelData
                        required property int index
                        objectName: "settingsTab-" + index
                        Layout.fillWidth: true; Layout.preferredWidth: 1
                        text: modelData; highlighted: pages.currentIndex === index
                        onClicked: pages.currentIndex = index
                    }
                }
            }
            StackLayout {
                id: pages
                Layout.fillWidth: true
                ColumnLayout {
                    spacing: 12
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
                }
                ColumnLayout {
                    objectName: "settingsData"
                    spacing: 14
                    Label { text: "本地数据"; font.pixelSize: 16; font.bold: true }
                    UiButton {
                        objectName: "importYgoPro"
                        visible: client.legacyImport.available
                        enabled: !client.session.active && !client.engine.busy && !client.mycard.busy && !client.mycard.matching
                        text: "从 YGOPro 导入"
                        onClicked: { settings.close(); sky.importRequested() }
                    }
                    RowLayout {
                        UiButton { text: "卡组目录"; onClicked: Qt.openUrlExternally(client.deckDirectory) }
                        UiButton { text: "录像目录"; onClicked: Qt.openUrlExternally(client.replayDirectory) }
                        UiButton { text: "本地数据目录"; onClicked: Qt.openUrlExternally(client.playerDirectory) }
                    }
                    Rectangle { Layout.fillWidth: true; height: 1; color: Theme.border }
                    Label { text: "游戏资源"; font.pixelSize: 16; font.bold: true }
                    Label { text: "当前卡库  ·  " + client.cardCount + " 张卡片"; color: Theme.own }
                    Label {
                        Layout.fillWidth: true
                        text: client.dataRoot; textFormat: Text.PlainText; elide: Text.ElideMiddle
                        color: Theme.secondary
                    }
                    Label {
                        Layout.fillWidth: true; wrapMode: Text.Wrap; color: Theme.muted
                        text: "默认使用客户端管理的资源。仅在需要手动加载本地卡库和脚本时更换资源目录。"
                    }
                    UiButton {
                        objectName: "chooseResourceFolder"
                        text: "选择资源目录…"
                        enabled: !client.session.active && !client.engine.busy && !client.mycard.busy
                        onClicked: sky.resourceFolderRequested()
                    }
                    Item { Layout.fillHeight: true }
                }
                Column {
                    objectName: "settingsAbout"
                    spacing: 14
                    topPadding: 54
                    Image { anchors.horizontalCenter: parent.horizontalCenter; source: "art/sidera.ico"; width: 80; height: 80; mipmap: true }
                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Sidera YGO"; font.pixelSize: 25; font.bold: true
                    }
                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "SRDS Labs  ·  GNU GPL v2"; color: Theme.secondary
                    }
                    UiButton {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "项目主页"; onClicked: Qt.openUrlExternally("https://github.com/srds-labs/SideraYGO")
                    }
                }
            }
            RowLayout {
                Layout.fillWidth:true
                UiButton {objectName:"appearanceReset";visible:pages.currentIndex===0;text:"恢复默认";onClicked:{sky.variant=0;sky.stars=true;sky.glass=true;sky.light=true;backs.choices=backs.defaults}}
                Item {Layout.fillWidth:true}
                UiButton {text:"完成";primary:true;onClicked:settings.close()}
            }
        }
    }
}
