#include "config.h"
#include "data_manager.h"
#include "../../ocgcore/duel.h"
#include "../../ocgcore/effect.h"
#include "content.h"
#include "duel_protocol.h"
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSet>
#include <iostream>

namespace sidera::engine {
namespace {
bool failed=false;
uint32_t onMessage(intptr_t,uint32_t type) {
    if(type==1)failed=true;
    return 0;
}

// 每次只重建一组公开事件。引擎负责判断条件、计数和处理顺序，绝不代答选择。
struct Trial {
    intptr_t handle=create_duel(1);
    ~Trial(){if(handle)end_duel(handle);}
    duel* game=reinterpret_cast<duel*>(handle);
    QJsonArray draws;
    QSet<card*> sources;

    bool drain() {
        auto& board=*game->game_field;
        for(int i=0;i<512;++i) {
            const auto result=board.process();
            if(failed || !contentError().isEmpty() || (result&PROCESSOR_WAITING))return false;
            const int length=result&PROCESSOR_BUFFER_LEN;
            if(length) {
                QByteArray bytes(length,0);
                if(get_message(handle,reinterpret_cast<byte*>(bytes.data()))!=length)return false;
                wire::Reader r(bytes);
                while(r.left()) {
                    const int kind=r.u8();
                    if(kind==MSG_HINT){r.skip(6);continue;}
                    if(kind!=MSG_DRAW || board.core.units.empty())return false;
                    const auto& unit=board.core.units.front();
                    if(unit.type!=PROCESSOR_DRAW || unit.step!=1 || !unit.peffect)return false;
                    auto* source=unit.peffect->get_handler();
                    if(!sources.contains(source))return false;
                    const int player=r.u8(),count=r.u8();
                    r.skip(4*count);
                    draws.append(QJsonObject{{"code",int(source->data.code)},{"player",player},{"count",count}});
                }
            }
            if(result&PROCESSOR_END)return true;
        }
        return false;
    }

    bool run(const QJsonObject& input) {
        if(!game)return false;
        auto& board=*game->game_field;
        const auto effects=input["effects"].toArray(),events=input["events"].toArray();
        if(effects.isEmpty() || effects.size()>16 || events.isEmpty() || events.size()>32)return false;
        board.core.duel_rule=input["rule"].toInt(5);
        board.infos.turn_player=input["turnPlayer"].toInt();
        board.infos.turn_id=input["turn"].toInt(1);
        board.infos.phase=input["phase"].toInt(PHASE_MAIN1);
        const auto decks=input["decks"].toArray();
        if(decks.size()!=2 || board.infos.turn_player>1)return false;
        for(int p=0;p<2;++p) {
            const int n=decks[p].toInt(-1);
            if(n<0 || n>255)return false;
            for(int j=0;j<n;++j)new_card(handle,TEMP_CARD_ID,p,p,LOCATION_DECK,0,POS_FACEDOWN_DEFENSE);
        }
        for(const auto& value:effects) {
            const auto a=value.toObject();
            const int p=a["player"].toInt(-1),code=a["code"].toInt();
            if(p<0 || p>1 || code<=0)return false;
            auto* source=game->new_card(code);
            source->owner=source->current.controler=p;
            source->current.location=LOCATION_GRAVE;
            source->current.position=POS_FACEUP_ATTACK;
            // 只接受能唯一定位且不需要目标的自由时点效果。费用已由服务器处理。
            effect* activation=nullptr;
            for(auto* e:source->initial_effect) {
                if(e->code!=EVENT_FREE_CHAIN || !(e->category&CATEGORY_DRAW) || !e->operation || e->target)continue;
                if(a["description"].toInt() && e->description!=quint32(a["description"].toInt()))continue;
                if(activation)return false;
                activation=e;
            }
            if(!activation)return false;
            sources.insert(source);
            board.core.sub_solving_event.push_back(board.nil_event);
            board.add_process(PROCESSOR_EXECUTE_OPERATION,0,activation,nullptr,p,0);
            if(!drain() || !draws.isEmpty())return false;
        }
        const int link=input["link"].toInt();
        board.core.chain_solving=link!=0;
        for(const auto& item:events) {
            const auto event=item.toObject();
            const int kind=event["kind"].toInt();
            if(kind!=MSG_SUMMONED && kind!=MSG_SPSUMMONED && kind!=MSG_MOVE)return false;
            const auto cards=event["cards"].toArray();
            if(cards.isEmpty() || cards.size()>80)return false;
            card_set group;
            for(const auto& entry:cards) {
                const auto a=entry.toObject();
                const int p=a["player"].toInt(-1),from=a["from"].toInt();
                if(p<0 || p>1 || from<0 || from>255)return false;
                // 加手只需要去向和原因。未知牌不加载脚本，也不传送手牌卡号。
                auto* c=game->new_card(TEMP_CARD_ID);
                // 事件中的怪兽只提供已公开的卡片资料，不执行其登场脚本。
                const int code=a["code"].toInt();
                if(kind!=MSG_MOVE && code>0)ygo::DataManager::CardReader(code,&c->data);
                c->owner=c->current.controler=p;
                c->current.location=kind==MSG_MOVE?LOCATION_HAND:LOCATION_MZONE;
                c->current.reason=a["reason"].toInt();
                c->previous.location=from;
                c->summon_player=p;
                c->summon_info=uint32_t(from)<<16;
                group.insert(c);
            }
            const int trigger=kind==MSG_MOVE?EVENT_TO_HAND:kind==MSG_SUMMONED?EVENT_SUMMON_SUCCESS:EVENT_SPSUMMON_SUCCESS;
            board.raise_event(group,trigger,nullptr,0,PLAYER_NONE,PLAYER_NONE,0);
            board.process_instant_event();
            if(!drain())return false;
        }
        if(link) {
            board.core.chain_solving=false;
            board.raise_event(nullptr,EVENT_CHAIN_SOLVED,nullptr,0,PLAYER_NONE,PLAYER_NONE,link);
            board.process_instant_event();
            if(!drain())return false;
        }
        return true;
    }
};
}

void probeDraw() {
    std::string line;
    if(!std::getline(std::cin,line) || line.size()>65536)throw wire::Error("抽卡事件无效");
    set_card_reader(ygo::DataManager::CardReader);
    set_script_reader(ygo::DataManager::ScriptReaderEx);
    set_message_handler(onMessage);
    Trial trial;
    const auto input=QJsonDocument::fromJson(QByteArray::fromStdString(line)).object();
    const auto draws=trial.run(input)?trial.draws:QJsonArray{};
    std::cout<<QJsonDocument(draws).toJson(QJsonDocument::Compact).constData()<<std::endl;
}
}
