import "Theme.js" as Theme
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

AnimatedDialog {
    id: dialog
    duelPanel:true
    background: DuelPromptFrame { accent: dialog.effectQuestion ? Theme.gold : Theme.own }
    objectName: "responseDialog"
    property var session: client.session
    property bool autoOpen: true
    property bool docked: false
    property bool covered: false
    property real dockWidth: 0
    readonly property real dockHeight: docked ? parent.height-12 : 0
    topPadding: docked ? 0 : 12
    bottomPadding: docked ? 10 : 16
    exit.enabled: !docked
    readonly property var incomingRequest: session.request
    // 请求发送后仍保留本次展示，避免退出动画中途切成空请求的文字和尺寸。
    property var request: ({})
    property var selected: []
    property int requestSerial: -1
    readonly property bool effectQuestion: request.message === 12 || request.message === 13
    inlineHeading: docked || effectQuestion || maskChoice || optionChoice
    readonly property bool standardEffect: request.message===12
        && (request.effectDescription===0 || request.effectDescription===221) && !!request.effectName
    readonly property bool triggerEffect: standardEffect && request.effectDescription===221
    readonly property bool showArt: effectQuestion && !!request.effectCode
    readonly property bool imageChoice: request.mode === "rps" || request.mode === "position"
    readonly property bool turnOrderChoice: request.mode === "turnOrder"
    readonly property bool maskChoice: request.mode === "mask"
    readonly property bool counterChoice: request.mode === "counters"
    readonly property bool declarationChoice: request.mode === "declareCard"
    property var declarationMatches: []
    property var counterAmounts: []
    readonly property int counterTotal: counterAmounts.reduce((sum, value) => sum + value, 0)
    readonly property bool immediateChoice: request.min === 1 && request.max === 1
        && request.mode !== "tribute" && request.mode !== "sort"
    readonly property bool optionChoice: immediateChoice && [14,143].includes(request.message)
        && !request.revealedCards?.length && !request.cancelable
    readonly property bool attributes:maskChoice && request.message===141
    readonly property int optionCount:request.options?.length || 0
    readonly property int columns:Math.max(1,Math.min(optionCount,attributes ? 7 : docked ? Math.floor((dockWidth-32)/106) : 4))
    readonly property int maskHeight:attributes ? 48 : docked ? 33 : 40
    readonly property int maskGap:attributes ? 12 : docked ? 5 : 7
    FontMetrics {id:optionFont;font.pixelSize:16;font.weight:Font.DemiBold}
    readonly property real widest:optionChoice ? Math.ceil(Math.max(0,...(request.options || []).map(o=>optionFont.advanceWidth(o.label)))) : 0
    readonly property real optionWidth:Math.max(106,widest+38)
    readonly property real rowWidth:optionWidth*optionCount+10*(optionCount-1)
    readonly property bool horizontalChoices:optionChoice && optionCount>0 && optionCount<=4 && rowWidth<=Math.min(510,availableSpace-32)
        && !request.options.some(o=>o.description || /[\r\n]/.test(o.label))
    readonly property real availableSpace:docked ? dockWidth : (parent?.width || 800)-32
    readonly property real panelWidth:maskChoice ? columns*(attributes ? maskHeight : 108)+(columns-1)*maskGap+40
        : horizontalChoices ? rowWidth+32 : Math.min(510,Math.max(312,widest+80))
    readonly property string choiceTitle:request.title==="选择效果或选项" ? "选择一项" : request.title || "请选择"
    title: effectQuestion ? "效果确认" : (request.title || "等待操作")
    modal: false
    onOpened: client.playUiSound(request.localOnly ? "info" : "question")
    closePolicy: Popup.NoAutoClose
    rightClickEnabled: requestSerial >= 0 && requestSerial === incomingRequest.serial
        && (effectQuestion || selected.length>0 || request.cancelable === true)
    onRightClicked: {
        if(requestSerial !== request.serial)return
        if(effectQuestion)session.answer(requestSerial,[1])
        else if(selected.length)selected=selected.slice(0,-1)
        else if(request.cancelable)session.cancelRequest(requestSerial)
    }
    width: docked ? Math.min(dockWidth, maskChoice ? panelWidth : effectQuestion ? 558
        : turnOrderChoice ? 420 : imageChoice ? optionCount*146+28
        : horizontalChoices ? Math.max(300,panelWidth) : 640)
        : maskChoice || optionChoice ? Math.min(availableSpace,Math.max(218,panelWidth,Math.min(480,optionFont.advanceWidth(choiceTitle)+120)))
        : turnOrderChoice ? 420 : imageChoice ? Math.max(330, (request.options || []).length * 146 + 28) : effectQuestion ? 456 : 590
    height: docked ? (horizontalChoices || (maskChoice && attributes) ? Math.min(116,dockHeight) : dockHeight)
        : maskChoice || optionChoice ? 38+choiceHeading.implicitHeight+14
            + (maskChoice ? maskGrid.implicitHeight : horizontalChoices ? 46 : Math.min(348,Math.max(50,choices.contentHeight)))
        : turnOrderChoice ? 220 : imageChoice ? 240 : request.revealedCards && request.revealedCards.length ? 420 : effectQuestion ? 220
        : immediateChoice ? Math.min(470, Math.max(220, (request.options || []).length * 64 + 120)) : 470
    function syncRequest() {
        selected = []
        counterAmounts = (incomingRequest.options || []).map(() => 0)
        requestSerial = incomingRequest.serial === undefined ? -1 : incomingRequest.serial
        if(requestSerial >= 0 && autoOpen) request = incomingRequest
        syncVisibility()
        if(requestSerial>=0 && optionChoice)choices.positionViewAtBeginning()
        if(requestSerial >= 0 && autoOpen && declarationChoice) {
            declarationInput.clear()
            declarationMatches=client.declarationSearch("")
            declarationInput.forceActiveFocus()
        }
    }
    // 临时查看卡堆只切换可见性，不重置已选种族、宣言输入或滚动位置。
    function syncVisibility() {
        if (!covered && autoOpen && requestSerial>=0 && requestSerial===incomingRequest.serial && request.serial===requestSerial)
            open()
        else close()
    }
    onCoveredChanged: Qt.callLater(syncVisibility)
    onIncomingRequestChanged: Qt.callLater(syncRequest)
    onAutoOpenChanged: Qt.callLater(syncRequest)
    ColumnLayout {
        enabled: dialog.requestSerial >= 0 && dialog.requestSerial === dialog.incomingRequest.serial
        anchors.fill: parent
        spacing: dialog.docked ? 6 : 10
        RowLayout {
            id:choiceHeading
            visible:dialog.maskChoice || dialog.optionChoice || (dialog.docked && !dialog.effectQuestion
                && !dialog.turnOrderChoice && !dialog.declarationChoice && !dialog.counterChoice)
            Layout.fillWidth:true;Layout.bottomMargin:4;spacing:10
            Rectangle {
                width:7;height:7;radius:1;rotation:45;color:"#a5edf7"
                Layout.leftMargin:4;Layout.rightMargin:1
            }
            Text {
                Layout.fillWidth:true
                text:dialog.choiceTitle
                maximumLineCount: dialog.docked ? 2 : 2147483647
                elide: Text.ElideRight
                font.pixelSize:16;font.weight:Font.DemiBold;color:"#eaf6ff"
                wrapMode:Text.Wrap
            }
            Text {
                objectName:"maskProgress"
                visible:dialog.maskChoice && dialog.request.max>1
                text:dialog.selected.length+" / "+(dialog.request.max || 1)
                color:"#a2e5f1";font.pixelSize:15;font.weight:Font.DemiBold
                Layout.rightMargin:3
            }
        }
        RowLayout {
            visible: dialog.turnOrderChoice; Layout.fillWidth: true; Layout.fillHeight: true; spacing: 12
            Repeater {
                model: dialog.turnOrderChoice ? (dialog.request.options || []) : []
                delegate: UiButton {
                    id: turnChoice
                    required property var modelData
                    required property int index
                    objectName: "turnOrderChoice-"+index
                    Layout.fillWidth: true; Layout.fillHeight: true
                    focusPolicy: Qt.NoFocus; Accessible.name: modelData.label
                    background: Rectangle {
                        radius: 8; color: turnChoice.down ? Theme.buttonDown : turnChoice.hovered ? Theme.buttonHover : Theme.button
                        border.width: turnChoice.hovered ? 2 : 1
                        border.color: turnChoice.hovered ? Theme.own : Theme.borderSoft
                        Rectangle {anchors.top: parent.top; anchors.horizontalCenter: parent.horizontalCenter; anchors.topMargin: 18; width: 28; height: 3; radius: 1.5; color: Theme.own}
                    }
                    contentItem: Column {
                        topPadding: dialog.docked ? 26 : 40; spacing: 12
                        Text {width: parent.width; text: turnChoice.modelData.label; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 26; color: Theme.text}
                        Text {width: parent.width; text: turnChoice.index===0 ? "我方先开始" : "对方先开始"; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 12; color: Theme.muted}
                    }
                    onClicked: if(dialog.requestSerial===dialog.request.serial)dialog.session.answer(dialog.requestSerial,[index])
                }
            }
        }
        RowLayout {
            visible: dialog.imageChoice
            Layout.alignment: Qt.AlignHCenter
            Layout.fillHeight: true
            spacing: 10
            Repeater {
                model: dialog.imageChoice ? (dialog.request.options || []) : []
                delegate: UiButton {
                    id: imageOption
                    required property var modelData
                    required property int index
                    objectName: "imageOption-" + index
                    Layout.preferredWidth: 136
                    Layout.preferredHeight: dialog.docked ? 104 : 168
                    Accessible.name: modelData.label
                    focusPolicy: Qt.NoFocus
                    background: Rectangle {
                        radius: 5
                        color: imageOption.down ? Theme.buttonDown : imageOption.hovered ? Theme.buttonHover : Theme.button
                        border.color: imageOption.hovered ? Theme.own : Theme.borderSoft
                    }
                    contentItem: Column {
                        spacing: dialog.docked ? 3 : 8
                        Item {
                            width: parent.width; height: dialog.docked ? 72 : 128
                            HandGesture {
                                objectName: "gestureImage-" + imageOption.index
                                anchors.centerIn: parent; width: dialog.docked ? 70 : 116; height: width
                                gesture: imageOption.index + 1
                                visible: dialog.request.mode === "rps"
                            }
                            CardTile {
                                objectName: "positionCard-" + imageOption.index
                                anchors.centerIn: parent; width: dialog.docked ? 49 : 82; height: width*254/177
                                visible: dialog.request.mode === "position"
                                compact: true; enabled: false
                                rotation: (imageOption.modelData.position & 12) ? -90 : 0
                                cardData: (imageOption.modelData.position & 10)
                                    ? {kind: "hidden", known: false, faceDown: true}
                                    : client.cardInfo(imageOption.modelData.code || 0)
                            }
                        }
                        Text {
                            width: parent.width; text: imageOption.modelData.label
                            color: Theme.text; font.pixelSize: 14; horizontalAlignment: Text.AlignHCenter
                        }
                    }
                    onClicked: if(dialog.requestSerial === dialog.request.serial)
                        dialog.session.answer(dialog.requestSerial, [index])
                }
            }
        }
        GridView {
            visible: (dialog.request.revealedCards || []).length>0
            Layout.fillWidth: true;Layout.preferredHeight: 230;clip: true
            cellWidth: 110;cellHeight: 150;model: dialog.request.revealedCards || []
            ScrollBar.vertical: ScrollBar {}
            delegate: CardTile {
                required property var modelData
                width: 96;height: width*254/177;compact: true
                cardData: client.cardInfo(modelData.code)
                previewByCode: true
            }
        }
        RowLayout {
            visible:dialog.effectQuestion
            Layout.fillWidth:true
            Layout.fillHeight:true
            spacing:18
            CardTile {
                id: effectArt
                objectName:"effectSourceCard"
                visible:dialog.showArt
                readonly property real artHeight: dialog.docked ? dialog.dockHeight-20 : 158
                Layout.preferredHeight:artHeight
                Layout.preferredWidth:Math.round(artHeight*177/254)
                compact:true
                cardData:dialog.showArt ? client.cardInfo(dialog.request.effectCode) : ({empty:true})
                previewByCode: true
            }
            ColumnLayout {
                Layout.fillWidth:true
                Layout.fillHeight:true
                spacing:6
                // 长卡名和多行询问在正文内滚动，回答按钮始终贴底。
                Flickable {
                    id: questionScroll
                    Layout.fillWidth:true; Layout.fillHeight:true
                    clip:true; contentWidth:width; contentHeight:questionBody.implicitHeight
                    boundsBehavior:Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar {}
                    Connections {
                        target:dialog
                        function onRequestSerialChanged(){questionScroll.contentY=0}
                    }
                    ColumnLayout {
                        id:questionBody
                        width:questionScroll.width-8; spacing:dialog.docked ? 2 : 6
                        RowLayout {
                            spacing:8
                            Rectangle {width:7;height:7;rotation:45;radius:1;color:Theme.gold}
                            Label {
                                Layout.fillWidth:true;color:Theme.gold;wrapMode:Text.Wrap
                                font.pixelSize:13;font.weight:Font.DemiBold
                                text:dialog.standardEffect ? [dialog.request.effectZone,
                                    dialog.triggerEffect ? "诱发效果" : "卡片效果"].filter(t=>t && t!=="描述未收录").join("  ·  ")
                                    : dialog.request.message===12 ? "卡片效果" : "请确认"
                            }
                        }
                        Label {
                            objectName:"effectQuestionText"
                            Layout.fillWidth:true
                            text:dialog.standardEffect ? dialog.request.effectName : dialog.request.title || ""
                            wrapMode:Text.Wrap; color:Theme.text
                            font.weight:Font.DemiBold;font.pixelSize:dialog.standardEffect ? 19 : 16
                            textFormat:Text.PlainText
                        }
                        Label {
                            visible:dialog.standardEffect
                            Layout.fillWidth:true
                            text:dialog.triggerEffect ? "是否发动诱发效果？" : "是否发动这张卡的效果？"
                            font.pixelSize:15;color:Theme.secondary
                        }
                        Label {
                            visible:dialog.triggerEffect
                            Layout.fillWidth:true
                            text:"稍后仍会询问其他可发动的效果。"
                            font.pixelSize:12;color:Theme.muted;wrapMode:Text.Wrap
                        }
                    }
                }
                RowLayout {
                    spacing:10
                    Layout.fillWidth:true
                    // 无卡图时也保持操作行的位置。
                    Layout.alignment: Qt.AlignRight
                    Layout.maximumWidth: dialog.availableWidth - effectArt.Layout.preferredWidth - 18
                    Repeater {
                        model:!dialog.effectQuestion ? [] : dialog.standardEffect
                            ? (dialog.request.options || []).slice(0,1) : dialog.request.options || []
                        delegate:UiButton {
                            required property var modelData
                            required property int index
                            objectName:"effectAnswer-"+index
                            Layout.fillWidth:true;Layout.preferredWidth:1;Layout.preferredHeight:38
                            primary:index===0
                            background: Rectangle {
                                radius: 5
                                color: parent.primary ? (parent.down ? "#e1b574" : parent.hovered ? "#ffedbf" : Theme.gold)
                                    : parent.down ? Theme.buttonDown : parent.hovered ? Theme.buttonHover : Theme.button
                                border.color: parent.activeFocus ? Theme.text : parent.primary ? "#fff0c6" : Theme.borderSoft
                            }
                            text:dialog.standardEffect ? "发动效果" : modelData.label
                            font.pixelSize:15;font.weight:Font.DemiBold
                            property int pressedSerial:-1
                            onPressed:pressedSerial=dialog.requestSerial
                            onClicked:if(pressedSerial===dialog.incomingRequest.serial)
                                dialog.session.answer(pressedSerial,[modelData.index ?? index])
                        }
                    }
                    DuelActionLabel {
                        objectName:"effectDeclineHint"
                        visible:dialog.standardEffect
                        enabled:false
                        Layout.fillWidth:true;Layout.preferredWidth:1;Layout.preferredHeight:38
                        text:"不发动"
                        font.pixelSize:15
                        Accessible.name:"右键"+text
                    }
                }
            }
        }
        Label { visible: !dialog.maskChoice && !dialog.effectQuestion && !dialog.immediateChoice && !dialog.declarationChoice; text: "已选 " + (dialog.counterChoice ? dialog.counterTotal : dialog.selected.length) + " / " + (dialog.counterChoice ? dialog.request.counterRequired : (dialog.request.max || 1)); color: Theme.own }
        Flickable {
            visible: dialog.maskChoice
            Layout.fillWidth:true; Layout.fillHeight:true
            contentWidth:width; contentHeight:maskGrid.implicitHeight
            clip:true; boundsBehavior:Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar {}
            Connections {
                target:dialog
                function onRequestSerialChanged(){maskViewport.contentY=0}
            }
            id:maskViewport
            GridLayout {
                id:maskGrid
                anchors.horizontalCenter: parent.horizontalCenter
                width:dialog.attributes ? implicitWidth : maskViewport.width-8
                columns:dialog.columns
                rowSpacing:dialog.maskGap;columnSpacing:dialog.maskGap
                Repeater {
                    model: dialog.maskChoice ? dialog.request.options : []
                    delegate: UiButton {
                        id:flag
                        required property var modelData
                        required property int index
                        objectName: "maskChoice-" + index
                        Layout.fillWidth:!dialog.attributes
                        Layout.preferredWidth:dialog.attributes ? dialog.maskHeight : 108
                        Layout.preferredHeight:dialog.maskHeight
                        leftPadding:2;rightPadding:2
                        text: modelData.label; highlighted: dialog.selected.indexOf(index) >= 0
                        readonly property color ink:"#98e7f6"
                        readonly property bool lit:hovered || activeFocus || highlighted
                        Accessible.name:text
                        background:Rectangle {
                            visible:!dialog.attributes
                            radius:10
                            color:Qt.tint("#102239",Qt.alpha(flag.ink,flag.highlighted ? 0.36 : flag.lit ? 0.21 : 0.09))
                            border.width:flag.highlighted ? 2 : 1
                            border.color:Qt.alpha(flag.ink,flag.lit ? 1 : 0.54)
                            Behavior on color {ColorAnimation {duration:90}}
                        }
                        contentItem:Text {
                            visible:!dialog.attributes
                            text:flag.text;color:flag.lit ? "#ffffff" : flag.ink
                            font.pixelSize:15;font.weight:Font.DemiBold
                            fontSizeMode:Text.HorizontalFit;minimumPixelSize:12
                            horizontalAlignment:Text.AlignHCenter;verticalAlignment:Text.AlignVCenter
                        }
                        Loader {
                            anchors.fill:parent
                            active:dialog.attributes
                            sourceComponent:AttributeBadge {
                                attribute:1 << flag.modelData.attributeIndex
                                label:flag.text
                                selected:flag.highlighted
                                hovered:flag.hovered || flag.visualFocus
                            }
                        }
                        Rectangle {
                            visible:!dialog.attributes && flag.highlighted
                            anchors.right:parent.right;anchors.bottom:parent.bottom
                            width:17;height:17;radius:9;color:flag.ink;border.color:"#102239"
                            Text {anchors.centerIn:parent;text:"✓";color:"#081a30";font.bold:true;font.pixelSize:12}
                        }
                        property int pressedSerial:-1
                        onPressed:pressedSerial=dialog.requestSerial
                        onClicked: {
                            if(pressedSerial!==dialog.requestSerial || dialog.requestSerial !== dialog.incomingRequest.serial) return
                            let values = dialog.selected.slice()
                            const at = values.indexOf(index)
                            if(at >= 0) values.splice(at, 1)
                            else if(values.length < dialog.request.max) values.push(index)
                            dialog.selected = values
                            if(values.length === dialog.request.max) dialog.session.answer(dialog.requestSerial, values)
                        }
                    }
                }
            }
        }
        GridView {
            visible: dialog.counterChoice; Layout.fillWidth: true; Layout.fillHeight: true; clip: true
            cellWidth: 135; cellHeight: 225; model: dialog.counterChoice ? dialog.request.options : []
            ScrollBar.vertical: ScrollBar {}
            delegate: Column {
                required property var modelData
                required property int index
                width: 125; spacing: 4
                CardTile { width: 100; height: width * 254 / 177; anchors.horizontalCenter: parent.horizontalCenter; compact: true; cardData: client.cardInfo(modelData.code) }
                Text { width: parent.width; text: modelData.label; color: Theme.text; elide: Text.ElideRight; horizontalAlignment: Text.AlignHCenter }
                Row {
                    spacing: 4
                    UiButton { width: 36; height: 32; text: "−"; enabled: (dialog.counterAmounts[index] || 0) > 0; onClicked: dialog.adjustCounter(index, -1) }
                    Text { width: 43; height: 32; verticalAlignment: Text.AlignVCenter; horizontalAlignment: Text.AlignHCenter; color: Theme.selected; text: (dialog.counterAmounts[index] || 0) + "/" + modelData.available }
                    UiButton { objectName: "counterPlus-"+index; width: 36; height: 32; text: "+"; enabled: (dialog.counterAmounts[index] || 0) < modelData.available; onClicked: dialog.adjustCounter(index, 1) }
                }
            }
        }
        ListView {
            id: choices
            visible: !dialog.effectQuestion && !dialog.imageChoice && !dialog.turnOrderChoice && !dialog.maskChoice && !dialog.counterChoice && !dialog.declarationChoice
            Layout.fillWidth: true; Layout.fillHeight: true
            clip: true
            model: dialog.request.options || []
            orientation:dialog.horizontalChoices ? ListView.Horizontal : ListView.Vertical
            spacing: dialog.horizontalChoices ? 10 : 6
            interactive:!dialog.horizontalChoices && contentHeight>height
            ScrollBar.vertical: ScrollBar {policy:choices.interactive ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff}
            delegate: ItemDelegate {
                id: choice
                required property var modelData
                required property int index
                objectName: "responseOption-" + index
                width:dialog.horizontalChoices ? (choices.width-choices.spacing*(dialog.optionCount-1))/Math.max(1,dialog.optionCount) : choices.width
                height:dialog.horizontalChoices ? 46 : Math.max(dialog.optionChoice ? 48 : 58, label.implicitHeight + 20)
                leftPadding:dialog.horizontalChoices ? 4 : 14;rightPadding:leftPadding
                highlighted: dialog.selected.indexOf(index) >= 0
                hoverEnabled:true
                readonly property bool lit:hovered || activeFocus || highlighted
                background: Rectangle {
                    radius: 11
                    color: choice.down ? "#344e69" : choice.lit ? "#284765" : "#9a223958"
                    border.color: choice.highlighted ? Theme.selected : choice.lit ? "#a3edfa" : "#577299ba"
                    border.width: choice.highlighted ? 2 : 1
                    Behavior on color {ColorAnimation {duration:85}}
                    Behavior on border.color {ColorAnimation {duration:85}}
                }
                contentItem: Text {
                    id: label
                    text: (choice.highlighted ? (dialog.request.mode === "sort" ? (dialog.selected.indexOf(choice.index) + 1) + ".  " : "✓  ") : "") + choice.modelData.label + (choice.modelData.description ? "\n" + choice.modelData.description : "")
                    color: choice.highlighted ? Theme.own : choice.lit ? "#ffffff" : "#dceeff"
                    horizontalAlignment:dialog.horizontalChoices ? Text.AlignHCenter : Text.AlignLeft
                    verticalAlignment:Text.AlignVCenter
                    wrapMode:Text.Wrap
                    font.pixelSize:dialog.horizontalChoices ? 16 : 15
                    font.weight:dialog.horizontalChoices ? Font.DemiBold : Font.Normal
                }
                property int pressedSerial:-1
                onPressed:pressedSerial=dialog.requestSerial
                onClicked: {
                    if(pressedSerial!==dialog.requestSerial || dialog.requestSerial!==dialog.incomingRequest.serial) return
                    if(dialog.immediateChoice) {
                        dialog.session.answer(dialog.requestSerial, [index])
                        return
                    }
                    let values = dialog.selected.slice()
                    const at = values.indexOf(index)
                    if(at >= 0) values.splice(at, 1)
                    else if(dialog.request.max === 1) values = [index]
                    else if(values.length < dialog.request.max) values.push(index)
                    dialog.selected = values
                    if(modelData.code) client.inspectCode(modelData.code)
                }
            }
        }
        TextField {
            id: declarationInput; objectName: "declarationInput"
            visible: dialog.declarationChoice; Layout.fillWidth: true
            Layout.preferredHeight: 40; leftPadding: 38; rightPadding: 36
            color: Theme.text; font.pixelSize: 15
            placeholderText: dialog.docked ? (dialog.request.title || "宣言卡名") + "　输入卡名或完整卡号" : "输入卡名或完整卡号"
            background: Rectangle {
                radius: 9; color: Theme.input
                border.color: declarationInput.activeFocus ? Theme.own : Theme.borderSoft
            }
            ControlIcon { kind: "search"; ink: Theme.muted; x: 11; anchors.verticalCenter: parent.verticalCenter; width: 18; height: width }
            IconAction {
                symbol: "close"; text: "清空搜索"; iconSize: 16; visible: declarationInput.text.length > 0
                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                onClicked: { declarationInput.clear(); declarationInput.forceActiveFocus() }
            }
            onTextChanged: if(dialog.declarationChoice) dialog.declarationMatches=client.declarationSearch(text)
        }
        ListView {
            visible: dialog.declarationChoice; Layout.fillWidth: true; Layout.fillHeight: true; clip: true
            model: dialog.declarationMatches
            Label {
                anchors.centerIn: parent
                visible: !parent.count; color: Theme.muted
                text: "没有符合条件的卡片"
            }
            ScrollBar.vertical: ScrollBar {}
            spacing: 4
            delegate: CardSearchResult {
                objectName: "declareCard-"+modelData.code
                onHoveredChanged: if(hovered) Window.window.previewOnHover(this, () => client.inspectCode(modelData.code))
                onClicked: dialog.session.declareCard(dialog.requestSerial,modelData.code)
            }
        }
        RowLayout {
            visible: !dialog.effectQuestion && !dialog.maskChoice && !dialog.counterChoice && !dialog.declarationChoice && (!dialog.immediateChoice || dialog.request.cancelable === true)
            UiButton {
                objectName: "sendResponseButton"
                visible: !dialog.immediateChoice
                text: "确认"
                enabled: dialog.selected.length >= (dialog.request.min || 0) && dialog.selected.length <= (dialog.request.max || 1)
                onClicked: dialog.session.answer(dialog.requestSerial, dialog.selected)
            }
            UiButton { text: dialog.request.cancelLabel || "取消选择"; visible: dialog.request.cancelable || false; onClicked: dialog.session.cancelRequest(dialog.requestSerial) }
            Item { Layout.fillWidth: true }
        }
    }
    Label {
        parent: dialog.background
        y: dialog.docked ? -height-5 : parent.height+5
        width: parent.width
        visible: !!text; text: dialog.requestSerial === dialog.incomingRequest.serial ? dialog.session.error : ""
        color: Theme.error; padding: 6; textFormat: Text.PlainText
        wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
        background: Rectangle { color: Theme.panelRaised; radius: 6 }
        HoverHandler { id: errorHover }
        ToolTip.visible: truncated && errorHover.hovered
        ToolTip.text: text
    }
    function adjustCounter(index, delta) {
        if(requestSerial !== incomingRequest.serial) return
        let amounts = counterAmounts.slice()
        amounts[index] = Math.max(0, Math.min(request.options[index].available, amounts[index] + delta))
        counterAmounts = amounts
        if(counterTotal === request.counterRequired) session.answerCounters(requestSerial, amounts)
    }
}
