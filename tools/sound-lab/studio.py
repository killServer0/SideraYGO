"""录音台清单。前三项与第五版试听顺序一致，扩展位不计入客户端进度。"""

from build import read_classic
from round4 import CUES, clip

SCRIPT = """
核心动作
summon 通常召唤 召唤！ 咻——　气流向外展开
activate 效果发动 效果发动！ 叮、叮！　第二声稍高
negate 无效 无效！ 滋、滋——　第二声迅速收住
牌桌操作
draw 抽卡 抽卡！ 唰！　干脆地抽走
shuffle 洗牌 洗切卡组。 沙沙沙　轻快地连三下
set 盖卡 盖放一张卡。 啪。　轻轻落下
flip 翻开 翻开！ 刷、嗒　先挑起再落下
reveal 展示卡片 展示这张卡。 噌！　短促地亮一下
cardpick 拿起卡片 拿起。 嗒　轻轻挑起舌尖
carddrop 放下卡片 放下。 啪　比拿起更低
召唤与效果
specialsummon 特殊召唤 特殊召唤！ 呜——咻！　由低向高
token 衍生物 衍生物登场！ 啵！　轻巧弹出
chain 连锁 连锁！ 咔、锵！　两声扣合
target 取对象 选择对象！ 滴！　短而集中
equip 装备 装备！ 咔嗒！　扣紧
addcounter 放置指示物 加一个。 叮！　音高上扬
removecounter 移除指示物 移除一个。 咚！　音高下落
战斗与生命值
attack 攻击 攻击！ 呼——啪！　向前发力
directattack 直接攻击 直接攻击！ 咻——轰！　重音落在最后
destroyed 破坏 破坏！ 咔嚓！　碎开
banished 除外 除外！ 嗖——　逐渐远去
damage 受到伤害 受到伤害！ 嘭！　低而短
gainlp 回复生命值 生命值回复！ 叮铃——　向上滑
回合与随机事件
nextturn 回合开始 我的回合！ 当——　稳稳起声
phase 阶段切换 进入下一阶段。 嗒、叮　短促过渡
coinflip 抛硬币 抛硬币！ 叮啷！　弹起再落下
diceroll 掷骰子 掷骰子！ 哒哒、嗒　最后一下放慢
房间与界面
question 响应询问 要连锁吗？ 嗯？　轻轻上挑
info 信息提示 请确认。 叮。　柔和提醒
button 按钮 确认。 哒　尽量短
menu 菜单 打开菜单。 咻　轻轻掠过
playerenter 玩家进入 对手来了。 叮咚！　欢迎提示
chatmessage 聊天消息 新消息。 啵啵　轻声两下
扩展配音
ritual 仪式召唤 仪式召唤！ 嗡——当！　庄重
fusion 融合召唤 融合召唤！ 呼——轰！　由远到近
synchro 同调召唤 同调召唤！ 叮叮叮——咻！　逐级升高
xyz 超量召唤 超量召唤！ 呜——咚！　向中心汇聚
pendulum 灵摆召唤 灵摆召唤！ 滴答、滴答　左右交替
link 连接召唤 连接召唤！ 嗒、嗒、锵！　最后扣合
resolve 连锁处理 连锁处理！ 咔——嗒　收束
pay 支付生命值 支付生命值。 嘟——　短暂下降
"""


def catalog(directory):
    items = []
    for line in SCRIPT.strip().splitlines():
        if ' ' not in line:
            group = line
            continue
        name, title, line, sound = line.split(' ', 3)
        extra = group == '扩展配音'
        item = dict(name=name, title=title, line=line, sound=sound, group=group, extra=extra)
        if not extra and name not in CUES:
            y = read_classic(directory / (name + '.wav'))
            reference = clip(y, -22, title)
            del reference['raw']
            # 掷骰子等瞬态短音只作节奏参考，限制增益以免满音量削波。
            reference['matched'] = min(reference['matched'], .9)
            item['reference'] = reference
        items.append(item)
    if [item['name'] for item in items[:3]] != list(CUES):
        raise ValueError('前三个录音位与连段不一致')
    if {p.stem for p in directory.glob('*.wav')} != {i['name'] for i in items if not i['extra']}:
        raise ValueError('录音清单需要和资源快照同步')
    return items
