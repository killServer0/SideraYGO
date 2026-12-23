#include "continuous_shadow.h"

namespace sidera::engine {
// 在独立场面上只走到特召手续的首道问题。中途发生移动、公开信息或遇到
// 分支时，不越过这些事件预测后续选择，也不向本局提交任何试选。
static QByteArray firstSummonChoice(const QJsonObject& scene) {
    Shadow shadow;
    if(!shadow.restore(scene) || !scene["chain"].toArray().isEmpty())return {};
    auto* c=shadow.cards.value(scene["summon"].toInt());
    auto& board=*shadow.game->game_field;
    const int player=board.infos.turn_player;
    if(!c || c->current.controler!=player || c->data.code!=scene["code"].toInt()
        || !(c->current.location&(LOCATION_HAND|LOCATION_EXTRA|LOCATION_GRAVE|LOCATION_REMOVED)))return {};
    // 刚装备的怪兽可能只收到了 MSG_EQUIP，区域查询还没有同步变更后的卡种。
    for(auto* equip:board.player[player].list_szone) {
        if(equip && equip->equiping_target && (equip->get_type()&TYPE_MONSTER)
           && !(equip->get_type()&TYPE_TRAP))
            snapshotEffect(equip,EFFECT_CHANGE_TYPE,TYPE_EQUIP|TYPE_SPELL);
    }
    board.core.summon_cancelable=TRUE;
    board.special_summon_rule(player,c,0);
    quint32 hint=0;
    for(int i=0;i<32;++i) {
        const auto status=process(shadow.handle);
        const int n=status&PROCESSOR_BUFFER_LEN;
        if(!n || n>65536 || failed || !contentError().isEmpty())return {};
        QByteArray bytes(n,0);
        if(get_message(shadow.handle,reinterpret_cast<byte*>(bytes.data()))!=n)return {};
        wire::Reader r(bytes);
        while(r.left()) {
            const int msg=r.u8();
            if(msg==MSG_HINT) {
                if(r.u8()!=HINT_SELECTMSG || r.u8()!=player || hint)return {};
                hint=r.u32();
                continue;
            }
            if(msg!=MSG_SELECT_CARD || !(status&PROCESSOR_WAITING))return {};
            return wire::integer(hint)+bytes.right(r.left()+1);
        }
    }
    return {};
}

void probeSummon() {
    std::string line;
    if(!std::getline(std::cin,line) || line.size()>1048576)throw wire::Error("场面快照无效");
    set_card_reader(ygo::DataManager::CardReader);
    set_script_reader(ygo::DataManager::ScriptReaderEx);
    set_message_handler(onMessage);
    const auto choice=firstSummonChoice(QJsonDocument::fromJson(QByteArray::fromStdString(line)).object());
    std::cout<<choice.toBase64().constData()<<std::endl;
}

// 每局独立进程，按收到的顺序推进。中途失配时从最新公开场面恢复。
void shadowDuel() {
    set_card_reader(ygo::DataManager::CardReader);
    set_script_reader(ygo::DataManager::ScriptReaderEx);
    set_message_handler(onMessage);
    Continuous probe;
    std::string line;
    while(std::getline(std::cin,line)) {
        if(line.size()>1048576)throw wire::Error("场面快照过长");
        const auto input=QJsonDocument::fromJson(QByteArray::fromStdString(line)).object();
        const auto reply=probe.request(input);
        std::cout<<QJsonDocument(reply).toJson(QJsonDocument::Compact).constData()<<std::endl;
        if(!contentError().isEmpty())break;
    }
}
}
