import "Theme.js" as Theme
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

AnimatedDialog {
    id: dialog
    objectName: "connectionDialog"
    title: showSession ? "房间" : "联机"
    modal: true; closePolicy: Popup.NoAutoClose
    width: 720; height: Math.min(!showSession && tabs.currentIndex===0 ? 455 : 650,parent.height-32)
    property var session: client.session
    property var lists: []
    readonly property bool localRoom: tabs.currentIndex===1 && localHost.checked
    readonly property bool playing: session.inDuel || session.siding
    readonly property bool needsLeaveConfirmation: !session.observer && (session.siding || (session.inDuel && !session.info.finished))
    // 收起入房表单时保留原尺寸，避免退出动画里闪过对局连接页。
    property bool showSession: false
    property bool attempted: false
    onLocalRoomChanged: attempted=false
    onAboutToShow: {
        attempted=false
        showSession=session.joined
        if (!showSession) lists=client.banlists()
    }
    readonly property bool inLobby: session.inLobby
    onInLobbyChanged: if (inLobby) close()
    onPlayingChanged: if(playing)dialog.close()
    onClosed: leaveConfirm.close()
    Connections {target:dialog.session;function onChanged(){if(!dialog.session.joined){dialog.showSession=false;leaveConfirm.close()}}}
    ColumnLayout {
        anchors.fill: parent; spacing: 10
        TabBar {
            id: tabs; objectName: "roomTabs"; visible: !dialog.showSession; Layout.fillWidth:true
            onCurrentIndexChanged: dialog.attempted=false
            TabButton {text:"加入房间"}
            TabButton {text:"创建房间"}
        }
        GridLayout {
            visible: !dialog.showSession; enabled: !dialog.session.active && !client.engine.busy
            columns: 4; Layout.fillWidth:true
            Label {text:"服务器"}
            TextField {id:address;objectName:"serverAddress";Layout.fillWidth:true;text:"mygo.superpre.pro";enabled:!dialog.localRoom}
            Label {text:"端口"}
            TextField {id:port;Layout.preferredWidth:80;text:dialog.localRoom?"7911":"888";validator:IntValidator{bottom:1;top:65535}}
            Label {text:"昵称"}
            TextField {id:nickname;objectName:"playerNickname";Layout.fillWidth:true;maximumLength:19;text:"Player"}
            Label {text:"房间密码"}
            TextField {id:password;Layout.fillWidth:true;echoMode:TextInput.Normal;maximumLength:19;placeholderText:tabs.currentIndex===0?"房间名或入房参数":"可留空"}
        }
        CheckBox {id:spectate;objectName:"spectateCheckBox";visible:!dialog.showSession && tabs.currentIndex===0;text:"以观战方式加入";checked:false;enabled:!dialog.session.active}
        CheckBox {id:localHost;objectName:"localHostCheckBox";visible:!dialog.showSession && tabs.currentIndex===1;text:"在本机创建房间（局域网）";checked:true;enabled:!dialog.session.active && !client.engine.busy}
        GridLayout {
            visible: !dialog.showSession && tabs.currentIndex===1;enabled:!dialog.session.active;Layout.fillWidth:true;columns:4
            Label {text:"房间名称"}
            TextField {id:roomName;Layout.fillWidth:true;maximumLength:19;text:"我的房间"}
            Label {text:"对战模式"}
            ComboBox {id:mode;model:["单局","比赛（三局两胜）"];Layout.fillWidth:true}
            Label {text:"禁限卡表"}
            ComboBox {id:banlist;Layout.fillWidth:true;Layout.columnSpan:3;model:dialog.lists;textRole:"name"}
            Label {text:"卡片范围"}
            ComboBox {id:rule;model:["OCG","TCG","先行卡","自定义","OCG / TCG","全部"];currentIndex:4;Layout.fillWidth:true}
            Label {text:"初始 LP"}
            SpinBox {id:life;from:1;to:999999;value:8000;editable:true}
            Label {text:"起始手牌"}
            SpinBox {id:hand;from:0;to:60;value:5;editable:true}
            Label {text:"每回合抽卡"}
            SpinBox {id:draw;from:0;to:60;value:1;editable:true}
            Label {text:"时限（秒）"}
            SpinBox {id:time;from:0;to:9999;value:180;editable:true}
            CheckBox {id:noCheck;text:"不检查卡组"}
            CheckBox {id:noShuffle;text:"不洗切卡组"}
        }
        RowLayout {
            Layout.fillWidth:true
            UiButton {
                primary: true
                objectName:"joinRoomButton";text:tabs.currentIndex===0?"加入房间":"创建房间"
                visible:!dialog.showSession;enabled:!dialog.session.active && !client.engine.busy
                onClicked:{
                    dialog.attempted=true
                    if(tabs.currentIndex===0)dialog.session.join(address.text,Number(port.text),nickname.text,password.text,spectate.checked)
                    else {
                        const settings={mode:mode.currentIndex,rule:rule.currentIndex,lp:life.value,hand:hand.value,draw:draw.value,time:time.value,
                            banlist:banlist.currentIndex>=0?dialog.lists[banlist.currentIndex].hash:0,noCheck:noCheck.checked,noShuffle:noShuffle.checked}
                        if(dialog.localRoom)client.engine.hostRoom(Number(port.text),nickname.text,roomName.text,password.text,settings)
                        else dialog.session.createRoom(address.text,Number(port.text),nickname.text,roomName.text,password.text,settings)
                    }
                }
            }
            UiButton {
                objectName:"leaveRoomButton";text:dialog.showSession?"离开房间":"取消连接";visible:dialog.session.active
                onClicked:{if(dialog.needsLeaveConfirmation)leaveConfirm.open();else dialog.session.leave()}
            }
            Label {
                text: dialog.session.active ? dialog.session.status : ""; color: Theme.own
                Layout.fillWidth: true; Layout.minimumWidth: 0
                wrapMode: dialog.playing ? Text.NoWrap : Text.Wrap
                elide: dialog.playing ? Text.ElideRight : Text.ElideNone
                HoverHandler { id: roomStatusHover }
                ToolTip.visible: truncated && roomStatusHover.hovered
                ToolTip.text: text
            }
            Label {visible:dialog.showSession;text:"观战 "+(dialog.session.info.watchers || 0);color:Theme.muted}
        }
        Label {
            objectName: "connectionError"
            visible: dialog.playing || !!text
            Layout.fillWidth: true; Layout.minimumWidth: 0
            Layout.preferredHeight: dialog.playing ? 24 : implicitHeight
            readonly property bool localAttempt: dialog.attempted && dialog.localRoom
            readonly property bool startingHost: localAttempt && client.engine.busy
            readonly property string failure: {
                if (!dialog.attempted || dialog.session.joined || startingHost) return ""
                if (localAttempt && client.engine.error) return client.engine.error
                return dialog.session.error
            }
            text: failure || (startingHost || client.engine.hosting ? client.engine.status : "")
            color: failure ? Theme.error : Theme.own
            textFormat: Text.PlainText
            wrapMode: dialog.playing ? Text.NoWrap : Text.Wrap
            elide: dialog.playing ? Text.ElideRight : Text.ElideNone
            HoverHandler { id: roomMessageHover }
            ToolTip.visible: truncated && roomMessageHover.hovered
            ToolTip.text: text
        }
        ScrollView {
            Layout.fillWidth:true;Layout.fillHeight:true;clip:true
            TextArea {text:dialog.session.messages.join("\n");readOnly:true;activeFocusOnPress:false;cursorVisible:false;cursorDelegate:Item{} wrapMode:TextEdit.Wrap;color:Theme.secondary;font.pixelSize:12;background:null}
        }
        UiButton {text:"返回场地";onClicked:dialog.close()}
    }
    AnimatedDialog {
        id:leaveConfirm;objectName:"leaveRoomConfirm";width:360;modal:true;title:"离开当前对战？"
        parent: dialog.parent
        presentationCenter: dialog.presentationCenter
        closePolicy:Popup.NoAutoClose;rightClickEnabled:true;onRightClicked:close()
        ColumnLayout {
            anchors.fill:parent
            Label {text:"离开会断开当前对战连接。";Layout.fillWidth:true;wrapMode:Text.Wrap}
            RowLayout {
                UiButton {objectName:"leaveRoomCancel";text:"返回";onClicked:leaveConfirm.close()}
                UiButton {text:"离开房间";onClicked:{leaveConfirm.close();dialog.session.leave()}}
            }
        }
    }
}
