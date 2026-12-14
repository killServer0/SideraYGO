#include <QSet>
#include "duel_session.h"
#include <QRegularExpression>
#include <algorithm>

namespace sidera {
namespace {
// 场上素材自己的登场手续不限制本次同调。只排除能确认同一效果
// 仅在额外卡组生效的等级规则，其余特殊效果仍交给引擎。
bool specialMaterial(QString source,bool onField) {
    if(onField) {
        static const QRegularExpression extraOnly(QStringLiteral(
            R"rx(\b(\w+):SetCode\(\s*EFFECT_SYNCHRO_LEVEL_EX\s*\)\s*(?:\1:SetProperty\([^\r\n]*\)\s*)?\1:SetRange\(\s*LOCATION_EXTRA\s*\))rx"));
        source.remove(extraOnly);
    } else if(source.contains("AddSynchroMixProcedure")) {
        return true;
    }
    static const QRegularExpression custom(QStringLiteral(
        "EFFECT_(?:[^\\s()]*SYNCHRO|TUNER|NONTUNER|MUST_BE_SMATERIAL|MATERIAL_LIMIT)"));
    return custom.match(source).hasMatch();
}
}

// 练习引擎已逐张试选。复用实际协议解析和合计判定，不用印刷等级代替素材贡献。
QVariantMap DuelSession::simulatedSynchroPlans(const QVariantList& tuners) const {
    if(practiceSums_.size()!=tuners.size())return {};
    DuelSession branch;
    branch.state_=state_;
    branch.seat_=0;
    QSet<int> tunerIds;
    for(const auto& item:tuners)tunerIds.insert(item.toMap().value("instance").toInt());
    QVariantList plans;
    int goal=0;
    for(int i=0;i<tuners.size();++i) {
        const auto& sum=practiceSums_[i];
        if(sum.isEmpty() || sum[0]!=23)return {};
        try {
            if(!branch.prompt(sum))return {};
        } catch(const wire::Error&) {return {};}
        const auto& request=branch.request_;
        const auto fixed=request.value("requiredCards").toList();
        const auto candidates=request.value("options").toList();
        const int target=request.value("sumTarget").toInt();
        if(target<=0 || (goal && goal!=target) || request.value("sumMode").toInt()!=0
            || fixed.size()!=1 || candidates.isEmpty() || candidates.size()>7)return {};
        goal=target;
        const int tuner=tuners[i].toMap().value("instance").toInt();
        const auto required=fixed.first().toMap();
        if(!tuner || required.value("instance").toInt()!=tuner || required.value("location").toInt()!=4
            || required.value("relativePlayer").toInt()!=0 || state_.card(tuner).value("code")!=required.value("code"))return {};
        QList<int> ids;
        for(const auto& option:candidates) {
            const auto card=option.toMap();
            const int id=card.value("instance").toInt();
            // 同一张卡兼有两个角色时，点选无法区分切换调整和追加素材。
            if(!id || tunerIds.contains(id) || ids.contains(id) || card.value("relativePlayer").toInt()!=0
                || card.value("location").toInt()!=4 || state_.card(id).value("code")!=card.value("code"))return {};
            ids.append(id);
        }
        const auto before=plans.size();
        for(int mask=1;mask<(1<<ids.size());++mask) {
            QVariantList indices,group{tuner};
            for(int j=0;j<ids.size();++j)if(mask&(1<<j)){indices.append(j);group.append(ids[j]);}
            if(branch.sumSelectionValid(branch.serial_,indices))plans.append(QVariant(group));
        }
        if(plans.size()==before)return {};
    }
    return {{"synchroPlans",plans},{"synchroLevel",goal},{"enginePreview",true}};
}

QVariantMap DuelSession::synchroPreview(quint32 target,const QVariantList& tuners) const {
    if(practiceMode_ && !practiceSums_.isEmpty())return simulatedSynchroPlans(tuners);
    // 大师规则 4 需要额外判断连接端与可用区域，交给引擎处理。
    if(!materialInfo || tuners.isEmpty() || tuners.size()>7 || state_.rule==4) return {};
    const auto monster=materialInfo(target);
    const auto script=monster.value("script").toString();
    const int goal=monster.value("level").toInt();
    if(!(monster.value("type").toUInt()&0x2000) || goal<2 || goal>12 || specialMaterial(script,false)) return {};
    static const QRegularExpression standard(QStringLiteral(
        R"rx((?m)^\s*aux\.AddSynchroProcedure\s*\(\s*c\s*,\s*(?:nil|(?:c\d+|s)\.tfilter)\s*,\s*aux\.NonTuner\(\s*nil\s*\)\s*,\s*(\d+)\s*(?:,\s*(\d+)\s*)?\)\s*$)rx"));
    const auto match=standard.match(script);
    if(!match.hasMatch() || script.count("AddSynchroProcedure")!=1 || script.contains("--[[")) return {};
    // tfilter 只约束调整，由引擎给出的调整候选已经过此过滤。
    const int minimum=match.captured(1).toInt();
    const int maximum=match.captured(2).isEmpty()?goal-1:match.captured(2).toInt();
    if(minimum<1 || maximum<minimum || maximum>255) return {};

    QMap<int,int> levels;
    QList<int> others;
    for(int slot=0;slot<7;++slot) {
        const int id=state_.instanceAt(state_.perspectivePlayer,4,slot);
        if(!id) continue;
        const auto card=state_.card(id);
        if(card.value("faceDown").toBool()) continue;
        if(!card.value("known").toBool() || card.value("inferred").toBool()) return {};
        const auto info=materialInfo(card.value("code").toUInt());
        const auto type=info.value("type").toUInt();
        const auto source=info.value("script").toString();
        if(!(type&1) || card.value("type",type).toUInt()!=type
            || ((type&0x20) && source.isEmpty()) || specialMaterial(source,true)) return {};
        if(type&(0x800000|0x4000000)) continue; // 超量、连接没有通常等级
        const int level=card.value("level",info.value("level")).toInt();
        if(level<1 || level>12) return {};
        levels[id]=level;
        if(!(type&0x1000)) others.append(id);
    }
    // 最多七个场上位置。存所有可达组合，后续点选只显示仍能凑齐的素材。
    QVariantList plans;
    for(const auto& candidate:tuners) {
        const auto option=candidate.toMap();
        const int tuner=option.value("instance").toInt();
        if(option.value("relativePlayer").toInt()!=0 || option.value("location").toInt()!=4
            || !levels.contains(tuner) || others.contains(tuner)) return {};
        const auto before=plans.size();
        for(int mask=1;mask<(1<<others.size());++mask) {
            QVariantList group{tuner};
            int total=levels[tuner];
            for(int i=0;i<others.size();++i) if(mask&(1<<i)) {
                total+=levels[others[i]];
                group.append(others[i]);
            }
            const auto nonTuners=group.size()-1;
            if(total==goal && nonTuners>=minimum && nonTuners<=maximum)
                plans.append(QVariant(group));
        }
        // 引擎允许、但本地无法解释的调整，整次选择交回引擎。
        if(plans.size()==before) return {};
    }
    return {{"synchroPlans",plans},{"synchroLevel",goal}};
}

bool DuelSession::answerSynchro(int serial,const QVariantList& instances) {
    if(serial!=serial_ || requestMessage_!=15 || instances.size()<2 || instances.size()>7) return false;
    SynchroStep step;
    step.level=request_.value("synchroLevel").toInt();
    for(const auto& value:instances) {
        const int id=value.toInt();
        const auto card=state_.card(id);
        if(!id || step.instances.contains(id) || card.value("location").toInt()!=4 || card.value("faceDown").toBool()) return false;
        step.instances.append(id);
        step.codes.append(card.value("code").toUInt());
    }
    const auto plans=request_.value("synchroPlans").toList();
    const bool valid=std::any_of(plans.cbegin(),plans.cend(),[&](const QVariant& plan) {
        const auto group=plan.toList();
        return group.size()==instances.size() && group.first().toInt()==step.instances.first()
            && std::all_of(group.cbegin(),group.cend(),[&](const QVariant& id){return step.instances.contains(id.toInt());});
    });
    if(!valid) return false;
    for(const auto& item:request_.value("options").toList()) {
        const auto option=item.toMap();
        if(option.value("instance").toInt()!=step.instances.first()) continue;
        if(!answer(serial,{option.value("index")})) return false;
        nextSynchro_=step;
        return true;
    }
    return false;
}

// 只在紧接着的同调合计请求中重映射实例。不沿用旧索引，不替玩家选替代卡。
bool DuelSession::finishSynchro(const SynchroStep& step) {
    if(request_.value("materialHint").toInt()!=512 || request_.value("sumMode").toInt()!=0
        || request_.value("sumTarget").toInt()!=step.level) return false;
    const auto required=request_.value("requiredCards").toList();
    const auto options=request_.value("options").toList();
    if(required.size()!=1) return false;
    QVariantList indices;
    for(int i=0;i<step.instances.size();++i) {
        const auto& list=i==0?required:options;
        int index=-1;
        for(const auto& entry:list) {
            const auto card=entry.toMap();
            if(card.value("instance").toInt()!=step.instances[i]) continue;
            if(index!=-1 || card.value("code").toUInt()!=step.codes[i] || card.value("location").toInt()!=4
                || card.value("relativePlayer").toInt()!=0) return false;
            index=card.value("index",0).toInt();
        }
        if(index<0) return false;
        if(i>0) indices.append(index);
    }
    if(!sumSelectionValid(serial_,indices))return false;
    // 连续两次协议响应只计为一次练习操作。
    request_.insert("autoMaterial",true);
    if(answer(serial_,indices))return true;
    request_.remove("autoMaterial");
    return false;
}
}
