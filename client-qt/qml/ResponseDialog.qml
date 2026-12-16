import "Theme.js" as Theme
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

AnimatedDialog {
    id: dialog
    duelPanel:true
    background: Item {
        DuelPromptFrame {
            anchors.fill: parent
            visible: !dialog.docked
            accent: dialog.effectQuestion ? Theme.gold : Theme.own
        }
    }
    objectName: "responseDialog"
    property var session: client.session
    property bool autoOpen: true
    property bool docked: false
    property bool covered: false
    property real dockWidth: 0
    readonly property real dockHeight: docked ? parent.height-12 : 0
    topPadding: docked ? 0 : 12
    bottomPadding: docked ? 10 : 16
    enter.enabled: !docked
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
    // 底栏将题目与回答横排，右侧优先保证一整行属性和四行种族的空间。
    readonly property bool sideTitle: docked && !effectQuestion && !declarationChoice && !counterChoice
    readonly property int headingSpace: sideTitle ? (dockWidth<760 ? 124 : 164) : 0
    readonly property int columns: Math.max(1,Math.min(optionCount,attributes ? 7
        : docked ? Math.min(9,Math.floor((dockWidth-headingSpace-35)/76)) : 4))
    readonly property int maskHeight:attributes ? (docked ? 54 : 48) : docked ? Math.min(38,Math.floor((dockHeight-20-3*maskGap)/4)) : 40
    readonly property int maskGap:attributes ? 12 : docked ? 5 : 7
    FontMetrics {id:optionFont;font.pixelSize:dialog.docked ? 17 : 16;font.weight:Font.DemiBold}
    readonly property real widest:optionChoice ? Math.ceil(Math.max(0,...(request.options || []).map(o=>optionFont.advanceWidth(o.label)))) : 0
    readonly property real optionWidth:Math.max(docked ? 140 : 106,widest+38)
    readonly property real rowWidth:optionWidth*optionCount+10*(optionCount-1)
    readonly property bool horizontalChoices:optionChoice && optionCount>0 && optionCount<=4 && rowWidth<=Math.min(docked ? 760 : 510,availableSpace-headingSpace-32)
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
    width: docked ? Math.min(dockWidth, headingSpace + (maskChoice ? panelWidth
        : effectQuestion ? (showArt ? 694 : 604) : turnOrderChoice ? 352 : imageChoice ? optionCount*146+28
        : horizontalChoices ? panelWidth : declarationChoice ? 860 : 670))
        : maskChoice || optionChoice ? Math.min(availableSpace,Math.max(218,panelWidth,Math.min(480,optionFont.advanceWidth(choiceTitle)+120)))
        : turnOrderChoice ? 420 : imageChoice ? Math.max(330, (request.options || []).length * 146 + 28) : effectQuestion ? 456 : 590
    height: docked ? dockHeight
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
    RowLayout {
        id: dockTitle
        visible: dialog.sideTitle
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: dialog.headingSpace
        spacing: 18
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6
            Text {
                objectName: "dockChoiceTitle"
                Layout.fillWidth: true
                text: dialog.choiceTitle
                color: Theme.text; font.pixelSize: 19; font.weight: Font.DemiBold
                textFormat: Text.PlainText; horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap; maximumLineCount: 4; elide: Text.ElideRight
                HoverHandler { id: headingHover }
                ToolTip.visible: truncated && headingHover.hovered
                ToolTip.text: text
            }
            Text {
                objectName: dialog.docked ? "maskProgress" : ""
                Layout.alignment: Qt.AlignHCenter
                visible: dialog.maskChoice && dialog.request.max>1
                text: dialog.selected.length+" / "+(dialog.request.max || 1)
                color: Theme.own; font.pixelSize: 18; font.bold: true
            }
        }
        Rectangle {
            Layout.rightMargin: 20
            width: 1; height: 82
            gradient: Gradient {
                GradientStop {position: 0; color: "transparent"}
                GradientStop {position: 0.5; color: Theme.own}
                GradientStop {position: 1; color: "transparent"}
            }
        }
    }
    ColumnLayout {
        anchors.leftMargin: dialog.headingSpace
        enabled: dialog.requestSerial >= 0 && dialog.requestSerial === dialog.incomingRequest.serial
        anchors.fill: parent
        spacing: dialog.docked ? 6 : 10
        RowLayout {
            id:choiceHeading
            visible: !dialog.docked && (dialog.maskChoice || dialog.optionChoice)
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
                objectName:dialog.docked ? "" : "maskProgress"
                visible:dialog.maskChoice && dialog.request.max>1
                text:dialog.selected.length+" / "+(dialog.request.max || 1)
                color:"#a2e5f1";font.pixelSize:15;font.weight:Font.DemiBold
                Layout.rightMargin:3
            }
        }
        RowLayout {
            visible: dialog.turnOrderChoice; Layout.fillWidth: true; Layout.fillHeight: true; spacing: 12
            Layout.maximumHeight: dialog.docked ? 64 : Infinity
            Repeater {
                model: dialog.turnOrderChoice ? (dialog.request.options || []) : []
                delegate: UiButton {
                    id: turnChoice
                    required property var modelData
                    required property int index
                    objectName: "turnOrderChoice-"+index
                    Layout.fillWidth: true; Layout.fillHeight: true
                    focusPolicy: Qt.NoFocus; Accessible.name: modelData.label
                    background: DockFace { ink: turnChoice.index===0 ? Theme.own : Theme.opponent }
                    contentItem: Column {
                        topPadding: dialog.docked ? 0 : 40; spacing: 12
                        Text {
                            width: parent.width; height: dialog.docked ? parent.height : implicitHeight
                            text: turnChoice.modelData.label
                            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                            font.pixelSize: 24; font.bold: true
                            color: turnChoice.index===0 ? Theme.own : Theme.opponent
                        }
                        Text {visible: !dialog.docked; width: parent.width; text: turnChoice.index===0 ? "我方先开始" : "对方先开始"; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 12; color: Theme.muted}
                    }
                    onClicked: if(dialog.requestSerial===dialog.request.serial)dialog.session.answer(dialog.requestSerial,[index])
                }
            }
        }
        RowLayout {
            visible: dialog.imageChoice
            Layout.alignment: Qt.AlignHCenter
            Layout.fillWidth: dialog.docked
            Layout.fillHeight: true
            spacing: 10
            Repeater {
                model: dialog.imageChoice ? (dialog.request.options || []) : []
                delegate: UiButton {
                    id: imageOption
                    required property var modelData
                    required property int index
                    objectName: "imageOption-" + index
                    Layout.fillWidth: dialog.docked
                    Layout.minimumWidth: 90
                    Layout.preferredWidth: 136
                    Layout.preferredHeight: dialog.docked ? 126 : 168
                    Accessible.name: modelData.label
                    focusPolicy: Qt.NoFocus
                    background: DockFace {
                        ink: dialog.request.mode==="position" && !(imageOption.modelData.position & 12) ? Theme.gold : Theme.own
                    }
                    contentItem: Column {
                        spacing: dialog.docked ? 3 : 8
                        Item {
                            width: parent.width; height: dialog.docked ? 88 : 128
                            HandGesture {
                                objectName: "gestureImage-" + imageOption.index
                                anchors.centerIn: parent; width: dialog.docked ? 84 : 116; height: width
                                gesture: imageOption.index + 1
                                visible: dialog.request.mode === "rps"
                            }
                            CardTile {
                                objectName: "positionCard-" + imageOption.index
                                anchors.centerIn: parent; width: dialog.docked ? 60 : 82; height: width*254/177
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
                            color: Theme.text; font.pixelSize: dialog.docked ? 16 : 14; horizontalAlignment: Text.AlignHCenter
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
            GridLayout {
                columns: dialog.docked ? 2 : 1
                Layout.fillWidth:true
                Layout.fillHeight:true
                columnSpacing: 24; rowSpacing: 6
                // 正文独立滚动，底栏右侧的回答按钮不随长卡名移动。
                Flickable {
                    id: questionScroll
                    Layout.fillWidth:true; Layout.fillHeight:true
                    Layout.minimumWidth: 0
                    clip:true; contentWidth:width; contentHeight:questionBody.implicitHeight
                    boundsBehavior:Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar {}
                    Connections {
                        target:dialog
                        function onRequestSerialChanged(){questionScroll.contentY=0}
                    }
                    ColumnLayout {
                        id:questionBody
                        y: dialog.docked ? Math.max(0,(questionScroll.height-height)/2) : 0
                        width:questionScroll.width-8; spacing:6
                        RowLayout {
                            spacing:8
                            Rectangle {width:dialog.docked ? 3 : 7;height:dialog.docked ? 14 : 7;rotation:dialog.docked ? 0 : 45;radius:1;color:Theme.gold}
                            Label {
                                Layout.fillWidth:true;color:Theme.gold;wrapMode:Text.Wrap
                                font.pixelSize:dialog.docked ? 15 : 13;font.weight:Font.DemiBold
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
                            font.weight:Font.DemiBold;font.pixelSize:(dialog.standardEffect ? 19 : 16)+(dialog.docked ? 3 : 0)
                            textFormat:Text.PlainText
                        }
                        Label {
                            visible:dialog.standardEffect
                            Layout.fillWidth:true
                            text:dialog.triggerEffect ? "是否发动诱发效果？" : "是否发动这张卡的效果？"
                            font.pixelSize:dialog.docked ? 17 : 15;color:Theme.secondary
                        }
                        Label {
                            visible:dialog.triggerEffect
                            Layout.fillWidth:true
                            text:"稍后仍会询问其他可发动的效果。"
                            font.pixelSize:12;color:Theme.muted;wrapMode:Text.Wrap
                        }
                    }
                }
                GridLayout {
                    columns: dialog.docked ? 1 : 2
                    rowSpacing: 6; columnSpacing: 10
                    Layout.fillWidth:true
                    Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                    Layout.minimumWidth: dialog.docked ? 146 : 0
                    Layout.maximumWidth: dialog.docked ? 146 : dialog.availableWidth - effectArt.Layout.preferredWidth - 18
                    Repeater {
                        model:!dialog.effectQuestion ? [] : dialog.standardEffect
                            ? (dialog.request.options || []).slice(0,1) : dialog.request.options || []
                        delegate:UiButton {
                            required property var modelData
                            required property int index
                            objectName:"effectAnswer-"+index
                            Layout.fillWidth:true;Layout.preferredWidth:1;Layout.preferredHeight:38
                            primary:index===0
                            background: DockFace { primary: parent.primary; ink: Theme.gold }
                            text:dialog.standardEffect ? "发动效果" : modelData.label
                            font.pixelSize:dialog.docked ? 17 : 15;font.weight:Font.DemiBold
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
            Layout.maximumHeight: dialog.docked ? maskGrid.implicitHeight : Infinity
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
                        background: DockFace {
                            visible: !dialog.attributes
                            ink: flag.ink; selected: flag.highlighted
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
            Layout.maximumHeight: !dialog.docked ? Infinity : dialog.horizontalChoices ? 52
                : dialog.optionChoice && contentHeight>0 ? contentHeight : Infinity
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
                height:dialog.horizontalChoices ? (dialog.docked ? 52 : 46) : Math.max(dialog.optionChoice ? 48 : 58, label.implicitHeight + 20)
                leftPadding:dialog.horizontalChoices ? 4 : 14;rightPadding:leftPadding
                highlighted: dialog.selected.indexOf(index) >= 0
                hoverEnabled:true
                readonly property bool lit:hovered || activeFocus || highlighted
                background: DockFace { selected: choice.highlighted }
                contentItem: Text {
                    id: label
                    text: (choice.highlighted ? (dialog.request.mode === "sort" ? (dialog.selected.indexOf(choice.index) + 1) + ".  " : "✓  ") : "") + choice.modelData.label + (choice.modelData.description ? "\n" + choice.modelData.description : "")
                    color: choice.highlighted ? Theme.own : choice.lit ? "#ffffff" : "#dceeff"
                    horizontalAlignment:dialog.horizontalChoices ? Text.AlignHCenter : Text.AlignLeft
                    verticalAlignment:Text.AlignVCenter
                    wrapMode:Text.Wrap
                    font.pixelSize:(dialog.horizontalChoices ? 16 : 15)+(dialog.docked ? 1 : 0)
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
        GridLayout {
            visible: dialog.declarationChoice
            columns: dialog.docked ? 2 : 1
            Layout.fillWidth: true; Layout.fillHeight: true
            columnSpacing: 22; rowSpacing: 10
            TextField {
                id: declarationInput; objectName: "declarationInput"
                visible: dialog.declarationChoice; Layout.fillWidth: true
                Layout.preferredWidth: dialog.docked ? 302 : -1
                Layout.maximumWidth: dialog.docked ? 302 : Infinity
                Layout.preferredHeight: 44; leftPadding: 38; rightPadding: 36
                color: Theme.text; font.pixelSize: 15
                placeholderText: dialog.docked ? (dialog.request.title || "宣言卡名") + "　输入卡名或完整卡号" : "输入卡名或完整卡号"
                background: Rectangle {
                    radius: 6; color: Theme.input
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
                Layout.maximumHeight: dialog.docked && count===1 ? 66 : Infinity
                model: dialog.declarationMatches
                Label {
                    anchors.centerIn: parent
                    visible: !parent.count; color: Theme.muted
                    text: "没有符合条件的卡片"
                }
                ScrollBar.vertical: ScrollBar {}
                spacing: 4
                delegate: CardSearchResult {
                    implicitHeight: dialog.docked ? 66 : 76
                    objectName: "declareCard-"+modelData.code
                    onHoveredChanged: if(hovered) Window.window.previewOnHover(this, () => client.inspectCode(modelData.code))
                    onClicked: dialog.session.declareCard(dialog.requestSerial,modelData.code)
                }
            }
        }
        RowLayout {
            visible: !dialog.effectQuestion && !dialog.maskChoice && !dialog.counterChoice && !dialog.declarationChoice && (!dialog.immediateChoice || dialog.request.cancelable === true)
            UiButton {
                objectName: "sendResponseButton"
                primary: true
                background: DockFace { primary: true }
                visible: !dialog.immediateChoice
                text: "确认"
                enabled: dialog.selected.length >= (dialog.request.min || 0) && dialog.selected.length <= (dialog.request.max || 1)
                onClicked: dialog.session.answer(dialog.requestSerial, dialog.selected)
            }
            UiButton {
                background: DockFace {}
                text: dialog.request.cancelLabel || "取消选择"
                visible: dialog.request.cancelable || false
                onClicked: dialog.session.cancelRequest(dialog.requestSerial)
            }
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
