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
        IconAction {
            parent: settings.header; anchors.right: parent.right; anchors.rightMargin: 8; y: 6
            symbol: "close"; text: "关闭"; onClicked: settings.close()
        }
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
                    IconAction {
                        symbol: ["spark", "folder", "info"][index]; caption: true
                        required property string modelData
                        required property int index
                        objectName: "settingsTab-" + index
                        Layout.fillWidth: true; Layout.preferredWidth: 1
                        text: modelData; checked: pages.currentIndex === index
                        onClicked: pages.currentIndex = index
                    }
                }
            }
            StackLayout {
                id: pages
                Layout.fillWidth: true
                ColumnLayout {
                    spacing: 12
                    Label {text:"主题配色";font.bold:true}
                    RowLayout {
                        Layout.fillWidth:true;spacing:10
                        Repeater {
                            model:sky.styles
                            delegate:AbstractButton {
                                id:choice
                                required property var modelData
                                required property int index
                                objectName:"themeChoice-"+index
                                Layout.fillWidth:true;implicitHeight:66;hoverEnabled:true
                                Accessible.name:modelData.name
                                onClicked:sky.variant=index
                                background:Rectangle {
                                    radius:12;color:choice.modelData.panel
                                    border.color:choice.hovered || choice.index===sky.variant?choice.modelData.accent:Theme.border
                                    Row {
                                        anchors.centerIn: parent; spacing: 8
                                        Rectangle { width: 13; height: width; radius: 7; color: choice.modelData.accent; anchors.verticalCenter: parent.verticalCenter }
                                        Label { text: choice.modelData.name; color: Theme.text }
                                        ControlIcon { kind: "confirm"; ink: choice.modelData.accent; visible: choice.index===sky.variant; width: 16; height: width; anchors.verticalCenter: parent.verticalCenter }
                                    }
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
                    RowLayout {
                        Label { text: "本地数据"; font.pixelSize: 16; font.bold: true }
                        Item { Layout.fillWidth: true }
                        IconAction {
                            objectName: "importYgoPro"; symbol: "import"; caption: true
                            visible: client.legacyImport.available
                            enabled: !client.session.active && !client.engine.busy && !client.mycard.busy && !client.mycard.matching
                            text: "从 YGOPro 导入"
                            onClicked: { settings.close(); sky.importRequested() }
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Repeater {
                            model: ["卡组目录", "录像目录", "本地数据目录"]
                            delegate: IconAction {
                                required property string modelData
                                required property int index
                                symbol: "folder"; caption: true; text: modelData; Layout.fillWidth: true
                                onClicked: Qt.openUrlExternally([client.deckDirectory,client.replayDirectory,client.playerDirectory][index])
                            }
                        }
                    }
                    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.border }
                    RowLayout {
                        Label { text: "游戏资源"; font.pixelSize: 16; font.bold: true }
                        Item { Layout.fillWidth: true }
                        Label { text: client.cardCount + " 张卡片"; color: Theme.own }
                    }
                    RowLayout {
                        Layout.fillWidth: true; spacing: 12
                        Repeater {
                            model: ["正式版卡库", "超先行卡包"]
                            delegate: Rectangle {
                                id: versionCard
                                required property string modelData
                                required property int index
                                Layout.fillWidth: true; Layout.preferredWidth: 1; implicitHeight: 90
                                radius: 12; color: Theme.input; border.color: Theme.borderSoft
                                Column {
                                    x: 16; width: parent.width - 32; anchors.verticalCenter: parent.verticalCenter; spacing: 7
                                    Label { text: versionCard.modelData; color: Theme.secondary; font.pixelSize: 14 }
                                    Label {
                                        objectName: "resourceVersion-" + versionCard.index
                                        text: (versionCard.index ? client.resourceVersions.superPre : client.resourceVersions.base) || "版本未知"
                                        textFormat: Text.PlainText; color: Theme.own; font.bold: true
                                        font.pixelSize: 17; width: parent.width; elide: Text.ElideMiddle
                                        HoverHandler { id: versionHover }
                                        ToolTip.visible: truncated && versionHover.hovered; ToolTip.text: text
                                    }
                                }
                            }
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true; spacing: 12
                        ColumnLayout {
                            Layout.fillWidth: true
                            Label { text: "资源目录"; color: Theme.text; font.bold: true }
                            Label {
                                Layout.fillWidth: true; Layout.minimumWidth: 0
                                text: client.dataRoot; textFormat: Text.PlainText; elide: Text.ElideMiddle
                                color: Theme.secondary; font.pixelSize: 13
                                HoverHandler { id: pathHover }
                                ToolTip.visible: truncated && pathHover.hovered; ToolTip.text: text
                            }
                        }
                        IconAction {
                            objectName: "chooseResourceFolder"; symbol: "swap"; caption: true
                            text: "更换目录"; hint: "选择资源目录"
                            enabled: !client.session.active && !client.engine.busy && !client.mycard.busy
                            onClicked: sky.resourceFolderRequested()
                        }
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
                Layout.fillWidth:true; Layout.preferredHeight:34
                IconAction {symbol:"reset";caption:true;objectName:"appearanceReset";visible:pages.currentIndex===0;text:"恢复默认";onClicked:{sky.variant=0;sky.stars=true;sky.glass=true;sky.light=true;backs.choices=backs.defaults}}
                Item {Layout.fillWidth:true}

            }
        }
    }
}
