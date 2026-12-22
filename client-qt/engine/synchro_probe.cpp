#include "config.h"
#include "data_manager.h"
#include "../../ocgcore/duel.h"
#include "../../ocgcore/effect.h"
#include "../../ocgcore/field.h"
#include "content.h"
#include "duel_protocol.h"
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <iostream>

namespace sidera::engine {
namespace {
bool scriptError=false;
uint32_t onMessage(intptr_t,uint32_t type) {
    if(type==1)scriptError=true;
    return 0;
}
struct Branch {
    intptr_t handle=create_duel(1);
    ~Branch(){if(handle)end_duel(handle);}
};

// 只复原服务器明确给出的当前值，不把原卡等级直接当作同调贡献。
void overrideValue(card* c,uint32_t kind,int value) {
    auto* e=c->pduel->new_effect();
    e->owner=e->handler=c;
    e->type=EFFECT_TYPE_SINGLE;
    e->code=kind;e->value=value;
    e->flag[0]=EFFECT_FLAG_CANNOT_DISABLE;
    c->add_effect(e);
}
bool restore(intptr_t handle,const QJsonObject& scene) {
    auto* board=reinterpret_cast<duel*>(handle)->game_field;
    const int player=scene["player"].toInt(-1),rule=scene["rule"].toInt();
    if(player<0 || player>1 || rule<3 || rule>5)return false;
    board->core.duel_rule=rule;
    board->infos.turn_player=player;
    board->infos.turn_id=scene["turn"].toInt();
    board->infos.phase=scene["phase"].toInt();
    for(int p=0;p<2;++p) {
        set_player_info(handle,p,scene["lp"].toArray().at(p).toInt(),0,0);
        if(rule==3)board->player[p].szone_size=8;
    }
    const auto cards=scene["cards"].toArray();
    for(const auto& entry:cards) {
        const auto a=entry.toObject();
        const int p=a["player"].toInt(-1),zone=a["zone"].toInt(),slot=a["slot"].toInt(-1);
        if(p<0 || p>1 || slot<0 || slot>255 || zone<1 || zone>64 || (zone&(zone-1)))return false;
        // TEMP_CARD_ID 不读卡库或脚本，只保留未知卡占用的区域、位置和数量。
        new_card(handle,a["code"].toInt(),p,p,zone,zone==LOCATION_DECK?0:slot,a["position"].toInt());
        if(scriptError || !contentError().isEmpty())return false;
    }
    // 双方永续效果已生效，再对齐网络同步的无效状态、等级、种族和属性。
    for(const auto& entry:cards) {
        const auto a=entry.toObject();
        const int zone=a["zone"].toInt();
        if(!(zone&LOCATION_ONFIELD) || !(a["position"].toInt()&POS_FACEUP))continue;
        auto* c=board->get_field_card(a["player"].toInt(),zone,a["slot"].toInt());
        if(!c || !c->data.code || c->data.code!=quint32(a["code"].toInt()))return false;
        if(a.contains("status")) {
            const int status=a["status"].toInt();
            c->set_status(STATUS_DISABLED,!!(status&STATUS_DISABLED));
            c->set_status(STATUS_FORBIDDEN,!!(status&STATUS_FORBIDDEN));
            c->set_status(STATUS_PROC_COMPLETE,!!(status&STATUS_PROC_COMPLETE));
        }
        if(zone!=LOCATION_MZONE)continue;
        const auto align=[&](const char* key,uint32_t kind,uint32_t current) {
            const int value=a[key].toInt();
            if(value>0 && quint32(value)!=current)overrideValue(c,kind,value);
        };
        align("type",EFFECT_CHANGE_TYPE,c->get_type());
        align("currentRace",EFFECT_CHANGE_RACE,c->get_race());
        align("currentAttribute",EFFECT_CHANGE_ATTRIBUTE,c->get_attribute());
        align("level",EFFECT_CHANGE_LEVEL,c->get_level());
    }
    const auto disabled=quint32(scene["disabled"].toDouble());
    for(int p=0;p<2;++p)board->player[p].disabled_location=(disabled>>(p*16))&0xffff;
    auto* target=board->get_field_card(player,LOCATION_EXTRA,scene["extra"].toInt());
    if(!target || target->data.code!=quint32(scene["target"].toInt()) || !(target->data.type&TYPE_SYNCHRO))return false;
    // 直接进入与主要阶段点选额外相同的手续，不触发新的回合、抽牌或阶段效果。
    board->core.shuffle_hand_check[0]=board->core.shuffle_hand_check[1]=FALSE;
    board->core.summon_cancelable=TRUE;
    board->special_summon_rule(player,target,0);
    return true;
}

// 仅接受「选择一张调整 → 选择同调合计」。出现额外问题时绝不代答。
QByteArray trial(const QJsonObject& scene,int slot) {
    Branch branch;
    if(!branch.handle || !restore(branch.handle,scene))return {};
    const int player=scene["player"].toInt();
    bool selected=false,material=false;
    for(int step=0;step<32;++step) {
        const auto result=process(branch.handle);
        const int n=result&PROCESSOR_BUFFER_LEN;
        if(!n || n>65536 || scriptError || !contentError().isEmpty())return {};
        QByteArray bytes(n,0);
        if(get_message(branch.handle,reinterpret_cast<byte*>(bytes.data()))!=n)return {};
        wire::Reader r(bytes);
        while(r.left()) {
            const int kind=r.u8();
            if(kind==MSG_HINT) {
                const int type=r.u8(),p=r.u8();const auto id=r.u32();
                if(type==HINT_SELECTMSG)material=p==player && id==512;
                continue;
            }
            if(!material)return {};
            if(selected && kind==MSG_SELECT_SUM && r.u8()==0 && r.u8()==player)
                return bytes.right(r.left()+3);
            if(selected || kind!=MSG_SELECT_CARD || r.u8()!=player || !r.u8() || r.u8()!=1 || r.u8()!=1)return {};
            const int count=r.u8();
            int index=-1;
            for(int i=0;i<count;++i) {
                r.u32();const int p=r.u8(),zone=r.u8(),seq=r.u8();r.u8();
                if(p==player && zone==LOCATION_MZONE && seq==slot)index=i;
            }
            if(index<0 || r.left())return {};
            set_responsei(branch.handle,1|(index<<8));
            selected=true;material=false;
        }
    }
    return {};
}
}

void probeSynchro() {
    std::string line;
    if(!std::getline(std::cin,line) || line.size()>262144)throw wire::Error("场面快照无效");
    const auto scene=QJsonDocument::fromJson(QByteArray::fromStdString(line)).object();
    const auto tuners=scene["tuners"].toArray();
    if(tuners.isEmpty() || tuners.size()>7)throw wire::Error("调整候选无效");
    set_card_reader(ygo::DataManager::CardReader);
    set_script_reader(ygo::DataManager::ScriptReaderEx);
    set_message_handler(onMessage);
    QJsonArray sums;
    for(const auto& tuner:tuners) {
        const auto sum=trial(scene,tuner.toInt(-1));
        if(sum.isEmpty()){sums={};break;}
        sums.append(QString::fromLatin1(sum.toBase64()));
    }
    std::cout<<QJsonDocument(sums).toJson(QJsonDocument::Compact).constData()<<std::endl;
}
}
