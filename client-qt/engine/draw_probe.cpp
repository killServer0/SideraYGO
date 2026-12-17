#include "config.h"
#include "data_manager.h"
#include "../../ocgcore/duel.h"
#include "../../ocgcore/effect.h"
#include "../../ocgcore/group.h"
#include "content.h"
#include "duel_protocol.h"
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSet>
#include <iostream>
#include <memory>

namespace sidera::engine {
namespace {
bool failed=false;
uint32_t onMessage(intptr_t,uint32_t type) {
    if(type==1)failed=true;
    return 0;
}

void snapshotEffect(card* c,uint32_t kind,int value) {
    auto* e=c->pduel->new_effect();
    e->owner=e->handler=c;
    e->type=EFFECT_TYPE_SINGLE;
    e->code=kind;e->value=value;
    e->flag[0]=EFFECT_FLAG_CANNOT_DISABLE;
    c->add_effect(e);
}

void alignValue(card* c,const QJsonObject& a,const char* key,uint32_t kind,int current) {
    if(a.contains(key) && current!=a[key].toInt())snapshotEffect(c,kind,a[key].toInt());
}

// 先还原区域和实例，再连接跨卡关系。以实战回传的当前数值覆盖脚本重算后的差异。
struct Shadow {
    intptr_t handle=create_duel(1);
    ~Shadow(){if(handle)end_duel(handle);}
    duel* game=reinterpret_cast<duel*>(handle);
    QHash<int,card*> cards;
    QSet<card*> sources;
    QJsonArray draws;
    bool ambiguousSummoner=false;
    int unknown=0;

    bool place(const QJsonObject& a) {
        auto& board=*game->game_field;
        const int p=a["player"].toInt(-1),owner=a["owner"].toInt(p),id=a["id"].toInt();
        const int l=a["zone"].toInt(),s=a["slot"].toInt(-1),pos=a["position"].toInt();
        const int code=a["code"].toInt();
        if(p<0 || p>1 || owner<0 || owner>1 || id<=0 || cards.contains(id) || code<0
           || s<0 || s>255 || l<=0 || l>128 || (l&(l-1)))return false;
        auto* c=game->new_card(code?code:TEMP_CARD_ID);
        if(!code)++unknown;
        if(c->data.type&TYPE_LINK) {
            if(a["link"].toInt()>0)c->data.level=a["link"].toInt();
            if(a.contains("linkMarkers"))c->data.link_marker=a["linkMarkers"].toInt();
        }
        cards.insert(id,c);
        c->owner=owner;
        c->current.position=pos;
        c->current.reason=uint32_t(a["reason"].toDouble());
        c->previous.location=a["from"].toInt();
        c->previous.controler=a["previousPlayer"].toInt(PLAYER_NONE);
        c->previous.position=a["previousPosition"].toInt();
        c->previous.sequence=a["previousSlot"].toInt();
        if(l==LOCATION_OVERLAY) {
            auto* host=cards.value(a["host"].toInt());
            if(!host || host->current.location!=LOCATION_MZONE || host->xyz_materials.size()!=size_t(s))return false;
            host->xyz_materials.push_back(c);
            c->overlay_target=host;c->current.location=l;c->current.sequence=s;c->current.controler=PLAYER_NONE;
            c->apply_field_effect();
            return true;
        }
        const bool pendulum=l==LOCATION_SZONE && (c->data.type&TYPE_PENDULUM) && (pos&POS_FACEUP)
            && (board.core.duel_rule==3?(s==6 || s==7):(s==0 || s==4));
        c->sendto_param.position=pos;
        board.add_card(p,c,l,l==LOCATION_DECK?SEQ_DECKTOP:s,pendulum);
        if(c->current.location!=l || c->current.sequence!=s)return false;
        if(code && ((l&LOCATION_ONFIELD) || l==LOCATION_REMOVED || l==LOCATION_EXTRA || l==LOCATION_GRAVE)
           && (pos&POS_FACEUP))sources.insert(c);
        if(a.contains("summonedBy")) {
            const int kind=a["summonKind"].toInt();
            c->summon_player=a["summonedBy"].toInt();
            c->summon_info=(kind==MSG_SUMMONING?SUMMON_TYPE_NORMAL:kind==MSG_FLIPSUMMONING?SUMMON_TYPE_FLIP:SUMMON_TYPE_SPECIAL)
                | (uint32_t(c->previous.location)<<16);
            c->turnid=a["summonTurn"].toInt();
            if(c->turnid==board.infos.turn_id)c->set_status(kind==MSG_SUMMONING?STATUS_SUMMON_TURN:
                kind==MSG_FLIPSUMMONING?STATUS_FLIP_SUMMON_TURN:STATUS_SPSUMMON_TURN,true);
        }
        const auto counters=a["counters"].toObject();
        for(auto it=counters.begin();it!=counters.end();++it)c->counters[it.key().toUShort()]=it.value().toInt();
        return true;
    }

    effect* action(card* c,const QJsonObject& a,bool registration=false) {
        if(!c || c->data.code!=uint32_t(a["code"].toInt()))return nullptr;
        effect* selected=nullptr;
        const auto description=uint32_t(a["description"].toDouble());
        for(auto* e:c->initial_effect) {
            if(!(e->type&EFFECT_TYPE_ACTIONS) || (e->type&EFFECT_TYPE_CONTINUOUS))continue;
            if(description && e->description!=description)continue;
            if(registration) {
                const bool ignition=a["onSolved"].toBool() && (e->type&EFFECT_TYPE_IGNITION);
                const bool removed=a["endDraw"].toBool() && e->code==EVENT_REMOVE;
                if((e->code!=EVENT_FREE_CHAIN && !ignition && !removed) || !(e->category&CATEGORY_DRAW) || !e->operation || e->target)continue;
            }
            if(selected)return nullptr;
            selected=e;
        }
        return selected;
    }

    void restoreLink(const QJsonObject& a,bool current) {
        auto& board=*game->game_field;
        auto* c=cards.value(a["instance"].toInt());
        auto* e=action(c,a);
        const int p=a["player"].toInt();
        if(p<0 || p>1)return;
        if(e && a["confirmed"].toBool() && !a["activationNegated"].toBool())e->dec_count(p);
        if(!current)return;
        if(!e) {
            // 发动卡可能已离场，或多个效果共用描述。保留公开的来源供
            // EVENT_CHAIN_SOLVED 查询，不执行无法确定的操作，也不覆盖未知槽位。
            const int code=a["code"].toInt();
            if(code<=0)return;
            if(!c || c->data.code!=uint32_t(code)) {
                c=game->new_card(code);
                c->owner=c->current.controler=p;
            }
            e=game->new_effect();
            e->owner=e->handler=c;
            e->type=(c->data.type&TYPE_MONSTER)?EFFECT_TYPE_TRIGGER_O:EFFECT_TYPE_ACTIVATE;
            e->description=uint32_t(a["description"].toDouble());
        }
        chain link{};
        link.triggering_effect=e;link.triggering_player=p;
        link.chain_count=a["number"].toInt();
        link.set_triggering_state(c);
        link.triggering_location=a["location"].toInt();
        link.triggering_sequence=a["sequence"].toInt();
        e->set_active_type();
        card_set targets;
        for(auto id:a["targets"].toArray())if(auto* target=cards.value(id.toInt()))targets.insert(target);
        if(!targets.empty())link.target_cards=game->new_group(targets);
        board.core.current_chain.push_back(link);
    }

    bool restore(const QJsonObject& scene) {
        if(!game)return false;
        auto& board=*game->game_field;
        board.core.duel_rule=scene["rule"].toInt(5);
        board.infos.turn_player=scene["turnPlayer"].toInt();
        board.infos.turn_id=scene["turn"].toInt();
        board.infos.phase=scene["phase"].toInt();
        board.core.deck_reversed=scene["reversed"].toBool();
        const auto lp=scene["lp"].toArray(),entries=scene["cards"].toArray();
        if(lp.size()!=2 || entries.size()>1024 || board.infos.turn_player>1)return false;
        for(int p=0;p<2;++p) {
            set_player_info(handle,p,lp[p].toInt(),0,0);
            if(board.core.duel_rule==3)board.player[p].szone_size=8;
        }
        for(const auto& entry:entries)if(!place(entry.toObject()))return false;
        for(const auto& entry:entries) {
            const auto a=entry.toObject();
            auto* c=cards.value(a["id"].toInt());
            c->current.reason_card=cards.value(a["reasonCard"].toInt());
            if(auto* target=cards.value(a["equip"].toInt()))c->equip(target,FALSE);
            for(auto id:a["targets"].toArray())if(auto* target=cards.value(id.toInt()))c->add_card_target(target);
            if(c->current.location!=LOCATION_OVERLAY && (!(c->current.location&LOCATION_ONFIELD)
                || c->is_position(POS_FACEUP)))c->enable_field_effect(true);
        }
        board.adjust_disable_check_list();
        for(const auto& entry:entries) {
            const auto a=entry.toObject();
            auto* c=cards.value(a["id"].toInt());
            if(!c->data.code || !(c->current.location&LOCATION_ONFIELD) || !c->is_position(POS_FACEUP))continue;
            if(a.contains("status")) {
                const uint32_t status=uint32_t(a["status"].toDouble());
                // 两次连续抽卡之间核心会重新调整场面。保留服务器已确认、但快照中缺少来源的无效状态。
                if((status&STATUS_DISABLED) && !c->is_status(STATUS_DISABLED))snapshotEffect(c,EFFECT_DISABLE,1);
                for(auto flag:{STATUS_DISABLED,STATUS_FORBIDDEN,STATUS_PROC_COMPLETE})c->set_status(flag,!!(status&flag));
            }
            if(a["currentNameCode"].toInt())alignValue(c,a,"currentNameCode",EFFECT_CHANGE_CODE,c->get_code());
            alignValue(c,a,"type",EFFECT_CHANGE_TYPE,c->get_type());
            if(c->current.location==LOCATION_SZONE) {
                alignValue(c,a,"lscale",EFFECT_CHANGE_LSCALE,c->get_lscale());
                alignValue(c,a,"rscale",EFFECT_CHANGE_RSCALE,c->get_rscale());
                continue;
            }
            alignValue(c,a,"currentRace",EFFECT_CHANGE_RACE,c->get_race());
            alignValue(c,a,"currentAttribute",EFFECT_CHANGE_ATTRIBUTE,c->get_attribute());
            alignValue(c,a,"level",EFFECT_CHANGE_LEVEL,c->get_level());
            alignValue(c,a,"rank",EFFECT_CHANGE_RANK,c->get_rank());
            alignValue(c,a,"baseAttack",EFFECT_SET_BASE_ATTACK_FINAL,c->get_base_attack());
            alignValue(c,a,"baseDefense",EFFECT_SET_BASE_DEFENSE_FINAL,c->get_base_defense());
            alignValue(c,a,"attack",EFFECT_SET_ATTACK_FINAL,c->get_attack());
            alignValue(c,a,"defense",EFFECT_SET_DEFENSE_FINAL,c->get_defense());
        }
        // 补齐已生效的动态关系，避免核心在调整场面时自行归还、破坏或翻转卡片。
        for(int p=0;p<2;++p) {
            for(auto* c:board.player[p].list_mzone)if(c) {
                if(c->owner!=p)board.set_control(c,p,0,0);
                effect_set positions;
                c->filter_effect(EFFECT_SET_POSITION,&positions);
                if(!positions.empty() && (positions.back()->get_value()&0xff)!=c->current.position)
                    snapshotEffect(c,EFFECT_SET_POSITION,c->current.position);
            }
            for(auto* c:board.player[p].list_szone)
                if(c && c->equiping_target && !c->is_affected_by_effect(EFFECT_EQUIP_LIMIT,c->equiping_target))
                    snapshotEffect(c,EFFECT_EQUIP_LIMIT,1);
            for(auto* c:board.player[p].list_hand)
                if(c->is_position(POS_FACEUP) && !c->is_affected_by_effect(EFFECT_PUBLIC))
                    snapshotEffect(c,EFFECT_PUBLIC,1);
        }
        const auto disabled=uint32_t(scene["disabled"].toDouble());
        for(int p=0;p<2;++p)board.player[p].disabled_location=(disabled>>(p*16))&0xffff;
        for(auto a:scene["uses"].toArray())restoreLink(a.toObject(),false);
        for(auto a:scene["chain"].toArray())restoreLink(a.toObject(),true);
        board.core.shuffle_hand_check[0]=board.core.shuffle_hand_check[1]=FALSE;
        game->clear_buffer();
        return !failed && contentError().isEmpty();
    }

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
                    if(kind==MSG_DECK_TOP){r.skip(6);continue;}
                    if(kind==MSG_ADD_COUNTER || kind==MSG_REMOVE_COUNTER){r.skip(7);continue;}
                    if(kind==MSG_DAMAGE || kind==MSG_RECOVER || kind==MSG_LPUPDATE){r.skip(5);continue;}
                    if(kind==MSG_FIELD_DISABLED){r.skip(4);continue;}
                    if(kind==MSG_CARD_HINT){r.skip(9);continue;}
                    if(kind==MSG_WIN && !draws.isEmpty()){r.skip(2);continue;}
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

    bool registerEffects(const QJsonArray& effects) {
        if(effects.size()>32)return false;
        auto& board=*game->game_field;
        for(const auto& value:effects) {
            const auto a=value.toObject();
            const int p=a["player"].toInt(-1),code=a["code"].toInt();
            if(p<0 || p>1 || code<=0)return false;
            // 已公开的残留效果可能在卡片洗回后依旧有效。独立来源不占用任何未知槽位。
            auto* source=cards.value(a["instance"].toInt());
            if(!source || !sources.contains(source) || source->data.code!=uint32_t(code)) {
                source=game->new_card(code);
                source->owner=source->current.controler=p;
                sources.insert(source);
            }
            auto* activation=action(source,a,true);
            if(!activation)continue;
            board.core.sub_solving_event.push_back(board.nil_event);
            board.add_process(PROCESSOR_EXECUTE_OPERATION,0,activation,nullptr,p,0);
            if(!drain() || !draws.isEmpty())return false;
        }
        return true;
    }

    card* eventCard(const QJsonObject& event,const QJsonObject& a) {
        auto* c=cards.value(a["id"].toInt());
        const int kind=event["kind"].toInt(),p=a["player"].toInt(-1),from=a["from"].toInt();
        if(p<0 || p>1)return c;
        if(kind==MSG_MOVE || kind==MSG_DRAW) {
            const int zone=a["zone"].toInt();
            if(c && c->current.location==zone && c->current.controler==p && c->previous.location==from)return c;
            // 加手后可能已经洗牌。事件只需当时的移动信息，不绑定现在的手牌。
            c=game->new_card(TEMP_CARD_ID);
            c->owner=c->current.controler=p;
            c->current.location=zone;
            c->previous.location=from;
            c->current.reason=uint32_t(event["reason"].toDouble());
        } else if(kind==MSG_SUMMONED || kind==MSG_SPSUMMONED || kind==MSG_FLIPSUMMONED) {
            const int by=a["by"].toInt(-1),code=a["code"].toInt();
            if(by<0 || by>1 || code<0)return nullptr;
            if(!c || c->current.location!=LOCATION_MZONE || c->current.controler!=p || c->previous.location!=from) {
                // 特召后在同一环内离场的卡仅参与事件组，不重新放回场上。
                c=game->new_card(code?code:TEMP_CARD_ID);
                c->owner=c->current.controler=p;
                c->previous.location=from;
            }
            c->summon_player=by;
            c->summon_info=(kind==MSG_SUMMONED?SUMMON_TYPE_NORMAL:kind==MSG_FLIPSUMMONED?SUMMON_TYPE_FLIP:SUMMON_TYPE_SPECIAL)
                | (uint32_t(from)<<16);
        }
        return c;
    }

    bool run(const QJsonObject& input,bool useController=false) {
        auto& board=*game->game_field;
        const auto events=input["events"].toArray();
        const int link=input["link"].toInt();
        if(events.size()>64 || (events.isEmpty() && !link))return false;
        auto& core=board.core;
        effect* reason=nullptr;
        int rp=PLAYER_NONE;
        for(auto& item:core.current_chain)if(item.chain_count==link) {
            reason=item.triggering_effect;rp=item.triggering_player;
        }
        core.chain_solving=link!=0;
        for(const auto& item:events) {
            const auto event=item.toObject();
            const int kind=event["kind"].toInt();
            const int player=event["player"].toInt(PLAYER_NONE);
            if(player!=PLAYER_NONE && player!=0 && player!=1)return false;
            if(kind==MSG_NEW_PHASE) {
                if(board.infos.phase!=PHASE_END || player==PLAYER_NONE || link)return false;
                auto range=board.effects.continuous_effect.equal_range(EVENT_PHASE+PHASE_END);
                effect* selected=nullptr;
                for(auto it=range.first;it!=range.second;++it) {
                    auto* e=it->second;
                    if(e->get_handler_player()!=player || !e->get_handler()
                       || e->get_handler()->data.code!=uint32_t(event["code"].toInt()))continue;
                    if(selected || e->target || !e->operation || !e->is_activateable(player,board.nil_event))return false;
                    selected=e;
                }
                if(!selected)return false;
                core.sub_solving_event.push_back(board.nil_event);
                board.add_process(PROCESSOR_EXECUTE_OPERATION,0,selected,nullptr,player,0);
                if(!drain())return false;
                continue;
            }
            card_set group;
            for(const auto& value:event["cards"].toArray()) {
                auto a=value.toObject();
                if(kind==MSG_SPSUMMONED && a["by"]!=a["player"]) {
                    ambiguousSummoner=true;
                    if(useController)a["by"]=a["player"];
                }
                auto* c=eventCard(event,a);
                if(!c)return false;
                group.insert(c);
            }
            int trigger=0;
            switch(kind) {
            case MSG_SUMMONED:trigger=EVENT_SUMMON_SUCCESS;break;
            case MSG_SPSUMMONED:trigger=EVENT_SPSUMMON_SUCCESS;break;
            case MSG_FLIPSUMMONED:trigger=EVENT_FLIP_SUMMON_SUCCESS;break;
            case MSG_MOVE:trigger=event["release"].toBool()?EVENT_RELEASE:EVENT_TO_HAND;break;
            case MSG_POS_CHANGE:trigger=EVENT_CHANGE_POS;break;
            case MSG_DAMAGE:trigger=EVENT_DAMAGE;break;
            case MSG_RECOVER:trigger=EVENT_RECOVER;break;
            case MSG_DRAW:trigger=EVENT_DRAW;break;
            default:return false;
            }
            if(group.empty() && kind!=MSG_DAMAGE && kind!=MSG_RECOVER)return false;
            board.raise_event(group,trigger,reason,uint32_t(event["reason"].toDouble()),rp,player,event["value"].toInt());
            board.process_instant_event();
            if(!drain())return false;
        }
        if(link) {
            // 按核心 solve_chain 第 5 步处理延迟永续效果，再发出本环已处理事件。
            core.chain_solving=false;
            auto& pending=core.delayed_continuous_tp.empty()?core.delayed_continuous_ntp:core.delayed_continuous_tp;
            if(!pending.empty()) {
                core.conti_player=board.infos.turn_player^int(core.delayed_continuous_tp.empty());
                core.sub_solving_continuous.splice(core.sub_solving_continuous.end(),pending,pending.begin());
                board.add_process(PROCESSOR_SOLVE_CONTINUOUS,0,nullptr,nullptr,0,0);
            }
            board.raise_event(nullptr,EVENT_CHAIN_SOLVED,reason,0,rp,rp,link);
            board.process_instant_event();
            if(!drain())return false;
        }
        return true;
    }
};
}

// 已同步的场面可直接用于下一次试算。试算修改了核心，下一帧必须以服务器状态重新建场。
void shadowDuel() {
    set_card_reader(ygo::DataManager::CardReader);
    set_script_reader(ygo::DataManager::ScriptReaderEx);
    set_message_handler(onMessage);
    std::unique_ptr<Shadow> shadow;
    QJsonObject scene;
    QJsonArray effects;
    std::string line;
    while(std::getline(std::cin,line)) {
        if(line.size()>1048576)throw wire::Error("场面快照过长");
        const auto input=QJsonDocument::fromJson(QByteArray::fromStdString(line)).object();
        failed=false;
        bool ready=true;
        if(!shadow || scene!=input["scene"].toObject() || effects!=input["effects"].toArray()) {
            scene=input["scene"].toObject();
            effects=input["effects"].toArray();
            shadow=std::make_unique<Shadow>();
            ready=shadow->restore(scene) && shadow->registerEffects(effects);
        }
        QJsonObject reply{{"seq",input["seq"]},{"ready",ready},{"cards",int(shadow->cards.size())},{"unknown",shadow->unknown}};
        if(input.contains("events") && ready && shadow->run(input)) {
            // 特召消息只有落点。若按发动方试算与首条公开抽卡矛盾，再尝试双方各自特召。
            // 只重建一次，最终仍须由记录端核对整组玩家、顺序和张数。
            const auto first=shadow->draws.at(0).toObject();
            if(shadow->ambiguousSummoner && input.contains("firstPlayer") && input["link"].toInt()
               && (first["player"]!=input["firstPlayer"] || first["count"]!=input["firstCount"])) {
                shadow=std::make_unique<Shadow>();
                ready=shadow->restore(scene) && shadow->registerEffects(effects) && shadow->run(input,true);
                reply["ready"]=ready;
            }
            if(ready)reply["draws"]=shadow->draws;
        }
        if(!ready || input.contains("events"))shadow.reset();
        std::cout<<QJsonDocument(reply).toJson(QJsonDocument::Compact).constData()<<std::endl;
        if(!contentError().isEmpty())break;
    }
}
}
