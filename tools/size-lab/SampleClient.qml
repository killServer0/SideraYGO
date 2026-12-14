import QtQuick

// 只给界面提供静态样例，不连接房间、读写玩家目录或加载账号。
QtObject {
    id: sample
    property bool homeMode: false
    property bool liveMode: !homeMode
    property string error: ""
    property string feedback: ""
    property int hoveredInstance: 0
    property var hoveredCard: ({})
    property var hoveredPosition: ({})
    property var selectedInstances: []
    property bool selecting: false
    property bool canConfirm: false
    property int selectedCount: 0
    property int cardCount: cards.length
    property var assets: ({cover:"",drawFieldSpell:false})
    property var banlists: []
    property url deckDirectory
    property url replayDirectory
    property int screenMode: 0
    signal libraryWarning(string message)
    signal roomDeckStored(url file)
    function playUiSound() {}
    function hoverCard() {}
    function inspectCode() {}
    function inspectEffect() {}
    function effectContext() {return {}}
    function deckFiles() {return []}
    function replayFiles() {return []}
    function deckSearch() {return cards.map(c=>cardInfo(c.code))}
    function declarationFlags() {return []}
    readonly property var cards: [
        {code:14558127,name:"灰流丽",typeLabel:"调整 / 效果",level:3,attribute:"炎",race:"不死族",
         stats:"ATK 0 / DEF 1800",attack:0,defense:1800,
         text:"这个卡名的效果 1 回合只能使用 1 次。\n①：包含以下效果的效果发动时，可以丢弃手牌的这张卡发动。那个效果无效。\n●从卡组把卡加入手牌。\n●从卡组把怪兽特殊召唤。\n●从卡组把卡送去墓地。"},
        {code:89631139,name:"青眼白龙",level:8,attack:3000,defense:2500},
        {code:46986414,name:"黑魔术师",level:7,attack:2500,defense:2100},
        {code:83764718,name:"死者苏生",kind:"spell"},
        {code:53129443,name:"黑洞",kind:"spell"},
        {code:10045474,name:"无限泡影",kind:"trap"}
    ]
    function cardInfo(code) {
        const c=cards.find(x=>x.code===code) || cards[0]
        return Object.assign({kind:"monster",limit:3,known:true,faceDown:false,
                              type:c.kind==="spell"?2:c.kind==="trap"?4:1,
                              image:labPictures.includes(c.code+".jpg") ? Qt.resolvedUrl("../../build/dev-data/pics/"+c.code+".jpg").toString() : ""},c)
    }
    function pile(n,base,player,location,hidden=false) {
        return Array.from({length:n},(_,i)=>Object.assign(
            hidden ? {kind:"hidden",known:false} : cardInfo(cards[(base+i)%cards.length].code),
            {instance:base+i,relativePlayer:player,location,sequence:i}))
    }
    property var detail: cardInfo(cards[0].code)
    property var scene: ({
        ownHand:homeMode?[]:pile(5,120,0,2),opponentHand:homeMode?[]:pile(5,130,1,2,true),
        ownMonsters:homeMode?[]:[null,pile(1,139,0,4)[0]],opponentMonsters:homeMode?[]:[null,null,pile(1,152,1,4)[0]],
        ownGrave:homeMode?[]:pile(8,180,0,16),opponentGrave:homeMode?[]:pile(9,210,1,16),
        ownBanished:homeMode?[]:pile(2,240,0,32),opponentBanished:homeMode?[]:pile(2,250,1,32),
        ownDeck:pile(homeMode?40:33,300,0,1,true),opponentDeck:homeMode?[]:pile(35,400,1,1,true),
        ownExtra:pile(15,500,0,64,homeMode),opponentExtra:homeMode?[]:pile(2,600,1,64)
    })
    property QtObject session: QtObject {
        signal changed()
        signal replayReset()
        signal animationRequested(var event)
        signal sideStarted()
        function setAnimationBusy() {}
        property bool active: !sample.homeMode
        property bool inDuel: active
        property bool joined: active
        property bool observer: false
        property bool ready: false
        property bool host: false
        property bool siding: false
        property bool sideSubmitted: false
        property bool practiceMode: false
        property bool replayMode: sample.screenMode===2
        property bool replayPlaying: false
        property int replayLength: 112
        property int replayPosition: 27
        property int replaySpeed: 1
        property int replayTurnCount: 6
        property int chainMode: 3
        property int unsavedReplayCount: 0
        property var replays: []
        property var players: []
        property var messages: []
        property string error: ""
        property string status: ""
        property var info: ({ownName:"星海旅人",opponentName:"夜航星",ownLP:7500,opponentLP:6200,
            started:true,firstPlayer:0,turnPlayer:0,gameNumber:1,turn:3,timeLimit:180,ownTime:144,opponentTime:87,
            phase:4,phaseName:"主要阶段 1",chainLinks:sample.homeMode?[]:[
                {number:1,code:83764718,location:8,player:0},{number:2,description:-1,code:14558127,location:2,player:1}]})
        property var request: sample.homeMode || replayMode ? ({}) :
            ({serial:6,message:16,respondingToChain:true,options:[{index:0,location:2,instance:120},{index:1,decline:true}]})
        property var chatEntries: [
            {side:"system",role:"系统",author:"系统",text:"欢迎来到房间，请保持良好的对局礼仪。"},
            {side:"opponent",role:"对方",author:"夜航星",text:"准备好了吗？"},
            {side:"own",role:"我方",author:"星海旅人",self:true,text:"你好，请多指教！"}]
    }
    property QtObject engine: QtObject {
        property bool busy: false
        property bool hosting: false
        property bool canSavePractice: false
        property bool canUndo: false
        property bool hasPracticeReplay: false
        property bool hasPracticeUndo: false
        property string status: ""
        property string error: ""
    }
    property QtObject mycard: QtObject {
        signal changed()
        property bool busy: false
        property bool matching: false
        property bool loggedIn: false
        property bool historyLoading: false
        property bool historyHasMore: false
        property string username: ""
        property string status: ""
        property string error: ""
        property var history: []
    }
    property QtObject deckEditor: QtObject {
        signal changed()
        property string title: "星海练习卡组"
        property string error: ""
        property string file: ""
        property string draftFile: ""
        property var fileTimes: ({})
        property bool siding: false
        property bool dirty: false
        readonly property bool canUndo: false
        property string sideHint: ""
        property bool sideValid: false
        property bool hasUnsavedDraft: false
        property var banlists: []
        property int banlistIndex: 0
        property var sections: [40,15,15].map((n,i)=>({name:["主卡组","额外卡组","Side"][i],cards:sample.pile(n,700+50*i,0,1)}))
        property var data: ({main:sections[0].cards,extra:sections[1].cards,side:sections[2].cards})
        function cardLimit(){return 3}
    }
}
