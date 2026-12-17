#pragma once
#include "duel_journal.h"

namespace sidera {
// 联机与脱敏录像使用完全相同的事件边界和可见信息。
class ShadowFeed {
public:
    QJsonObject checkpoint(const QByteArray& packet,const DuelState& state,const DuelJournal& journal,bool disclosures=true) {
        const int msg=quint8(packet.at(0));
        if(disclosures)observe(msg,packet,state);
        if(msg==74)return {{"op","endChain"}};
        QJsonObject input;
        switch(msg) {
        case 4:case 40:case 41:break; // 开局、回合和阶段
        case 73:case 61:case 63:case 65:case 91:case 92:
            input=journal.shadowEvents();
            if(input.isEmpty())return {};
            break;
        default:return {};
        }
        input["op"]="advance";
        input["effects"]=journal.lingeringEffects();
        input["scene"]=state.shadowSnapshot();
        return withDisclosures(input);
    }
    QJsonObject draw(const DuelState& before,const DuelJournal::DrawTrial& trial) const {
        auto input=withDisclosures(trial.input);
        input["op"]="draw";
        input["scene"]=before.shadowSnapshot();
        return input;
    }
private:
    QHash<int,int> disclosed;
    QSet<int> summoned;
    bool resolving=false;
    // 只允许本环内、同一实体在特召后收到的明确公开消息。不能用格子认牌。
    void observe(int msg,const QByteArray& packet,const DuelState& state) {
        if(msg==4 || msg==72 || msg==74 || msg==40) {
            disclosed.clear();
            summoned.clear();
            resolving=msg==72;
        }
        if(msg==73)resolving=false;
        if(!resolving)return;
        if(msg==62) {
            wire::Reader r(packet);
            r.skip(5);
            const int p=r.u8(),zone=r.u8(),slot=r.u8();
            if(p<2 && zone==4)summoned.insert(state.instanceAt(p,zone,slot));
            return;
        }
        if(msg!=31)return;
        wire::Reader r(packet);
        r.skip(3);
        const int count=r.u8();
        for(int i=0;i<count;++i) {
            const int code=int(r.u32()&0x7fffffffu);
            const int p=r.u8(),zone=r.u8(),slot=r.u8();
            if(zone!=4 || p>1 || !code)continue;
            const int id=state.instanceAt(p,zone,slot);
            if(id && summoned.contains(id))disclosed.insert(id,code);
        }
    }
    QJsonObject withDisclosures(QJsonObject input) const {
        if(disclosed.isEmpty() || !input["link"].toInt())return input;
        auto events=input["events"].toArray();
        for(int i=0;i<events.size();++i) {
            auto event=events[i].toObject();
            if(event["kind"].toInt()!=63)continue;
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
};
}
