.pragma library

// 与尺寸预览共用百分比。全局下限只作用于窗口倍率，各组在此基础上独立调整。
var baseSizes = {all:100, bottom:100, hud:100, chat:100, effect:100, cue:100, clock:100, buttons:100, home:100, floor:false}
var duelSizes = Object.assign({}, baseSizes, {all:80, bottom:90, hud:103, chat:90, effect:90, cue:120, clock:90, buttons:120, floor:true})
var homeSizes = Object.assign({}, baseSizes, {all:120, hud:120, home:81, floor:true})
function windowScale(width, height, sizes) {
    const ratio = Math.min(width / 1280, height / 940) * sizes.all / 100
    return Math.min(width / 1100, height / 760, Math.max(sizes.floor ? 0.85 : 0, ratio))
}

// 全客户端共用的界面材质与状态色；卡图、玩家身份和操作状态各自保留语义。
var canvas = "#070e22"
var panel = "#e516223e"
var panelRaised = "#f41b2a49"
var header = "#542a4164"
var border = "#544e729e"
var borderSoft = "#446b89af"
var text = "#eff5ff"
var secondary = "#c3d4ed"
var muted = "#9db2cf"
var disabledText = "#8395b1"
var input = "#da0d1932"
var chatOwn = "#243f58"
// 星海对局共用的玻璃、操作状态与聊天色。透明度只作用于底板。
var glassEdge = "#56c4e1f8"
var glassGlint = "#87d5efff"
var glassLine = "#36d3e6fa"
var glassRadius = 7
var actionRadius = 5
var actionHeight = 40
var actionFont = 16
var titleFont = 22
var glassRailOpacity = 0.54
var glassReadOpacity = 0.68
var glassControlOpacity = 0.62
var handDockInset = 12
var quietFlag = "#b5c5d6"
var flagHover = "#ff9ca7"
var bubbleSelf = "#3861c8ec"
var bubblePeer = "#24c7cfee"
var bubbleObserver = "#28a3bde0"
var chatNotice = "#92a8bd"
var button = "#d91b2c4b"
var buttonHover = "#324b72"
var buttonDown = "#132340"
var buttonDisabled = "#aa17223b"
var danger = "#994b55"
var dangerHover = "#b65d67"
var dangerDown = "#7c3842"
var dangerBorder = "#c77b83"
var own = "#9deafa"
var opponent = "#ffacb2"
var gold = "#f7d498"
var primaryInk = "#0e2040"
var primaryDown = "#83bfed"
var error = "#f0b2a7"
var number = "#f1f5ff"
var tunerLevel = "#50ffcf"
var increased = "#ade8d1"
var decreased = "#edb0a8"
var link = "#a4c9ff"
var badge = "#ed0c1933"
var badgeBorder = "#593c6598"
var hud = "#e7182646"
var hudBorder = "#6089a3ca"
var stageTop = "#2809142e"
var stageMiddle = "#4b0c1936"
var stageBottom = "#380c132e"
var defaultFieldTransparency = 50
var defaultSidebarTransparency = 50
var field = "#142748"
var fieldBorder = "#61517aa3"
var fieldCell = "#213e62"
var fieldSide = "#244666"
var fieldLine = "#585f83a8"
var fieldOwnCorner = "#82e9e2"
var fieldOpponentCorner = "#ffa2ac"

// 动画的色彩强度独立于界面装饰色，浅色卡图上仍需能清楚辨认。
var available = "#fff096"
var active = "#a5f5ff"
var relation = "#ff36b3"
var relationShadow = "#101627"
var relationHighlight = "#ffffff"
function backSource(path, known) {
    return path ? "image://cardtone/" + (known ? "cover/" : "back/") + encodeURIComponent(path) : ""
}
function extraDeckType(card) {
    return !!(Number(card?.type) & (0x40 | 0x2000 | 0x800000 | 0x4000000))
}
function backIndex(player, location, card) {
    // 未知牌仅依据公开的区域和当前视角选色，绝不从隐藏卡号、推测或移动历史推断来源。
    const extra = location === 64 || (location !== 1 && location !== 2 && card?.known !== false
        && card?.kind !== "hidden" && !card?.inferred && extraDeckType(card))
    return (player === 1 ? 2 : 0) + (extra ? 1 : 0)
}
// 录像可直接看双方手牌，不改变实战中这张牌是否公开的记录。
function showsKnownBack(card, opponentHand, replayMode) {
    if (card.empty || card.known === false || card.kind === "hidden") return false
    return opponentHand ? !replayMode && !card.publicHand : card.faceDown === true
}
var selected = "#adffe2"
var operable = "#ffd360"
var outlineShadow = "#c01b2930"

// 窗口外的独立组件（如资源更新器）沿用默认星海色。
function surface(win) { return win?.appearance?.surface ?? panel }
function accent(win) { return win?.appearance?.accent ?? own }
