import QtQuick
import QtQuick.Controls
import "Theme.js" as Theme
import "CardGeometry.js" as Geometry

Item {
    id: root
    objectName: "homeLadder"
    property var feed: client.mycard.ladder
    property bool canOpen: true
    property bool active: false
    required property bool inStudy
    readonly property bool rankingVisible: ranking.visible
    function openRanking() { ranking.open() }
    function closeRanking() { ranking.close() }
    property int page: 0
    property string problem: ""
    readonly property string notice: client.mycard.watchStatus
    onNoticeChanged: {
        if (!notice) problem=""
        else if (client.mycard.busy) { dismiss.stop(); problem=notice }
        else warn(notice)
    }
    // 账号栏与自定义背景下的观战栏共用宽度，书房里的立牌按底图定位。
    function railFor(w) { return Math.max(216, Math.min(285, w * 0.193)) }
    function insetFor(w) { return w<1320 ? 9 : 14 }
    readonly property real rail: railFor(width)
    readonly property real inset: insetFor(width)
    readonly property real rowHeight: (board.height - 59) / 10
    signal deckRequested(var entry)
    signal watchRequested(var game)
    signal listRequested()
    onActiveChanged: {
        if (active) startFeed.restart()
        else {
            startFeed.stop()
            feed.setActive(false)
            problem=""
        }
    }
    Timer { id: startFeed; interval: 200; onTriggered: if(root.active)root.feed.setActive(true) }
    Timer { id: dismiss; interval: 4000; onTriggered: root.problem="" }
    function warn(message) { problem=message; dismiss.restart() }
    FontLoader { id: brand; source: "art/Oxanium.ttf" }
    component Caption: Text {
        color: Theme.text
        font.family: "Microsoft YaHei UI"
        font.pixelSize: 15
        textFormat: Text.PlainText
        verticalAlignment: Text.AlignVCenter
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
    }
    component NumberLabel: Caption { font.family:brand.name; font.bold:true }
    component Hair: Rectangle {
        height: 1; width: parent.width
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position:0; color:"#009ee0ff" }
            GradientStop { position:0.25; color:"#399ee0ff" }
            GradientStop { position:0.75; color:"#399ee0ff" }
            GradientStop { position:1; color:"#009ee0ff" }
        }
    }
    component Hit: MouseArea {
        id: hit
        anchors.fill: parent
        enabled: root.canOpen
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        property string tip: ""
        ToolTip.visible: containsMouse && !!tip
        ToolTip.text: tip
        ToolTip.delay: 450
        Rectangle {
            anchors.fill: parent
            color: hit.pressed ? "#4455acff" : "#2455acff"
            visible: hit.containsMouse
            Rectangle { width:3; height:parent.height*0.65; radius:1.5; anchors.verticalCenter:parent.verticalCenter; color:"#8cdfff" }
        }
    }
    AnimatedDialog {
        id: ranking
        objectName: "rankingDialog"
        modal: true
        inlineHeading: true
        onClosed: root.problem = ""
        width: 458
        height: Math.min(666, root.height - 24)
        contentItem: Item {
            id:board
            objectName:"rankingPanel"
            readonly property bool narrow: width<225
            readonly property var rows: root.feed.players.slice(root.page*10,root.page*10+10)
            readonly property bool stale: rows.length > 0 && !!root.feed.rankStatus
            HomeIcon { objectName:"rankingTrophy";visible:!board.stale;glyph:3;ink:"#ffda91";width:board.narrow?19:22;x:board.narrow?9:12;y:(51-height)/2 }
            Caption {
                visible:!board.stale
                x:board.narrow?34:40; height:51; text:"天梯排行"
                font.bold:true; font.pixelSize:board.narrow?16:18; font.letterSpacing:board.narrow?0:1
            }
            Caption {
                visible:board.stale
                width:pages.x; height:50; text:"更新失败，重试"
                font.pixelSize:14; color:Theme.secondary
                Hit { tip:root.feed.rankStatus; onClicked:root.feed.retry() }
            }
            Row {
                id:pages
                anchors.right:parent.right; anchors.rightMargin:52; spacing:1
                Repeater {
                    model:2
                    delegate: Item {
                        required property int index
                        width:board.narrow?49:55; height:50
                        readonly property bool current:root.page===index
                        Caption {
                            anchors.fill:parent;text:parent.index===0?"1–10":"11–20"
                            font.pixelSize:14;font.bold:parent.current;color:parent.current?"#a3ecff":"#abc1db"
                        }
                        Rectangle { visible:parent.current;anchors.horizontalCenter:parent.horizontalCenter;y:46;width:27;height:2;radius:1;color:"#8ce6ff" }
                        Hit { objectName:"rankPage"+parent.index;onClicked:root.page=parent.index }
                    }
                }
            }
            IconAction {
                objectName: "rankClose"
                anchors.right: parent.right; y: 6
                symbol: "close"; text: "关闭"
                onClicked: ranking.close()
            }
            WheelHandler {
                onWheel: event=>{
                    if(event.angleDelta.y)root.page=event.angleDelta.y<0?1:0
                    event.accepted=true
                }
            }
            Repeater {
                model:board.rows
                delegate: Item {
                    id:row
                    required property int index
                    required property var modelData
                    readonly property int place:modelData.rank
                    readonly property color hue:place===1?"#ffd891":place===2?"#d6e9ff":place===3?"#ffb685":"#a6bcd7"
                    readonly property real leftInset: thumbnail.x+thumbnail.width+(board.narrow?7:11)
                    y:54+index*height;width:board.width;height:root.rowHeight
                    Rectangle {
                        visible:row.place<=3;x:1;width:parent.width-2;height:parent.height-1
                        gradient:Gradient {
                            orientation:Gradient.Horizontal
                            GradientStop { position:0;color:Qt.alpha(row.hue,row.place===1?0.13:0.065) }
                            GradientStop { position:0.75;color:Qt.alpha(row.hue,0.02) }
                            GradientStop { position:1;color:"transparent" }
                        }
                    }
                    Rectangle {
                        visible:row.place<=3; x:1; width:2; height:31
                        anchors.verticalCenter:parent.verticalCenter; color:row.hue
                    }
                    NumberLabel {
                        x:board.narrow?0:3; width:board.narrow?28:30
                        anchors.verticalCenter:parent.verticalCenter; anchors.verticalCenterOffset:row.place<4?0:1
                        text:row.place; color:row.hue; font.pixelSize:row.place<=3?21:16
                    }
                    Item {
                        id:thumbnail
                        x:board.narrow?28:35;y:(parent.height-height)/2
                        width:board.narrow?30:34;height:width;clip:true
                        CardImage {
                            id:art
                            objectName:"rankArt"+row.index
                            thumbnail:true
                            record: {
                                const count=client.cardCount
                                let first=null
                                if(count)for(const code of row.modelData.art){
                                    const card=client.cardInfo(code)
                                    if(card.image)return card
                                    if(!first)first=card
                                }
                                return first
                            }
                            asynchronous:true;mipmap:true;smooth:true
                            width:parent.width*45/35;height:width*1.45
                            anchors.horizontalCenter:parent.horizontalCenter;y:-parent.height*0.32
                        }
                        Caption {visible:!art.imageAvailable;anchors.fill:parent;color:Theme.secondary;font.pixelSize:13;text:row.modelData.deck.replace(/^60/,"").substring(0,2)}
                        Rectangle {anchors.fill:parent;color:"transparent";border.color:"#58c2dafa";radius:2}
                    }
                    Caption {
                        x:row.leftInset;y:parent.height/2-23;width:points.x-x-8;height:23;text:row.modelData.player
                        font.pixelSize:board.narrow?14:15;fontSizeMode:Text.HorizontalFit;minimumPixelSize:12
                        font.weight:row.place<=3?Font.DemiBold:Font.Medium
                        horizontalAlignment:Text.AlignLeft;color:row.place===1?row.hue:"#edf5ff"
                    }
                    Caption {
                        x:row.leftInset;y:parent.height/2+1;width:row.width-x-10;height:20
                        text:row.modelData.deck;font.pixelSize:13;fontSizeMode:Text.HorizontalFit;minimumPixelSize:12;horizontalAlignment:Text.AlignLeft;color:"#98badb"
                    }
                    NumberLabel {
                        id: points
                        objectName:"rankUnit"+row.index
                        anchors.right:parent.right;anchors.rightMargin:13;y:parent.height/2-22;height:23;font.pixelSize:16
                        text:row.modelData.score;color:row.place<=3?row.hue:"#b1d0ee"
                    }
                    Hair {visible:row.index<9;y:parent.height-0.5;opacity:0.52}
                    Hit {
                        objectName:"rankEntry"+row.index
                        tip:row.modelData.player+" · "+row.modelData.deck
                        onClicked: if(row.modelData.link)root.deckRequested(row.modelData)
                                   else root.warn("暂时没有可查看的牌表")
                    }
                }
            }
            Caption {
                anchors.centerIn: parent
                visible: !board.rows.length && !!text
                width:parent.width; height:38
                text:root.feed.rankStatus; color:Theme.secondary; font.pixelSize:14
                Hit { onClicked:root.feed.retry() }
            }
        }
    }

    component MatchPlayer: Item {
        id: side
        required property int index
        required property int gameIndex
        required property var modelData
        readonly property string suffix: gameIndex + "-" + index
        readonly property bool high: modelData.rank > 0 && modelData.rank <= 100
        readonly property color tint: index ? "#e3bcff" : "#91e4ff"
        width: parent.width * 0.46
        height: 44
        x: index ? parent.width - width : 0
        anchors.verticalCenter: parent.verticalCenter
        Caption {
            width: parent.width; height: 23
            font.pixelSize: 16; font.bold: true
            fontSizeMode: Text.HorizontalFit; minimumPixelSize: 12
            text: side.modelData.name
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 23; spacing: side.width < 120 ? 3 : 6
            NumberLabel {
                objectName: "watchRank" + side.suffix
                height: 20; font.pixelSize: side.width < 120 ? 11 : 13
                text: side.modelData.rank > 0 ? "#" + side.modelData.rank : "—"
                color: side.high ? "#ffda91" : "#9cb7d6"
            }
            NumberLabel {
                objectName: "watchScore" + side.suffix
                text: side.modelData.score ?? "—"
                font.pixelSize: 14; color: side.tint; height: 20
            }
            NumberLabel {
                objectName: "watchUnit" + side.suffix
                text: "D.P"; font.pixelSize: 10; font.bold: false
                color: Qt.alpha(side.tint, 0.8); height: 20
                visible: Number.isFinite(side.modelData.score)
            }
        }
    }
    Item {
        id: watch
        objectName: "watchPanel"
        // 左页缎带和金属包角都不占用昵称区域。
        x: root.inStudy ? (root.width + 24) * 0.06 - 12 : root.inset
        y: root.inStudy ? (root.height + 24) * 0.186 - 12 : 84
        width: root.inStudy ? (root.width + 24) * 0.187 : root.rail
        height: root.inStudy ? (root.height + 24) * 0.39 : root.height - 204
        transform: Matrix4x4 {
            matrix: {
                const w = watch.width, h = watch.height
                return root.inStudy ? Geometry.matrix([Qt.point(0,0), Qt.point(w,h*0.04),
                    Qt.point(w,h*0.97), Qt.point(0,h)], w,h) : Qt.matrix4x4()
            }
        }
        readonly property int count: 5
        readonly property real pitch: (height - 50) / count
        Rectangle {
            anchors.fill: parent; anchors.margins: -6
            visible: !root.inStudy; color: "#eb0a1930"; border.color: "#504190c2"
        }
        WatchEye { x: 8; y: 15 }
        Caption { x: 36; height: 50; text: "天梯观战"; font.bold: true; font.pixelSize: 18 }
        Caption {
            anchors.right: parent.right; anchors.rightMargin: 6
            height: 50; color: "#edd5ae"; font.pixelSize: 14
            text: "全部 " + root.feed.games.length + "  ›"
        }
        Hair { y: 49 }
        Rectangle { x: 10; y: 48; width: 46; height: 2; color: "#e6c387" }
        Item { width: parent.width; height: 50; Hit { objectName: "allGames"; onClicked: root.listRequested() } }
        Repeater {
            model: root.feed.games.slice(0, watch.count)
            delegate: Item {
                id: duel
                required property var modelData
                required property int index
                width: watch.width; height: watch.pitch
                y: 50 + index * height
                Repeater {
                    model: duel.modelData.sides
                    delegate: MatchPlayer { gameIndex: duel.index }
                }
                Caption {
                    anchors.centerIn: parent
                    text: go.containsMouse ? "▶" : "VS"
                    font.pixelSize: go.containsMouse ? 13 : 10
                    color: go.containsMouse ? "#9be8ff" : "#8da6be"
                }
                Hair { y: parent.height - 0.5; opacity: 0.75; visible: duel.index !== watch.count - 1 }
                Hit {
                    id: go
                    objectName: "watchGame" + duel.index
                    tip: duel.modelData.sides.map(s => s.name).join("  VS  ")
                    onClicked: root.watchRequested(duel.modelData)
                }
            }
        }
        Caption {
            anchors.centerIn:parent; visible:!!text && !root.feed.games.length; width:parent.width; height:40
            color:Theme.secondary; font.pixelSize:14
            text:root.feed.roomStatus
            Hit { onClicked:root.feed.retry() }
        }
        Rectangle {
            parent: ranking.visible ? board : watch
            z: 2
            visible:!!root.problem
            anchors.centerIn:parent
            width:parent.width-2; height:Math.max(42,warning.implicitHeight+16)
            color:"#f00b1831"
            MouseArea { anchors.fill:parent; onClicked:root.problem="" }
            Caption {
                id:warning
                anchors.centerIn:parent; width:parent.width-18
                text:root.problem; font.pixelSize:14; wrapMode:Text.Wrap
            }
        }
    }
}
