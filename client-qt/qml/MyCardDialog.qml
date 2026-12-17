import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

AnimatedDialog {
    id: dialog
    objectName: "mycardDialog"
    property bool profileMode: false
    property bool awaitingLogin: false
    property bool switching: false
    readonly property bool loginForm: !account.loggedIn || switching
    function finishSwitch() {
        password.clear()
        username.clear()
        switching = false
    }
    property bool avatarLookupEnabled:true
    readonly property bool showingHistory: profileMode && account.loggedIn
    function openProfile() {profileMode=true;open()}
    function openMatch() {profileMode=false;open()}
    title: showingHistory ? "最近战绩" : account.loggedIn ? "竞技匹配" : "登录 MyCard"
    width: Math.min(showingHistory?1024:420,parent.width-32)
    height: Math.min(content.implicitHeight+header.implicitHeight+topPadding+bottomPadding,parent.height-24)
    padding:24;topPadding:showingHistory?12:20
    modal: true; closePolicy: Popup.NoAutoClose
    signal editDeckRequested()
    property var account: client.mycard
    onOpened: {
        awaitingLogin=!account.loggedIn
        if(awaitingLogin)username.forceActiveFocus()
        else if(profileMode){historyList.restoreY=-1;account.refreshHistory();account.refreshMonth()}
    }
    onAboutToHide: if (switching && account.busy) account.cancel()
    onClosed: {
        finishSwitch()
        awaitingLogin = false
        if (!showingHistory && !account.busy && account.error) account.cancel()
    }
    Connections {
        target:dialog.account
        function onChanged() {
            if(dialog.opened && dialog.awaitingLogin && dialog.account.loggedIn)dialog.close()
        }
        function onLoginSucceeded() {
            if (dialog.switching) dialog.finishSwitch()
        }
        function onHistoryChanged() {
            if(!dialog.account.historyLoading && historyList.restoreY>=0)Qt.callLater(function(){
                if(historyList.restoreY<0)return
                historyList.contentY=Math.max(historyList.originY,Math.min(historyList.restoreY,historyList.originY+Math.max(0,historyList.contentHeight-historyList.height)))
                historyList.restoreY=-1
            })
        }
    }
    readonly property bool inRoom: client.session.joined && !client.session.practiceMode
    onInRoomChanged: if (inRoom) close()
    readonly property bool playing: client.session.inDuel
    onPlayingChanged: if (playing) close()
    header: Item {
        implicitHeight:dialog.showingHistory?60:80
        IconAction {
            visible: !dialog.showingHistory; anchors.right: parent.right; anchors.rightMargin: 12; y: 10
            symbol: "close"; text: "关闭"
            onClicked: { if(dialog.account.busy)dialog.account.cancel(); dialog.close() }
        }
        // 官方 MyCard 客户端 images/icon.ico：https://github.com/mycard/moecube
        Image {
            objectName: "mycardOfficialIcon"
            x:24;y:dialog.showingHistory?15:24;width:dialog.showingHistory?30:42;height:width
            source:"art/mycard-icon.png";sourceSize:Qt.size(84,84);fillMode:Image.PreserveAspectFit
        }
        Text {x:dialog.showingHistory?66:80;y:dialog.showingHistory?9:22;text:"MyCard";color:Theme.text;font.pixelSize:dialog.showingHistory?20:24;font.weight:Font.DemiBold}
        Text {objectName:"mycardSubtitle";x:dialog.showingHistory?67:81;y:dialog.showingHistory?35:53;text:dialog.showingHistory?"最近战绩":dialog.switching?"切换账号":dialog.account.loggedIn?"竞技匹配":"账号登录";color:Theme.muted;font.pixelSize:12}
        RowLayout {
            visible:dialog.showingHistory;x:190;y:16;width:parent.width-x-24;spacing:8
            Item {Layout.fillWidth:true}
            AccountAvatar {Layout.preferredWidth:28;Layout.preferredHeight:28;accountName:dialog.account.username;lookupEnabled:dialog.avatarLookupEnabled && dialog.opened && dialog.showingHistory}
            Label {
                objectName:"mycardProfileName";text:dialog.account.username;textFormat:Text.PlainText;elide:Text.ElideRight
                Layout.maximumWidth:Math.max(30,parent.width-206);color:Theme.text;font.family:"Microsoft YaHei UI";font.pixelSize:14
            }
            IconAction {
                objectName: "mycardHeaderLogout"; symbol: "exit-practice"; text: "退出登录"
                caption: true; dangerous: true; iconSize: 16; font.pixelSize: 13
                enabled: !dialog.account.busy && !client.session.active
                onClicked: { dialog.account.logout(); dialog.close() }
            }
            Rectangle { implicitWidth: 1; implicitHeight: 18; color: Theme.border }
            IconAction { objectName: "mycardHeaderClose"; text: "关闭"; symbol: "close"; onClicked: dialog.close() }
        }
        Rectangle {x:24;y:parent.height-1;width:parent.width-48;height:1;color:Theme.borderSoft}
    }
    component AccountInput: TextField {
        onTextEdited: if (!dialog.account.busy && dialog.account.error) dialog.account.cancel()
        implicitHeight:44
        leftPadding:13;rightPadding:13
        color:Theme.text;placeholderTextColor:Theme.disabledText
        selectionColor:Theme.own;selectedTextColor:Theme.primaryInk
        font.pixelSize:14
        background:Rectangle {
            radius:6;color:Theme.input
            border.color:parent.activeFocus?Theme.own:Theme.borderSoft
            border.width:parent.activeFocus?1.5:1
        }
    }
    ColumnLayout {
        id: content; width: parent.width; spacing: dialog.showingHistory?8:12
        Label {visible:dialog.loginForm;text:"用户名 / 邮箱";color:Theme.secondary;font.pixelSize:12}
        AccountInput {id:username;objectName:"mycardAccount";visible:dialog.loginForm;enabled:!dialog.account.busy;Layout.fillWidth:true;placeholderText:"输入 MyCard 账号";onAccepted:password.forceActiveFocus()}
        Label {visible:dialog.loginForm;text:"密码";color:Theme.secondary;font.pixelSize:12}
        AccountInput {id:password;objectName:"mycardPassword";visible:dialog.loginForm;enabled:!dialog.account.busy;Layout.fillWidth:true;echoMode:TextInput.Password;placeholderText:"输入密码";onAccepted:loginButton.clicked()}
        RowLayout {
            visible:!dialog.loginForm && !dialog.profileMode;Layout.fillWidth:true;spacing:12
            AccountAvatar {Layout.preferredWidth:48;Layout.preferredHeight:48;accountName:dialog.account.username;lookupEnabled:dialog.avatarLookupEnabled && dialog.account.loggedIn && !dialog.profileMode}
            ColumnLayout {
                Layout.fillWidth:true;spacing:4
                Label {text:dialog.account.username;color:Theme.text;font.pixelSize:18;textFormat:Text.PlainText;Layout.fillWidth:true;elide:Text.ElideRight}
                Label {text:"已登录";color:Theme.own;font.pixelSize:12}
            }
            IconAction {
                objectName: "matchSwitchAccount"; text: "切换账号"; symbol: "swap"; caption: true
                iconSize: 16; font.pixelSize: 13
                enabled: !dialog.account.busy && !client.session.active
                onClicked: {
                    if (dialog.account.error) dialog.account.cancel()
                    dialog.switching = true
                    username.forceActiveFocus()
                }
            }
        }
        Rectangle {
            visible:!dialog.loginForm && !dialog.profileMode;Layout.fillWidth:true;implicitHeight:62
            color:Theme.input;radius:6
            Column {
                x:14;y:10;width:parent.width-28-(editDeck.visible?editDeck.width:0);spacing:5
                Label {text:"当前卡组";color:Theme.muted;font.pixelSize:11}
                Label {text:client.deckEditor.title;color:Theme.text;textFormat:Text.PlainText;width:parent.width;elide:Text.ElideMiddle}
            }
            IconAction {
                id:editDeck;objectName:"matchEditDeck"
                visible:client.deckEditor.matchDeckValid===false && !dialog.account.busy && !dialog.account.matching
                anchors.right:parent.right;anchors.rightMargin:6;anchors.verticalCenter:parent.verticalCenter
                symbol:"edit";caption:true;text:"编辑卡组"
                onClicked:dialog.editDeckRequested()
            }
        }
        RowLayout {
            visible: dialog.showingHistory
            Layout.fillWidth: true
            spacing: 20
            MyCardMonth {
                Layout.preferredWidth: 476
                Layout.fillHeight: true
                account: dialog.account
                lookupEnabled: dialog.avatarLookupEnabled && dialog.opened && dialog.showingHistory
            }
            Rectangle { implicitWidth: 1; Layout.fillHeight: true; color: Theme.borderSoft }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8
                RowLayout {
                    Layout.fillWidth:true;Layout.rightMargin:12;Layout.leftMargin:10;spacing:8
                    Label {text:dialog.account.monthOffset?"最近 · 时间":"时间";color:Theme.muted;Layout.preferredWidth:116}
                    Label {text:"对手";color:Theme.muted;Layout.fillWidth:true}
                    Label {text:"结果";color:Theme.muted;Layout.preferredWidth:42}
                    Label {text:"PT 变动";color:Theme.muted;Layout.preferredWidth:70;horizontalAlignment:Text.AlignRight}
                }
                ListView {
                    id:historyList;objectName:"mycardHistoryList"
                    Layout.fillWidth:true
                    Layout.preferredHeight:Math.max(80,Math.min(318,dialog.parent.height-220))
                    clip:true;spacing:2;boundsBehavior:Flickable.StopAtBounds
                    property real restoreY:-1
                    function fetchMore() {
                        if(!dialog.showingHistory || dialog.account.historyLoading || !dialog.account.historyHasMore)return
                        restoreY=contentY;dialog.account.loadMoreHistory()
                    }
                    onMovementEnded:if(atYEnd)fetchMore()
                    WheelHandler {
                        target:null
                        onWheel:event=>{
                            const delta=event.pixelDelta.y || event.angleDelta.y/120*90
                            historyList.contentY=Math.max(historyList.originY,Math.min(historyList.originY+Math.max(0,historyList.contentHeight-historyList.height),historyList.contentY-delta))
                            if(delta<0 && historyList.atYEnd)historyList.fetchMore()
                            event.accepted=true
                        }
                    }
                    model:dialog.showingHistory?dialog.account.history:[]
                    ScrollBar.vertical:ScrollBar {policy:ScrollBar.AsNeeded}
                    delegate:Rectangle {
                        required property var modelData
                        readonly property color resultInk: modelData.result === "胜利" ? Theme.own
                            : modelData.result === "败北" ? Theme.opponent : Theme.secondary
                        width:historyList.width-12;height:30;radius:6;color:Qt.alpha(resultInk,0.055)
                        RowLayout {
                            anchors.fill:parent;anchors.leftMargin:10;spacing:8
                            Label {text:modelData.time;color:Theme.secondary;font.pixelSize:11;Layout.preferredWidth:116}
                            Label {text:modelData.opponent;textFormat:Text.PlainText;color:Theme.text;font.pixelSize:13;Layout.fillWidth:true;elide:Text.ElideRight}
                            Rectangle {
                                Layout.preferredWidth: 42; implicitHeight: 22; radius: 6
                                color: Qt.alpha(resultInk, 0.14)
                                Label { anchors.centerIn: parent; text: modelData.result; color: resultInk; font.pixelSize: 13; font.bold: true }
                            }
                            Label {text:modelData.hasDelta?(modelData.delta>0?"+":"")+modelData.delta.toFixed(2):"—";color:modelData.delta>0?Theme.own:modelData.delta<0?Theme.opponent:Theme.secondary;font.pixelSize:14;font.bold:true;font.family:"Microsoft YaHei UI";Layout.preferredWidth:70;horizontalAlignment:Text.AlignRight;rightPadding:6}
                        }
                    }
                    Label {
                        anchors.centerIn:parent;visible:historyList.count===0
                        text:dialog.account.historyLoading?"正在加载…":dialog.account.historyError || "暂无对局记录"
                        color:dialog.account.historyError?Theme.error:Theme.muted
                    }
                    UiButton {
                        objectName:"mycardHistoryRetry";visible:historyList.count===0 && !!dialog.account.historyError && !dialog.account.historyLoading
                        anchors.horizontalCenter:parent.horizontalCenter;anchors.bottom:parent.bottom
                        text:"重试";onClicked:dialog.account.refreshHistory()
                    }
                }
                RowLayout {
                    objectName:"mycardHistoryLoadingRow"
                    opacity:historyList.count>0?1:0;enabled:historyList.count>0;Layout.fillWidth:true;Layout.preferredHeight:24;spacing:6
                    Item {Layout.fillWidth:true}
                    BusyIndicator {visible:dialog.account.historyLoading;running:visible;Layout.preferredWidth:18;Layout.preferredHeight:18}
                    Label {objectName:"mycardHistoryProgress";visible:dialog.account.historyLoading || !dialog.account.historyHasMore;text:dialog.account.historyLoading?"正在加载更早战绩…":"已显示全部战绩";color:Theme.muted;font.pixelSize:12}
                    AbstractButton {
                        objectName:"mycardHistoryMore";visible:!dialog.account.historyLoading && dialog.account.historyHasMore
                        text:dialog.account.historyError?"加载失败，点击重试":"加载更早战绩 ↓";hoverEnabled:true
                        contentItem:Text {text:parent.text;color:parent.hovered?Theme.own:Theme.muted;font.pixelSize:12}
                        onClicked:historyList.fetchMore()
                    }
                    Item {Layout.fillWidth:true}
                }
            }
        }
        Label {
            objectName: "mycardFeedback"
            // 登录失败后按钮留在原处，长错误才让弹窗增高。
            visible: !dialog.showingHistory && (dialog.loginForm || !!text)
            Layout.fillWidth: true
            Layout.minimumHeight: 20
            wrapMode: Text.Wrap
            text: dialog.account.error || (dialog.account.busy && !dialog.loginForm ? dialog.account.status : "")
            color: dialog.account.error ? Theme.error : Theme.own
            textFormat: Text.PlainText
            font.pixelSize: 14
        }
        RowLayout {
            visible: dialog.loginForm; Layout.fillWidth: true
            IconAction {
                objectName: "cancelAccountSwitch"; visible: dialog.switching
                symbol: "back"; caption: true; text: "返回"
                onClicked: {
                    if (dialog.account.busy || dialog.account.error) dialog.account.cancel()
                    dialog.finishSwitch()
                }
            }
            UiButton {
                id: loginButton; objectName: "mycardLogin"
                text: dialog.account.busy ? "正在登录…" : dialog.switching ? "登录并切换" : "登录"
                primary: true; Layout.fillWidth: true; implicitHeight: 42
                enabled: !dialog.account.busy && username.text.trim().length > 0 && password.text.length > 0
                onClicked: if (enabled) {
                    dialog.awaitingLogin = !dialog.switching
                    dialog.account.login(username.text, password.text)
                }
            }
        }
        UiButton {objectName:"mycardStartMatch";visible:!dialog.loginForm && !dialog.profileMode && !dialog.account.matching;text:"开始竞技匹配";primary:true;Layout.fillWidth:true;implicitHeight:42;enabled:!dialog.account.busy && !client.session.active;onClicked:dialog.account.match(client.deckEditor.data)}
        UiButton {visible:!dialog.profileMode && dialog.account.matching;text:"取消匹配";Layout.fillWidth:true;onClicked:dialog.account.cancel()}
    }
}
