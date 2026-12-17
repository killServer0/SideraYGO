#pragma once
#include "shadow_board.h"
#include "duel_state.h"

namespace sidera::engine {
namespace {
// 一个实例只跟随一局中的一个视角。最新公开场面是恢复点，不保存录像输入。
struct Continuous {
    std::unique_ptr<Shadow> board;
    QHash<int,QJsonObject> known;
    QJsonArray registered,uses;
    QJsonObject forecast;
    QJsonArray predicted;
    QHash<int,int> disclosed;
    QSet<int> summoned;
    bool resolving=false;
    int starts=0,syncs=0,advances=0,previews=0,accepted=0,retries=0,patches=0,breaks=0;

    void discard() {
        board.reset();
        registered={};uses={};known.clear();
        predicted={};forecast={};
    }
    // 只允许本环内、同一实体在特召后收到的明确公开消息。不能用格子认牌。
    void observe(int msg,const QByteArray& packet,const DuelState& state) {
        if(msg==MSG_CHAIN_SOLVING || msg==MSG_CHAIN_END || msg==MSG_NEW_TURN) {
            disclosed.clear();
            summoned.clear();
            resolving=msg==MSG_CHAIN_SOLVING;
        }
        if(msg==MSG_CHAIN_SOLVED)resolving=false;
        if(!resolving)return;
        if(msg==MSG_SPSUMMONING) {
            wire::Reader r(packet);
            r.skip(5);
            const int p=r.u8(),zone=r.u8(),slot=r.u8();
            if(p<2 && zone==LOCATION_MZONE)summoned.insert(state.instanceAt(p,zone,slot));
            return;
        }
        if(msg!=MSG_CONFIRM_CARDS)return;
        wire::Reader r(packet);
        r.skip(3);
        const int count=r.u8();
        for(int i=0;i<count;++i) {
            const int code=int(r.u32()&0x7fffffffu);
            const int p=r.u8(),zone=r.u8(),slot=r.u8();
            if(zone!=LOCATION_MZONE || p>1 || !code)continue;
            const int id=state.instanceAt(p,zone,slot);
            if(id && summoned.contains(id))disclosed.insert(id,code);
        }
    }
    QJsonObject withDisclosures(QJsonObject input) const {
        if(disclosed.isEmpty() || !input["link"].toInt())return input;
        auto events=input["events"].toArray();
        for(int i=0;i<events.size();++i) {
            auto event=events[i].toObject();
            if(event["kind"].toInt()!=MSG_SPSUMMONED)continue;
            auto cards=event["cards"].toArray();
            for(int j=0;j<cards.size();++j) {
                auto a=cards[j].toObject();
                const int code=disclosed.value(a["id"].toInt());
                if(code && !a["code"].toInt()) {
                    a["code"]=code;
                    cards[j]=a;
                }
            }
            event["cards"]=cards;
            events[i]=event;
        }
        input["events"]=events;
        return input;
    }
    static bool prefix(const QJsonArray& old,const QJsonArray& current) {
        if(old.size()>current.size())return false;
        for(int i=0;i<old.size();++i)if(old[i]!=current[i])return false;
        return true;
    }

    // 场上实例不变时保留其 Lua 对象。牌堆从第一个变化的槽位起重放，保证真实顺序。
    bool patch(const QJsonObject& scene,const QHash<int,QJsonObject>& next,QJsonArray& add) {
        auto& field=*board->game->game_field;
        auto& core=field.core;
        if(!core.units.empty() || !core.subunits.empty())return false;
        const bool newTurn=field.infos.turn_id!=uint32_t(scene["turn"].toInt());
        if(newTurn || field.infos.phase!=scene["phase"].toInt()) {
            if(field.infos.phase)field.reset_phase(field.infos.phase);
            if(newTurn) {
                if(field.infos.phase!=PHASE_END)field.reset_phase(PHASE_END);
                for(auto* effect:field.effects.rechargeable)effect->recharge();
                for(auto& counts:core.effect_count_code)counts.clear();
                registered={};uses={};
            }
        }
        core.current_chain.clear();
        core.chain_solving=false;
        core.conti_player=PLAYER_NONE;
        if(!core.delayed_continuous_tp.empty() || !core.delayed_continuous_ntp.empty())return false;
        QSet<int> changed;
        QHash<int,int> tail;
        const auto mark=[&](int p,int zone,int slot) {
            if(zone==LOCATION_MZONE || zone==LOCATION_SZONE || zone==LOCATION_OVERLAY)return;
            const int key=256*p+zone;
            tail[key]=qMin(tail.value(key,256),slot);
        };
        for(auto it=known.cbegin();it!=known.cend();++it) {
            auto* c=board->cards.value(it.key());
            if(!c)return false;
            const auto& old=it.value();
            if(next.value(it.key())==old && c->current.location==old["zone"].toInt()
               && (c->current.location==LOCATION_OVERLAY ||
                  (c->current.controler==old["player"].toInt() && c->current.sequence==old["slot"].toInt())))continue;
            changed.insert(it.key());
            mark(c->current.controler,c->current.location,c->current.sequence);
            mark(old["player"].toInt(),old["zone"].toInt(),old["slot"].toInt());
        }
        for(auto it=next.cbegin();it!=next.cend();++it) {
            const auto& a=it.value();
            if(!known.contains(it.key()) || changed.contains(it.key()))
                mark(a["player"].toInt(),a["zone"].toInt(),a["slot"].toInt());
        }
        for(auto it=known.cbegin();it!=known.cend();++it) {
            const auto& a=it.value();
            if(a["slot"].toInt()>=tail.value(256*a["player"].toInt()+a["zone"].toInt(),256))
                changed.insert(it.key());
        }
        // 装备、对象和叠放关系跨实例。不能只替换关系的一端。
        for(auto it=known.cbegin();it!=known.cend();++it) {
            const auto& a=it.value();
            if((changed.contains(it.key()) && (a.contains("equip") || a.contains("host") || a.contains("targets")))
                || changed.contains(a["equip"].toInt()) || changed.contains(a["host"].toInt()))return false;
            for(auto id:a["targets"].toArray())if(changed.contains(id.toInt()))return false;
        }
        for(auto id:changed) {
            auto* c=board->cards.take(id);
            if(!c || c->current.location==LOCATION_OVERLAY || !c->xyz_materials.empty())return false;
            if(c->current.location)field.remove_card(c);
            board->sources.remove(c);
        }
        for(const auto& value:scene["cards"].toArray())
            if(!board->cards.contains(value.toObject()["id"].toInt()))add.append(value);
        patches+=int(add.size());
        for(auto& p:field.player)p.disabled_location=0;
        core.shuffle_deck_check[0]=core.shuffle_deck_check[1]=false;
        return true;
    }
    bool sync(const QJsonObject& scene,const QJsonArray& effects,bool force=false) {
        ++syncs;
        failed=false;
        QHash<int,QJsonObject> next;
        for(const auto& value:scene["cards"].toArray()) {
            const auto a=value.toObject();
            next.insert(a["id"].toInt(),a);
        }
        QJsonArray add;
        const auto history=scene["uses"].toArray();
        if(board && (force || !patch(scene,next,add) || !prefix(registered,effects) || !prefix(uses,history)))discard();
        const bool fresh=!board;
        if(fresh) {
            ++starts;
            board=std::make_unique<Shadow>();
        }
        auto delta=scene;
        if(!fresh) {
            delta["cards"]=add;
            QJsonArray extra;
            for(int i=uses.size();i<history.size();++i)extra.append(history[i]);
            delta["uses"]=extra;
        }
        QJsonArray added;
        for(int i=registered.size();i<effects.size();++i) {
            auto effect=effects[i].toObject();
            // 残留效果独立于当前槽位。原卡洗回未知区域也不会使效果消失。
            effect.remove("instance");
            added.append(effect);
        }
        board->draws={};
        board->ambiguousSummoner=false;
        if(!board->restore(delta) || !board->registerEffects(added)) {
            discard();
            return !fresh && sync(scene,effects,true);
        }
        known=std::move(next);
        registered=effects;uses=history;
        return true;
    }

    void endChain() {
        if(board)board->game->game_field->reset_chain();
        forecast={};predicted={};
    }
    void advance(const QJsonObject& scene,const QJsonArray& effects,const QJsonObject& events) {
        ++advances;
        forecast={};predicted={};
        if(!sync(scene,effects) || events.isEmpty())return;
        ++previews;
        if(!board->run(withDisclosures(events))) {++breaks;discard();return;}
        forecast=events;predicted=board->draws;
    }
    QJsonArray draw(const QJsonObject& scene,const QJsonObject& input,bool& early) {
        const auto effects=input["effects"].toArray();
        const auto matches=[&](const QJsonArray& result) {
            auto first=result.at(0).toObject();
            return first["player"]==input["firstPlayer"] && first["count"]==input["firstCount"];
        };
        const bool same=!forecast.isEmpty() && forecast["events"]==input["events"] && forecast["link"]==input["link"];
        if(same && matches(predicted)) {
            early=true;++accepted;
            forecast={};
            return std::exchange(predicted,{});
        }
        // 发生偏离时回到本次抽卡前的已知场面。禁止使用抽到的卡号做选择。
        const bool rollback=!forecast.isEmpty();
        if(rollback)++retries;
        forecast={};predicted={};
        if(!sync(scene,effects,rollback))return {};
        const auto replay=withDisclosures(input);
        if(!board->run(replay)) {++breaks;discard();return {};}
        if(board->ambiguousSummoner && input["link"].toInt() && !matches(board->draws)) {
            ++retries;
            if(!sync(scene,effects,true) || !board->run(replay,true)) {discard();return {};}
        }
        return board->draws;
    }
};
}
}
